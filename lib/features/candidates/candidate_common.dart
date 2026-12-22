import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';

/// Candidate statuses on the supply side.
const candidateStatuses = ['AVAILABLE', 'SUBMITTED', 'RESERVED', 'SELECTED', 'HIRED', 'ARCHIVED'];

String candidateStatusLabel(String s) => switch (s) {
  'AVAILABLE' => 'Available',
  'SUBMITTED' => 'Submitted',
  'RESERVED' => 'Reserved',
  'SELECTED' => 'Selected',
  'HIRED' => 'Hired',
  'ARCHIVED' => 'Archived',
  _ => humanize(s),
};

Tone candidateStatusTone(String s) => switch (s) {
  'AVAILABLE' => Tone.brand,
  'SUBMITTED' => Tone.info,
  'RESERVED' => Tone.warning,
  'SELECTED' => Tone.success,
  'HIRED' => Tone.success,
  _ => Tone.neutral,
};

String candidatePhotoPath(dynamic candidateId, dynamic docId) => '/candidates/$candidateId/documents/$docId/file?inline=true';

/// Candidate photo (protected, needs the token) or initials.
class CandidatePhoto extends ConsumerWidget {
  const CandidatePhoto({super.key, required this.candidateId, required this.photoDocId, required this.name, this.size = 52, this.submissionId});
  final dynamic candidateId;
  final dynamic photoDocId;
  final String name;
  final double size;

  /// Receiving agencies load the photo through the submission they received.
  final dynamic submissionId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiProvider);
    final path = submissionId != null ? '/incoming/$submissionId/documents/$photoDocId/file?inline=true' : candidatePhotoPath(candidateId, photoDocId);
    return AuthedAvatar(name: name, size: size, url: photoDocId == null ? null : api.url(path), headers: api.authHeaders);
  }
}

/// The line under a candidate's status: where the CV is now.
String candidateWhere(Map<String, dynamic> c) {
  final sub = c['activeSubmission'] is Map ? c['activeSubmission'] as Map : null;
  final agency = sub?['demandAgency']?['name'];
  return switch ('${c['status']}') {
    'SUBMITTED' => agency == null ? 'Waiting for a decision' : 'Waiting · $agency',
    'RESERVED' => agency == null ? 'Reserved' : 'Reserved · $agency',
    'SELECTED' => agency == null ? 'Selected' : 'Selected · $agency',
    'HIRED' => agency == null ? 'Hired' : 'Hired · $agency',
    'ARCHIVED' => 'Archived',
    _ => 'Added ${fmtDate(c['createdAt'])}',
  };
}

/// Card used in the candidates list and when choosing candidates to submit.
class CandidateCard extends StatelessWidget {
  const CandidateCard({super.key, required this.c, this.onTap, this.selected, this.footerRight});
  final Map<String, dynamic> c;
  final VoidCallback? onTap;

  /// When not null the card shows a checkbox (selection mode).
  final bool? selected;
  final String? footerRight;

  @override
  Widget build(BuildContext context) {
    final status = '${c['status']}';
    final years = c['yearsOfExperience'];
    final nat = c['nationality'] is Map ? '${c['nationality']['nameEn']}' : null;
    final sub = c['activeSubmission'] is Map ? c['activeSubmission'] as Map : null;
    final reservation = sub?['reservation'] is Map ? sub!['reservation'] as Map : null;
    final on = selected == true;
    return Semantics(
      selected: selected,
      child: AppCard(
        onTap: onTap,
        color: on ? AppColors.brandSofter : null,
        borderColor: on ? AppColors.primary : null,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CandidatePhoto(candidateId: c['id'], photoDocId: c['photoDocumentId'], name: '${c['fullName']}', size: 50),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${c['fullName']}', style: AppText.h4, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        '${c['professionTitle'] ?? '—'}',
                        style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (selected != null)
                  Icon(on ? AppIconsBold.tickSquare : AppIcons.emptySquare, color: on ? AppColors.primary : AppColors.textTertiary, size: 26)
                else
                  const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                if (years != null) MetaItem(AppIcons.briefcase, '$years yrs exp.'),
                if (nat != null) MetaItem(AppIcons.globe, nat),
                if (c['dateOfBirth'] != null) MetaItem(AppIcons.calendar, '${ageFrom(c['dateOfBirth'])} yrs'),
                MetaItem(AppIcons.hashtag, '${c['code']}'),
              ],
            ),
            const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1)),
            Row(
              children: [
                StatusChip(candidateStatusLabel(status), tone: candidateStatusTone(status)),
                const SizedBox(width: 8),
                Expanded(
                  child: reservation != null && status == 'RESERVED'
                      ? Align(
                          alignment: Alignment.centerRight,
                          child: _MiniCountdown(until: reservation['expiresAt']),
                        )
                      : Text(
                          footerRight ?? candidateWhere(c),
                          textAlign: TextAlign.end,
                          style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniCountdown extends StatelessWidget {
  const _MiniCountdown({required this.until});
  final dynamic until;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(AppIcons.timer, size: 15, color: AppColors.warningFg),
      const SizedBox(width: 4),
      Text(timeLeft(until), style: AppText.labelSmall.copyWith(color: AppColors.warningFg)),
    ],
  );
}
