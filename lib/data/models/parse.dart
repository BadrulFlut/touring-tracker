/// Helper parsing Map dari StandardMessageCodec.
Map<String, Object?> asMap(Object? raw) =>
    raw is Map ? raw.map((k, v) => MapEntry('$k', v)) : const {};

List<Map<String, Object?>> asMapList(Object? raw) =>
    raw is List ? raw.map(asMap).toList() : const [];

List<String> asStringList(Object? raw) =>
    raw is List ? raw.map((e) => '$e').toList() : const [];

DateTime? asDate(Object? raw) =>
    raw is num ? DateTime.fromMillisecondsSinceEpoch(raw.toInt()) : null;

double? asDouble(Object? raw) => raw is num ? raw.toDouble() : null;
int? asInt(Object? raw) => raw is num ? raw.toInt() : null;
