/// What a refused request may say in a log. The server can echo what was sent
/// (passwords, ID tokens), so only its own messages are kept.
String errorSummary(Object? data) {
  if (data is! Map) return 'no details';
  final detail = data['detail'] ?? data['message'] ?? data['error'];
  if (detail is String) return detail;
  if (detail is List) {
    return detail
        .whereType<Map>()
        .map((e) => '${(e['loc'] as List?)?.join('.') ?? '?'}: ${e['msg'] ?? 'invalid'}')
        .join('; ');
  }
  return 'no details';
}
