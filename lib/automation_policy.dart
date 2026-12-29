import 'radio_api.dart';

/// Saved custom stations are snapshots. Always prefer the current user URL,
/// and never silently resurrect a removed custom stream.
Station? automationStation({
  required String? fixed,
  required String? remembered,
  required Station? current,
  required List<Station> recent,
  required List<Station> custom,
}) {
  Station? resolve(Station? station) {
    if (station == null || !station.id.startsWith('custom:')) return station;
    return custom.where((s) => s.id == station.id).firstOrNull;
  }

  if (fixed != null) return resolve(Station.decodeOne(fixed));
  return resolve(Station.decodeOne(remembered)) ??
      resolve(current) ??
      recent.map(resolve).whereType<Station>().firstOrNull;
}

bool overlappingEvents(Iterable<Map<String, dynamic>> rules) {
  final occupied = <int, int>{};
  for (final rule in rules) {
    if (rule['enabled'] != true) continue;
    final minute = rule['minute'] as int;
    final days = rule['days'] as int;
    final existing = occupied[minute] ?? 0;
    if ((existing & days) != 0) return true;
    occupied[minute] = existing | days;
  }
  return false;
}
