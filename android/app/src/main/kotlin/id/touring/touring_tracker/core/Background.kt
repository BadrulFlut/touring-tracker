package id.touring.touring_tracker.core

import java.util.concurrent.Executor
import java.util.concurrent.Executors

/**
 * Thread latar untuk memproses snapshot Firestore (konversi dokumen, decode polyline rute).
 * Default-nya callback Firestore jalan di thread utama Android — thread yang sama dipakai Flutter
 * dan MapLibre untuk menggambar — sehingga snapshot besar bisa bikin UI tersendat.
 * Satu thread saja agar urutan snapshot per listener tetap terjaga; Emitter memindahkan hasilnya
 * kembali ke thread utama (BridgeHub.post).
 */
object Background {
    val parse: Executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "tt-snapshot-parse").apply { isDaemon = true }
    }
}
