/// Canonical key used to join OMS positions, REST quote rows, and stream ticks.
///
/// The gateway may qualify an equity symbol with an exchange/segment prefix,
/// while the paper OMS stores the display symbol. Keeping this normalization in
/// one place prevents a valid tick from being written under an unused map key.
String canonicalPaperPositionSymbol(String raw) {
  var value = raw.trim().toUpperCase();
  // Preserve F&O instrument keys (e.g. NSE_FO|58626) so stream ticks and
  // /topic/fno/{instrumentKey} subscriptions match the exact contract key.
  if (value.contains('_FO|')) return value;
  final pipe = value.lastIndexOf('|');
  if (pipe >= 0) value = value.substring(pipe + 1);
  final colon = value.lastIndexOf(':');
  if (colon >= 0) value = value.substring(colon + 1);
  return value;
}

/// Merges a REST snapshot without replacing a quote already received live.
///
/// REST is used for first paint/reconciliation. During an active stream, the
/// live value is authoritative; otherwise a slower REST response can roll the
/// displayed P&L back to an older price.
Map<String, double> mergePaperPositionRestLtps({
  required Map<String, double> current,
  required Set<String> liveKeys,
  required Map<String, double> restLtps,
}) {
  final merged = <String, double>{
    for (final entry in current.entries)
      canonicalPaperPositionSymbol(entry.key): entry.value,
  };

  for (final entry in restLtps.entries) {
    final key = canonicalPaperPositionSymbol(entry.key);
    final value = entry.value;
    if (key.isEmpty || !value.isFinite || value <= 0) continue;
    if (liveKeys.contains(key)) continue;
    merged[key] = value;
  }
  return merged;
}
