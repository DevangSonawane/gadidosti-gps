/// Lenient readers for backend JSON.
///
/// The reporting endpoints are newer than the app, so field names are read
/// case- and underscore-insensitively (`idle_sec`, `idleSec` and `idleSecs`
/// all match) and several aliases are tried in order.
library;

String _norm(String k) =>
    k.replaceAll('_', '').replaceAll('-', '').toLowerCase();

class J {
  J(Map<dynamic, dynamic> m)
    : raw = m,
      _by = {for (final e in m.entries) _norm('${e.key}'): e.value};

  /// Wrap anything; non-maps become an empty reader.
  factory J.of(Object? v) => J(v is Map ? v : const {});

  final Map<dynamic, dynamic> raw;
  final Map<String, Object?> _by;

  bool get isEmpty => raw.isEmpty;

  /// First non-null value among [keys].
  Object? any(List<String> keys) {
    for (final k in keys) {
      final v = _by[_norm(k)];
      if (v != null) return v;
    }
    return null;
  }

  bool has(String key) => _by.containsKey(_norm(key));

  String? str(List<String> keys) {
    final v = any(keys);
    final s = v?.toString().trim();
    return (s == null || s.isEmpty || s.toLowerCase() == 'null') ? null : s;
  }

  double? dbl(List<String> keys) {
    final v = any(keys);
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse('$v');
  }

  int? integer(List<String> keys) => dbl(keys)?.round();

  bool? boolean(List<String> keys) {
    final v = any(keys);
    if (v == null) return null;
    if (v is bool) return v;
    if (v is num) return v != 0;
    final s = '$v'.toLowerCase();
    if (const {'true', '1', 'on', 'yes'}.contains(s)) return true;
    if (const {'false', '0', 'off', 'no'}.contains(s)) return false;
    return null;
  }

  DateTime? time(List<String> keys) {
    final v = any(keys);
    if (v == null) return null;
    if (v is num) {
      // Epoch seconds or milliseconds.
      final ms = v > 1e12 ? v.toInt() : (v * 1000).toInt();
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    return DateTime.tryParse('$v')?.toLocal();
  }

  /// Seconds → [Duration]; tries `<key>`, `<key>_sec`, `<key>_secs`,
  /// `<key>_seconds` for each base name.
  Duration secs(List<String> bases) {
    final keys = [
      for (final b in bases) ...[b, '${b}_sec', '${b}_secs', '${b}_seconds'],
    ];
    return Duration(seconds: integer(keys) ?? 0);
  }

  J obj(List<String> keys) => J.of(any(keys));

  List<J> list(List<String> keys) {
    final v = any(keys);
    return v is List
        ? [
            for (final x in v)
              if (x is Map) J(x),
          ]
        : const [];
  }
}

/// The payload of a `{ success, message, data }` envelope.
Object? payload(Map<String, dynamic> res) =>
    res.containsKey('data') ? res['data'] : res;

/// The list inside a response: `data` itself, or the first of [keys] found
/// on `data`, or else the first list-valued field of `data`.
List<J> listOf(Map<String, dynamic> res, List<String> keys) {
  final d = payload(res);
  if (d is List) return _maps(d);
  if (d is! Map) return const [];
  final j = J(d);
  for (final k in keys) {
    final v = j.any([k]);
    if (v is List) return _maps(v);
  }
  for (final v in d.values) {
    if (v is List && (v.isEmpty || v.first is Map)) {
      return [
        for (final x in v)
          if (x is Map) J(x),
      ];
    }
  }
  return const [];
}

/// The object inside a response (`data`, or `data.<key>`).
J objOf(Map<String, dynamic> res, [List<String> keys = const []]) {
  final d = J.of(payload(res));
  for (final k in keys) {
    final v = d.any([k]);
    if (v is Map) return J(v);
  }
  return d;
}

List<J> _maps(List<dynamic> v) => [
  for (final x in v)
    if (x is Map) J(x),
];
