# Touring Tracker — Mobile

Aplikasi touring motor rombongan: semua rider terlihat di satu peta, mode riding dengan sisa jarak & urutan rombongan, SOS sekali tahan, dan interkom voice note offline lewat Bluetooth. Gratis & open source.

<p align="center">
  <img src="docs/screenshots/01-onboarding.jpg" width="23%" alt="Onboarding">
  <img src="docs/screenshots/03-peta.jpg" width="23%" alt="Peta touring">
  <img src="docs/screenshots/04-riding.jpg" width="23%" alt="Mode riding">
  <img src="docs/screenshots/05-rombongan.jpg" width="23%" alt="Urutan rombongan">
</p>
<p align="center">
  <img src="docs/screenshots/06-sos.jpg" width="23%" alt="SOS">
  <img src="docs/screenshots/07-rute.jpg" width="23%" alt="Rute touring">
  <img src="docs/screenshots/08-detail.jpg" width="23%" alt="Detail touring">
  <img src="docs/screenshots/02-login.jpg" width="23%" alt="Login">
</p>

| Layar | Isi |
|---|---|
| Peta | Langsung peta + kartu touring yang sedang berjalan |
| Mode riding | Petunjuk arah, status "Di jalur", sisa km & ETA, interkom, SOS |
| Rombongan | Urutan rider di rute (road captain → sweeper), siapa yang tertinggal |
| SOS | Pilih jenis masalah, tahan untuk kirim lokasi ke rombongan |
| Rute | Rute motor tanpa tol, bisa ditambah titik singgah |

> Screenshot memakai simulasi rombongan (rider fiktif) dari build debug.

## Struktur

Flutter (UI) + native Kotlin (logika). Backend langsung Firebase.

```
lib/                      Flutter: UI + consumer saja
  core/native/            NativeBridge: call() & watch() ke native
  data/                   model, repository tipis, Riverpod providers
  features/               layar: auth, groups, tourings, discover, tracking, profile
android/app/src/main/kotlin/id/touring/touring_tracker/
  bridge/                 BridgeHub — MethodChannel + EventChannel (multiplex stream)
  auth/                   Google Sign-In (Credential Manager) -> Firebase Auth
  group/  touring/        Firestore
  tracking/               Foreground service lokasi -> RTDB /live
  push/                   FCM (token ke users/{uid}.fcmTokens)
firebase/                 draft security rules Firestore & RTDB
```

## Kontrak native

| Flutter | Native |
|---|---|
| `NativeBridge.call('group.create', {...})` | `GroupModule.call("create", args)` |
| `NativeBridge.watch('touring.detail', args: {...})` | `TouringModule.watch("detail", args, emitter)` |

Error native sampai di Flutter sebagai `AppFailure(code, message)`.
iOS nanti cukup mengimplementasikan kontrak channel yang sama di Swift; kode Flutter tidak berubah.

## Data

- **Firestore**: `users`, `groups`, `invites/{code}`, `tourings`
- **Realtime Database**:
  - `/live/{touringId}/{uid}` — posisi terakhir (ditimpa, tanpa riwayat), dihapus saat touring selesai
  - `/access/{touringId}/{admins|members}/{uid}` — salinan keanggotaan untuk security rules `/live`

Lokasi pakai RTDB (tagihan per GB), bukan Firestore (tagihan per operasi).

## Setup Firebase

1. Buat project di Firebase Console, lalu tambahkan Android app dengan package `id.touring.touring_tracker`.
2. Daftarkan SHA-1 debug:
   `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android | grep SHA1`
3. Authentication > Sign-in method > aktifkan **Google**.
4. Buat **Firestore** (region `asia-southeast2`) dan **Realtime Database** (`asia-southeast1`).
5. Unduh `google-services.json` ke `android/app/`. Unduh ulang setelah langkah 3, karena file harus berisi `default_web_client_id`.
6. Pilih project Firebase-mu untuk CLI: `cp .firebaserc.example .firebaserc` lalu isi id project (atau `firebase use --add`).
7. Deploy rules: `firebase deploy --only firestore:rules,database`

`google-services.json` dan `.firebaserc` tidak di-commit: setiap developer memakai project Firebase sendiri.

Tanpa `google-services.json` app tetap bisa di-build dan dijalankan; login akan menampilkan pesan bahwa Firebase belum dikonfigurasi.

## Catatan / TODO

- `access/{t}/members` saat ini boleh ditulis user untuk dirinya sendiri (siapa pun yang tahu touringId bisa ikut membaca lokasi). Untuk produksi, ganti dengan Cloud Function yang menyalin `participantIds` dari Firestore.
- Pembaruan Firestore rules perlu diuji dengan Emulator Suite.
- Style peta memakai OpenFreeMap (gratis, tanpa key). Ganti ke provider sendiri untuk produksi.
- Interval tracking (5 detik / 30 detik) adalah nilai awal dan perlu divalidasi lewat uji baterai di HP Xiaomi/Oppo/Vivo.

## Data & kuota (paket Spark / no-cost)

| Data | Lokasi | Selama touring | Setelah selesai/batal |
|---|---|---|---|
| Posisi live | RTDB `/live/{touringId}` | ditimpa terus (tanpa riwayat) | **dihapus** |
| Salinan keanggotaan | RTDB `/access/{touringId}` | dibaca rules `/live` | **dihapus** |
| SOS | `tourings/{id}/sos` | aktif didengarkan | SOS aktif ditutup otomatis, catatan **disimpan** (kecil) |
| Touring + rute | `tourings/{id}`, `route/current` | realtime | **disimpan** (+`endedAt`), tidak lagi didengarkan realtime |
| Grup, user, undangan | Firestore | — | disimpan |

Penghematan yang sudah diterapkan:
- Daftar touring grup & "Touring saya" hanya mendengarkan touring **aktif**; riwayat diambil sekali, 20 per halaman, saat dibuka.
- Lokasi: payload ringkas (~120 byte), tidak dikirim bila pindah < 10 m kecuali heartbeat 25 detik; interval 5 dtk bergerak / 30 dtk berhenti.
- Peta rombongan hanya mendengarkan `/live` selama layar peta terbuka.
- Service tracking peserta berhenti sendiri saat touring selesai/batal.

Batas Spark yang paling relevan: Firestore 50K baca & 20K tulis per hari, RTDB **100 koneksi simultan** dan **10 GB unduhan/bulan**.
Unduhan RTDB tumbuh ~N² (setiap update diterima semua anggota yang membuka peta).

SOS tanpa Cloud Functions: alarm dibunyikan oleh service tracking di HP anggota yang sedang berbagi lokasi
(lihat `LocationTrackingService.watchTouring`). Cloud Function `functions/index.js` siap dipakai bila nanti pindah ke Blaze.
