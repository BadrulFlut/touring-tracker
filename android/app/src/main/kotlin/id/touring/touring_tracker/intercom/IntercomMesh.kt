package id.touring.touring_tracker.intercom

import android.content.Context
import android.util.Log
import com.google.android.gms.nearby.Nearby
import com.google.android.gms.nearby.connection.AdvertisingOptions
import com.google.android.gms.nearby.connection.ConnectionInfo
import com.google.android.gms.nearby.connection.ConnectionLifecycleCallback
import com.google.android.gms.nearby.connection.ConnectionResolution
import com.google.android.gms.nearby.connection.ConnectionsStatusCodes
import com.google.android.gms.nearby.connection.DiscoveredEndpointInfo
import com.google.android.gms.nearby.connection.DiscoveryOptions
import com.google.android.gms.nearby.connection.EndpointDiscoveryCallback
import com.google.android.gms.nearby.connection.Payload
import com.google.android.gms.nearby.connection.PayloadCallback
import com.google.android.gms.nearby.connection.PayloadTransferUpdate
import com.google.android.gms.nearby.connection.Strategy
import id.touring.touring_tracker.core.Background
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * POC interkom tanpa internet: voice note dikirim antar-HP lewat Google Nearby Connections
 * (Bluetooth / BLE / Wi-Fi langsung, dipilih otomatis).
 *
 * - Setiap HP mengiklankan diri sekaligus mencari HP lain dengan touringId yang sama
 *   (strategi P2P_CLUSTER: banyak-ke-banyak).
 * - Supaya tidak saling menyambung dua kali, yang uid-nya lebih kecil yang meminta koneksi.
 * - Voice note = pesan meta (BYTES) + berkas audio (FILE). Penerima memutar, lalu meneruskan ke
 *   HP lain yang tersambung dengannya (multi-hop sederhana) selama TTL > 0. ID pesan dicatat
 *   supaya tidak diputar/diteruskan dua kali.
 */
class IntercomMesh(private val context: Context) {
    data class Peer(val endpointId: String, val uid: String, val name: String)
    data class Event(val id: String, val name: String, val durationMs: Long, val at: Long, val hops: Int, val mine: Boolean)

    data class State(
        val active: Boolean = false,
        val touringId: String? = null,
        val peers: List<Peer> = emptyList(),
        val nearby: Int = 0,
        val talking: Boolean = false,
        /** Mik yang dipakai saat bicara: nama earbuds/headset, atau null = mik HP. */
        val mic: String? = null,
        val playing: String? = null,
        val events: List<Event> = emptyList(),
        val error: String? = null,
        /** Catatan diagnosa singkat untuk pengujian (terbaru di atas). */
        val diag: List<String> = emptyList(),
    ) {
        fun toMap() = mapOf(
            "active" to active,
            "touringId" to touringId,
            "peers" to peers.map { mapOf("uid" to it.uid, "name" to it.name) },
            "nearby" to nearby,
            "talking" to talking,
            "mic" to mic,
            "playing" to playing,
            "events" to events.map {
                mapOf("id" to it.id, "name" to it.name, "durationMs" to it.durationMs, "at" to it.at, "hops" to it.hops, "mine" to it.mine)
            },
            "error" to error,
            "diag" to diag,
        )
    }

    private val client = Nearby.getConnectionsClient(context)
    private val serviceId = context.packageName + ".intercom"
    private val _state = MutableStateFlow(State())
    val state: StateFlow<State> = _state

    private var touringId: String? = null
    private var uid = ""
    private var name = ""

    private val connected = linkedMapOf<String, Peer>() // endpointId -> peer
    private val found = mutableMapOf<String, Peer>() // terlihat tapi belum tentu tersambung
    private val seen = LinkedHashSet<String>() // id voice note yang sudah diproses
    private val metas = mutableMapOf<Long, JSONObject>() // filePayloadId -> meta
    private val files = mutableMapOf<Long, Payload>() // filePayloadId -> payload FILE masuk
    private val done = mutableSetOf<Long>() // filePayloadId yang transfernya selesai

