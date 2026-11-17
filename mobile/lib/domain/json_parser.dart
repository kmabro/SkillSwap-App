/// Tolerant field readers for Firestore-derived maps. Repositories convert
/// Firestore [Timestamp]s to [DateTime] before building models; the parser
/// additionally accepts ISO strings and epoch millis so tests and fakes can
/// construct maps without Firestore types.
class JsonParser {
  const JsonParser._();

  static String str(Map<String, dynamic> map, String key, [String fallback = '']) {
    final v = map[key];
    if (v is String) return v;
    if (v != null) return v.toString();
    return fallback;
  }

  static String? strOrNull(Map<String, dynamic> map, String key) {
    final v = map[key];
    if (v == null) return null;
    return v is String ? v : v.toString();
  }

  static int intOf(Map<String, dynamic> map, String key, [int fallback = 0]) {
    final v = map[key];
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  static bool boolOf(Map<String, dynamic> map, String key, [bool fallback = false]) {
    final v = map[key];
    if (v is bool) return v;
    if (v is String) return v.toLowerCase() == 'true';
    return fallback;
  }

  static double? doubleOrNull(Map<String, dynamic> map, String key) {
    final v = map[key];
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  /// Dates before 2000 are treated as null: the lifecycle clears timestamps
  /// by writing the epoch sentinel, and no real SkillSwap date predates 2000.
  ///
  /// Handles all three shapes a Firestore field can arrive in:
  ///  * [DateTime] — model round-trips and fakes,
  ///  * [num] — epoch millis,
  ///  * [String] — ISO-8601 (what `toFirestore()` writes),
  ///  * Firestore `Timestamp` — what `FieldValue.serverTimestamp()` writes.
  ///    Read duck-typed through `toDate()` so this pure-domain file does not
  ///    need to import the plugin. Without this case every server-set
  ///    timestamp (`createdAt`, `updatedAt`, `lastActivityAt`, `readAt`, …)
  ///    silently parsed as `null`.
  static DateTime? dateOrNull(Map<String, dynamic> map, String key) {
    final v = map[key];
    if (v == null) return null;
    DateTime? parsed;
    if (v is DateTime) {
      parsed = v;
    } else if (v is num) {
      parsed = DateTime.fromMillisecondsSinceEpoch(v.round());
    } else if (v is String) {
      parsed = DateTime.tryParse(v);
    } else {
      final dynamic maybeTimestamp = v;
      try {
        final dynamic converted = maybeTimestamp.toDate();
        if (converted is DateTime) parsed = converted;
      } catch (_) {
        parsed = null;
      }
    }
    if (parsed == null) return null;
    return parsed.isBefore(DateTime(2000)) ? null : parsed;
  }

  static List<String> strList(Map<String, dynamic> map, String key) {
    final v = map[key];
    if (v is List) return v.map((e) => e.toString()).toList();
    return [];
  }

  static List<int> intListOf(Map<String, dynamic> map, String key) {
    final raw = map[key];
    if (raw is! List) return const [];
    return [
      for (final v in raw)
        if (v is num) v.toInt(),
    ];
  }

  static List<String> stringListOf(Map<String, dynamic> map, String key) {
    final raw = map[key];
    if (raw is! List) return const [];
    return [for (final v in raw) v.toString()];
  }

  static Map<String, String> stringMapOf(Map<String, dynamic> map, String key) {
    final raw = map[key];
    if (raw is! Map) return const {};
    return {
      for (final entry in raw.entries)
        entry.key.toString(): entry.value.toString(),
    };
  }
}
