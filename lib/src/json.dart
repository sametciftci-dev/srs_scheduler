// Typed readers for JSON maps, with clear errors for malformed input.
// Internal; not exported.
// ignore_for_file: public_member_api_docs

Never _bad(String key, String expected, Object? value) => throw FormatException(
  '"$key" must be $expected, got ${value.runtimeType}.',
);

String requiredString(Map<String, Object?> json, String key) {
  final v = json[key];
  if (v is String) return v;
  _bad(key, 'a string', v);
}

String? optionalString(Map<String, Object?> json, String key) {
  final v = json[key];
  if (v == null || v is String) return v as String?;
  _bad(key, 'a string or null', v);
}

int? optionalInt(Map<String, Object?> json, String key) {
  final v = json[key];
  if (v == null) return null;
  if (v is int) return v;
  if (v is double && v == v.roundToDouble()) return v.toInt();
  _bad(key, 'an integer or null', v);
}

int requiredInt(Map<String, Object?> json, String key) =>
    optionalInt(json, key) ?? _bad(key, 'an integer', null);

double? optionalDouble(Map<String, Object?> json, String key) {
  final v = json[key];
  if (v == null) return null;
  if (v is num) return v.toDouble();
  _bad(key, 'a number or null', v);
}

double requiredDouble(Map<String, Object?> json, String key) =>
    optionalDouble(json, key) ?? _bad(key, 'a number', null);

DateTime _parseDate(String key, String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw FormatException('"$key" is not an ISO 8601 date: "$value".');
  }
  return parsed.toUtc();
}

DateTime requiredDate(Map<String, Object?> json, String key) =>
    _parseDate(key, requiredString(json, key));

DateTime? optionalDate(Map<String, Object?> json, String key) {
  final v = optionalString(json, key);
  return v == null ? null : _parseDate(key, v);
}

List<Object?> requiredList(Map<String, Object?> json, String key) {
  final v = json[key];
  if (v is List) return v;
  _bad(key, 'a list', v);
}

bool requiredBool(Map<String, Object?> json, String key) {
  final v = json[key];
  if (v is bool) return v;
  _bad(key, 'true or false', v);
}
