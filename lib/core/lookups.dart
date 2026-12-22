import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session.dart';

class LookupItem {
  const LookupItem(this.id, this.label, {this.code});
  final int id;
  final String label;
  final String? code;
}

class Lookups {
  Lookups({required this.countries, required this.professions, required this.rejectionReasons, required this.returnReasons});
  final List<LookupItem> countries;
  final List<LookupItem> professions;
  final List<LookupItem> rejectionReasons;
  final List<LookupItem> returnReasons;

  factory Lookups.fromJson(Map<String, dynamic> j) {
    List<LookupItem> list(String key, String label) => [for (final e in (j[key] as List? ?? const [])) LookupItem((e['id'] as num).toInt(), '${e[label]}', code: e['code'] as String?)];
    return Lookups(
      countries: list('countries', 'nameEn'),
      professions: list('professions', 'nameEn'),
      rejectionReasons: list('rejectionReasons', 'labelEn'),
      returnReasons: list('returnReasons', 'labelEn'),
    );
  }
}

/// Countries, professions and reasons. Loaded once per session (kept alive).
final lookupsProvider = FutureProvider<Lookups>((ref) async {
  ref.watch(sessionProvider.select((s) => s.user?.id));
  return Lookups.fromJson(await ref.read(apiProvider).get<Map<String, dynamic>>('/lookups'));
});
