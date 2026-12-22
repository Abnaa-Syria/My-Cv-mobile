import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bumped after anything changes data shown in lists (add, edit, submit, archive...).
/// Lists put it in their query so they reload when you come back to them.
class DataRevision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final dataRevisionProvider = NotifierProvider<DataRevision, int>(DataRevision.new);