    private val recorder = VoiceRecorder(context)
    private val btMic = BluetoothMic(context)
    private val player = VoicePlayer(context) { clip -> update { copy(playing = clip?.name) } }

    private fun update(f: State.() -> State) {
        _state.value = _state.value.f()
    }

    private fun diag(line: String) {
        Log.i(TAG, line)
        val t = java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.US).format(java.util.Date())
        update { copy(diag = (listOf("$t  $line") + diag).take(30)) }
    }

    private fun describe(e: Exception): String {
        val code = (e as? com.google.android.gms.common.api.ApiException)?.statusCode
        val name = code?.let { com.google.android.gms.nearby.connection.ConnectionsStatusCodes.getStatusCodeString(it) }
        return if (code != null) "$name ($code)" else (e.message ?: e.javaClass.simpleName)
    }

    private fun preflight() {
        val bt = (context.getSystemService(Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager)?.adapter
        if (bt == null) diag("Bluetooth tidak tersedia di perangkat ini")
        else if (!bt.isEnabled) diag("⚠ Bluetooth MATI — nyalakan Bluetooth")
        else diag("Bluetooth menyala")
        val lm = context.getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager
        val locOn = if (android.os.Build.VERSION.SDK_INT >= 28) lm.isLocationEnabled
            else lm.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER)
        if (!locOn) diag("⚠ Lokasi/GPS MATI — banyak HP butuh lokasi menyala untuk mencari perangkat")
        val wifi = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as? android.net.wifi.WifiManager
        if (wifi != null && !wifi.isWifiEnabled) diag("Wi-Fi mati (opsional, mempercepat transfer)")
        val missing = IntercomPermissions.missing(context)
        if (missing.isNotEmpty()) diag("⚠ Izin belum ada: ${missing.joinToString { it.substringAfterLast('.') }}")
    }

    private fun publishPeers() = update { copy(peers = connected.values.toList(), nearby = found.size) }

    // ---------------------------------------------------------------- lifecycle

    fun start(touringId: String, uid: String, name: String) {
        if (this.touringId == touringId && _state.value.active) return
        stop()
        this.touringId = touringId
        this.uid = uid
        this.name = name.take(40)
        update { State(active = true, touringId = touringId, events = events) }
        diag("Mulai · touring ${touringId.take(6)}… · ${this.name}")
        preflight()
        val info = "tt1|$touringId|$uid|${this.name}".toByteArray()
        client.startAdvertising(info, serviceId, lifecycle, AdvertisingOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build())
            .addOnSuccessListener { diag("Mengiklankan diri ✓") }
            .addOnFailureListener { fail("Gagal mengiklankan: ${describe(it)}") }
        client.startDiscovery(serviceId, discovery, DiscoveryOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build())
            .addOnSuccessListener { diag("Mencari HP lain ✓") }
            .addOnFailureListener { fail("Gagal mencari HP lain: ${describe(it)}") }
        Log.i(TAG, "start touring=$touringId uid=$uid")
    }

    fun stop() {
        recorder.cancel()
        btMic.release()
        player.stopAll()
        runCatching { client.stopAdvertising() }
        runCatching { client.stopDiscovery() }
        runCatching { client.stopAllEndpoints() }
        connected.clear()
        found.clear()
        metas.clear()
        files.clear()
        done.clear()
        touringId = null
        update { State(events = events) }
    }

    private fun fail(message: String) {
        diag("✗ $message")
        update { copy(error = message) }
    }

    // ---------------------------------------------------------------- bicara

    /** Mulai bicara: siapkan mik earbuds kalau ada (±0,5–2 dtk), lalu rekam. */
    suspend fun startTalk() {
        if (!_state.value.active) return
        player.stopAll() // jangan terekam suara sendiri dari speaker
        val mic = runCatching { btMic.acquire() }.getOrNull()
        diag(if (mic != null) "Mik: $mic" else "Mik: HP (tidak ada earbuds/headset dengan mik)")
        runCatching { recorder.start() }
            .onSuccess { update { copy(talking = true, mic = mic, error = null) } }
            .onFailure {
                btMic.release()
                fail("Mikrofon tidak bisa dipakai: ${it.message}")
            }
    }

    /** Lepas tombol: kirim ke semua HP yang tersambung. Mengembalikan jumlah penerima langsung. */
    fun stopTalk(): Int {
        update { copy(talking = false, mic = null) }
        val rec = recorder.stop()
        btMic.release()
        val (file, ms) = rec ?: return 0
        val id = UUID.randomUUID().toString()
        seen += id
        addEvent(Event(id, name, ms, System.currentTimeMillis(), 0, mine = true))
        val targets = connected.keys.toList()
        if (targets.isNotEmpty()) send(targets, id, uid, name, ms, TTL, file)
        return targets.size
    }

    fun cancelTalk() {
        recorder.cancel()
        btMic.release()
        update { copy(talking = false, mic = null) }
    }

    private fun send(targets: List<String>, id: String, from: String, fromName: String, ms: Long, ttl: Int, file: File) {
        val payload = runCatching { Payload.fromFile(file) }.getOrElse { return fail("Berkas suara hilang") }
        val meta = JSONObject()
            .put("t", "vn").put("id", id).put("from", from).put("name", fromName)
            .put("ms", ms).put("ttl", ttl).put("file", payload.id)
        client.sendPayload(targets, Payload.fromBytes(meta.toString().toByteArray()))
        client.sendPayload(targets, payload)
            .addOnFailureListener { fail("Gagal mengirim: ${it.message}") }
    }

    private fun addEvent(e: Event) = update { copy(events = (listOf(e) + events).take(20)) }

    // ---------------------------------------------------------------- Nearby callbacks

    private fun parseInfo(endpointId: String, raw: String): Peer? {
        val parts = raw.split('|', limit = 4)
        if (parts.size < 4 || parts[0] != "tt1") {
            diag("Abaikan perangkat tak dikenal ($endpointId)")
            return null
        }
        if (parts[1] != touringId) {
            diag("Terlihat ${parts[3]}, tapi di touring lain (${parts[1].take(6)}…) — harus touring yang sama")
            return null
        }
        if (parts[2] == uid) {
            diag("Terlihat HP dengan akun yang SAMA (${parts[3]}) — pakai akun berbeda")
            return null
        }
        return Peer(endpointId, parts[2], parts[3])
    }

    private val discovery = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(endpointId: String, info: DiscoveredEndpointInfo) {
            val peer = parseInfo(endpointId, String(info.endpointInfo)) ?: return
            found[endpointId] = peer
            publishPeers()
            diag("Menemukan ${peer.name}")
            // Hanya satu sisi yang meminta koneksi.
            if (uid < peer.uid && endpointId !in connected) {
                diag("Meminta sambungan ke ${peer.name}…")
                client.requestConnection("tt1|$touringId|$uid|$name".toByteArray(), endpointId, lifecycle)
                    .addOnFailureListener { diag("✗ Minta sambungan ke ${peer.name}: ${describe(it)}") }
            } else {
                diag("Menunggu ${peer.name} menyambung…")
            }
        }

        override fun onEndpointLost(endpointId: String) {
            found.remove(endpointId)
            publishPeers()
        }
    }

    private val lifecycle = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(endpointId: String, info: ConnectionInfo) {
            // Identitas dikirim sebagai bytes (endpointInfo); endpointName bisa kosong.
            val peer = parseInfo(endpointId, String(info.endpointInfo))
            if (peer == null) {
                client.rejectConnection(endpointId)
                return
            }
            found[endpointId] = peer
            diag("Sambungan masuk dari ${peer.name}, menerima…")
            client.acceptConnection(endpointId, payloads)
                .addOnFailureListener { diag("✗ Terima sambungan ${peer.name}: ${describe(it)}") }
        }

        override fun onConnectionResult(endpointId: String, resolution: ConnectionResolution) {
            val who = found[endpointId]?.name ?: endpointId
            if (resolution.status.isSuccess) {
                found[endpointId]?.let { connected[endpointId] = it }
                diag("Tersambung dengan $who ✓")
            } else {
                diag("✗ Gagal tersambung dengan $who: ${ConnectionsStatusCodes.getStatusCodeString(resolution.status.statusCode)}")
            }
            publishPeers()
        }

        override fun onDisconnected(endpointId: String) {
            diag("Terputus dari ${connected[endpointId]?.name ?: endpointId}")
            connected.remove(endpointId)
            publishPeers()
        }
    }

    private val payloads = object : PayloadCallback() {
        override fun onPayloadReceived(endpointId: String, payload: Payload) {
            when (payload.type) {
                Payload.Type.BYTES -> {
                    val meta = runCatching { JSONObject(String(payload.asBytes() ?: return)) }.getOrNull() ?: return
                    if (meta.optString("t") != "vn") return
                    meta.put("_via", endpointId)
                    metas[meta.optLong("file")] = meta
                    tryComplete(meta.optLong("file"))
                }
                Payload.Type.FILE -> {
                    files[payload.id] = payload
                    tryComplete(payload.id)
                }
                else -> Unit
            }
        }

        override fun onPayloadTransferUpdate(endpointId: String, update: PayloadTransferUpdate) {
            when (update.status) {
                PayloadTransferUpdate.Status.SUCCESS -> if (files.containsKey(update.payloadId)) {
                    done += update.payloadId
                    tryComplete(update.payloadId)
                }
                PayloadTransferUpdate.Status.FAILURE, PayloadTransferUpdate.Status.CANCELED -> {
                    files.remove(update.payloadId)
                    metas.remove(update.payloadId)
                }
                else -> Unit
            }
        }
    }

    /** Meta + berkas lengkap: salin ke cache (di thread latar), putar, teruskan. */
    private fun tryComplete(fileId: Long) {
        val meta = metas[fileId] ?: return
        val payload = files[fileId] ?: return
        if (fileId !in done) return
        metas.remove(fileId)
        files.remove(fileId)
        done.remove(fileId)
        val id = meta.optString("id")
        if (id.isEmpty() || !seen.add(id)) return
        if (seen.size > 500) seen.remove(seen.first())
        val pfd = payload.asFile()?.asParcelFileDescriptor() ?: return
        Background.parse.execute {
            val out = File(File(context.cacheDir, "intercom").apply { mkdirs() }, "in_$id.m4a")
            val ok = runCatching {
                android.os.ParcelFileDescriptor.AutoCloseInputStream(pfd).use { input -> out.outputStream().use { input.copyTo(it) } }
            }.isSuccess
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                if (!ok) return@post
                val ttl = meta.optInt("ttl")
                val hops = TTL - ttl
                addEvent(Event(id, meta.optString("name"), meta.optLong("ms"), System.currentTimeMillis(), hops, mine = false))
                player.enqueue(VoicePlayer.Clip(id, meta.optString("name"), out))
                // Teruskan ke HP lain yang tersambung, kecuali dari mana pesan datang.
                val via = meta.optString("_via")
                val targets = connected.keys.filter { it != via }
                if (ttl > 0 && targets.isNotEmpty()) {
                    send(targets, id, meta.optString("from"), meta.optString("name"), meta.optLong("ms"), ttl - 1, out)
                }
            }
        }
    }

    companion object {
        private const val TAG = "Intercom"
        /** Maksimal diteruskan 3 kali (4 HP berantai). */
        const val TTL = 3
    }
}
