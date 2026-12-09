package id.touring.touring_tracker.routing

/** Encoded polyline (Google format). Valhalla memakai presisi 6. */
object Polyline {
    fun decode(encoded: String, precision: Int = 6): DoubleArray {
        val factor = Math.pow(10.0, precision.toDouble())
        val out = ArrayList<Double>(encoded.length / 2)
        var index = 0
        var lat = 0L
        var lng = 0L
        while (index < encoded.length) {
            var result = 0L
            var shift = 0
            var b: Int
            do {
                b = encoded[index++].code - 63
                result = result or ((b and 0x1f).toLong() shl shift)
                shift += 5
            } while (b >= 0x20)
            lat += if (result and 1L != 0L) (result shr 1).inv() else result shr 1
            result = 0
            shift = 0
            do {
                b = encoded[index++].code - 63
                result = result or ((b and 0x1f).toLong() shl shift)
                shift += 5
            } while (b >= 0x20)
            lng += if (result and 1L != 0L) (result shr 1).inv() else result shr 1
            out.add(lat / factor)
            out.add(lng / factor)
        }
        return out.toDoubleArray()
    }
}
