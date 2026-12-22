import 'package:intl/intl.dart';

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

DateTime? parseDate(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 18) return 'Good afternoon';
  return 'Good evening';
}

final _day = DateFormat('d MMM yyyy');
final _dayTime = DateFormat('d MMM yyyy, HH:mm');
final _time = DateFormat('HH:mm');
final _num = NumberFormat.decimalPattern('en');

String fmtDate(dynamic v) => parseDate(v) == null ? '—' : _day.format(parseDate(v)!);
String fmtDateTime(dynamic v) => parseDate(v) == null ? '—' : _dayTime.format(parseDate(v)!);
String fmtTime(dynamic v) => parseDate(v) == null ? '' : _time.format(parseDate(v)!);
String fmtNumber(num? n) => n == null ? '—' : _num.format(n);

/// "Just now", "5 min ago", "3 h ago", "Yesterday", "4 days ago", then the date.
String timeAgo(dynamic v) {
  final d = parseDate(v);
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays == 1) return 'Yesterday';
  if (diff.inDays < 7) return '${diff.inDays} days ago';
  return _day.format(d);
}

/// Time left until [until]: "47h 59m left", "12m left", or "Ended".
String timeLeft(dynamic until, [DateTime? now]) {
  final d = parseDate(until);
  if (d == null) return '';
  final left = d.difference(now ?? DateTime.now());
  if (left.isNegative) return 'Ended';
  final h = left.inHours;
  final m = left.inMinutes % 60;
  return h > 0 ? '${h}h ${m}m left' : '${m}m left';
}

/// Day bucket used to group notification lists.
String dayBucket(dynamic v) {
  final d = parseDate(v);
  if (d == null) return 'Earlier';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  if (day == today) return 'Today';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
  return 'Earlier';
}

String humanize(String s) {
  final t = s.replaceAll('_', ' ').toLowerCase();
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

/// Same labels as the web dashboards (shared/ui/detail.jsx) so an event reads the same everywhere.
const eventLabels = <String, String>{
  'CANDIDATE_CREATED': 'Candidate added',
  'CANDIDATE_UPDATED': 'Candidate details updated',
  'CANDIDATE_ARCHIVED': 'Candidate archived',
  'CANDIDATE_RESTORED': 'Candidate restored',
  'DOCUMENT_ADDED': 'Document added',
  'DOCUMENT_REPLACED': 'Document replaced',
  'DOCUMENT_REMOVED': 'Document removed',
  'CV_SUBMITTED': 'CV submitted',
  'RESERVATION_STARTED': 'Reserved for 72 hours',
  'RESERVATION_RELEASED': 'Reservation released',
  'RESERVATION_EXPIRED': 'Reservation expired',
  'CANDIDATE_SELECTED': 'Candidate selected',
  'CANDIDATE_REJECTED': 'Candidate rejected',
  'SPONSOR_RECORDED': 'Sponsor recorded',
  'SPONSOR_UPDATED': 'Sponsor updated',
  'CONTRACT_RECORDED': 'Contract recorded',
  'CONTRACT_UPDATED': 'Contract updated',
  'HIRING_CONFIRMED': 'Hiring confirmed',
  'PROCEDURE_UPDATED': 'Procedure updated',
  'PROCEDURE_DOCUMENT_UPLOADED': 'Procedure document uploaded',
  'ARRIVAL_CONFIRMED': 'Arrival confirmed',
  'ARRIVAL_NOT_ARRIVED': 'Marked as not arrived',
  'GUARANTEE_FOLLOW_UP': 'Guarantee follow-up',
  'GUARANTEE_RETURNED': 'Returned during guarantee',
  'GUARANTEE_RETURN_CORRECTED': 'Return record corrected',
  'GUARANTEE_COMPLETED': 'Guarantee completed',
};

String eventLabel(String type) => eventLabels[type] ?? humanize(type);

/// A calendar date for the API (UTC midnight), so it never shifts a day across time zones.
String apiDay(DateTime d) => DateTime.utc(d.year, d.month, d.day).toIso8601String();

/// A calendar date stored as UTC midnight, back as a local date.
DateTime? dayOf(dynamic v) {
  final d = v == null ? null : DateTime.tryParse('$v')?.toUtc();
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// A picked day as a moment for events (arrival, return): midday, but never in the future
/// and never before [notBefore].
String apiMoment(DateTime day, {DateTime? notBefore}) {
  final now = DateTime.now();
  var t = DateTime(day.year, day.month, day.day, 12);
  if (t.isAfter(now)) t = now;
  if (notBefore != null && t.isBefore(notBefore)) t = notBefore;
  return t.toUtc().toIso8601String();
}
