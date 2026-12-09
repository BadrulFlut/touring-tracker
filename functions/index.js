/**
 * Pengirim notifikasi SOS.
 *
 * Alur: app menulis tourings/{touringId}/sos/{sosId} (status "active").
 * Function ini menentukan penerima berdasarkan tourings/{touringId}.sosTargets,
 * mengirim FCM data-message prioritas tinggi, lalu mencatat recipientIds & jumlah terkirim.
 * Saat status berubah jadi "resolved", pengirim & penerima diberi kabar.
 *
 * Biaya per SOS: 1 eksekusi + ~1 baca Firestore per penerima. FCM sendiri gratis.
 */
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { onDocumentCreated, onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { setGlobalOptions, logger } = require("firebase-functions/v2");

initializeApp();
setGlobalOptions({ region: "asia-southeast2", maxInstances: 10 });

const db = getFirestore();

const SOS_LABELS = {
  breakdown: "Motor mogok / ban bocor",
  accident: "Kecelakaan",
  medical: "Butuh bantuan medis",
  lost: "Tertinggal / terpisah",
  other: "Butuh bantuan",
};

/** Penerima sesuai mode. Default: admin grup. */
async function resolveRecipients(touring, senderUid) {
  const targets = touring.sosTargets || {};
  const mode = targets.mode || "group_admins";
  const groupSnap = await db.collection("groups").doc(touring.groupId).get();
  const group = groupSnap.data() || {};

  const pick = {
    group_admins: () => group.adminIds || [],
    touring_admins: () => touring.adminIds || [],
    participants: () => touring.participantIds || [],
    group_members: () => group.memberIds || [],
    custom: () => (targets.uids || []).filter((u) => (group.memberIds || []).includes(u)),
  };
  let uids = new Set((pick[mode] || pick.group_admins)());
  uids.delete(senderUid);

  // Jangan sampai SOS tidak sampai ke siapa pun (mis. pengirim satu-satunya admin).
  if (uids.size === 0) {
    uids = new Set([...(group.adminIds || []), ...(touring.adminIds || []), ...(touring.participantIds || [])]);
    uids.delete(senderUid);
  }
  return { mode, uids: [...uids] };
}

/** Kirim ke semua token milik [uids]; token mati dibersihkan. Return jumlah terkirim. */
async function sendToUsers(uids, data) {
  if (uids.length === 0) return 0;
  const refs = uids.map((u) => db.collection("users").doc(u));
  const snaps = await db.getAll(...refs);
  const owners = new Map(); // token -> uid
  for (const s of snaps) for (const t of s.get("fcmTokens") || []) owners.set(t, s.id);
  const tokens = [...owners.keys()];
  if (tokens.length === 0) return 0;

  let sent = 0;
  for (let i = 0; i < tokens.length; i += 500) {
    const batch = tokens.slice(i, i + 500);
    const res = await getMessaging().sendEachForMulticast({
      tokens: batch,
      data, // data-only: app selalu menggambar notifikasi sendiri (suara/getar SOS)
      android: { priority: "high", ttl: 30 * 60 * 1000 },
    });
    sent += res.successCount;
    const dead = [];
    res.responses.forEach((r, idx) => {
      const code = r.error && r.error.code;
      if (code === "messaging/registration-token-not-registered" || code === "messaging/invalid-registration-token") {
        dead.push(batch[idx]);
      }
    });
    await Promise.all(
      dead.map((t) => db.collection("users").doc(owners.get(t)).update({ fcmTokens: FieldValue.arrayRemove(t) })),
    );
  }
  return sent;
}

exports.onSosCreated = onDocumentCreated("tourings/{touringId}/sos/{sosId}", async (event) => {
  const sos = event.data && event.data.data();
  if (!sos || sos.status !== "active") return;
  const { touringId, sosId } = event.params;

  const touringSnap = await db.collection("tourings").doc(touringId).get();
  if (!touringSnap.exists) return;
  const touring = touringSnap.data();

  const { mode, uids } = await resolveRecipients(touring, sos.uid);
  const label = SOS_LABELS[sos.type] || SOS_LABELS.other;
  const sent = await sendToUsers(uids, {
    type: "sos",
    touringId,
    sosId,
    title: `SOS dari ${sos.name || "anggota"}`,
    body: `${label}${sos.note ? ` — ${sos.note}` : ""} · ${touring.name || "touring"}`,
    lat: sos.lat != null ? String(sos.lat) : "",
    lng: sos.lng != null ? String(sos.lng) : "",
  });

  await event.data.ref.update({ recipientIds: uids, targetMode: mode, notifiedCount: sent, notifiedAt: FieldValue.serverTimestamp() });
  logger.info("SOS terkirim", { touringId, sosId, mode, recipients: uids.length, sent });
});

exports.onSosUpdated = onDocumentUpdated("tourings/{touringId}/sos/{sosId}", async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  if (before.status === "resolved" || after.status !== "resolved") return;
  const { touringId, sosId } = event.params;

  const uids = new Set([...(after.recipientIds || []), after.uid]);
  uids.delete(after.resolvedBy); // yang menandai tidak perlu dikabari
  const by = after.resolvedByName || "anggota";
  await sendToUsers([...uids], {
    type: "sos_resolved",
    touringId,
    sosId,
    title: `SOS ${after.name || "anggota"} sudah ditangani`,
    body: `Ditandai oleh ${by}`,
  });
});
