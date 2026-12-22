import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/revision.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';
import '../files/file_viewer.dart';
import '../home/home_screens.dart';
import '../profile/profile_screens.dart';
import 'candidate_common.dart';

final candidateProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) {
  ref.watch(dataRevisionProvider);
  return ref.read(apiProvider).get<Map<String, dynamic>>('/candidates/$id');
});

final candidateActivityProvider = FutureProvider.autoDispose.family<List, int>((ref, id) async {
  ref.watch(dataRevisionProvider);
  final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/candidates/$id/activity');
  return r['data'] as List;
});

String documentTypeLabel(Map d) => switch ('${d['type']}') {
  'PHOTO' => 'Candidate photo',
  'PASSPORT_IMAGE' => 'Passport data page',
  'PASSPORT_COPY' => 'Passport copy',
  _ => (d['label'] as String?)?.isNotEmpty == true ? '${d['label']}' : 'Supporting document',
};

/// S-CAN-2: everything about one candidate, where their CV is, and what can be done next.
class CandidateDetailScreen extends ConsumerWidget {
  const CandidateDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(candidateProvider(id));
    final c = async.value;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(
              title: 'Candidate Details',
              trailing: c == null ? null : _Actions(c: c),
            ),
            Expanded(
              child: async.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () =>
                    ListView(padding: const EdgeInsets.all(20), children: const [SkeletonCard(height: 170), SizedBox(height: 16), SkeletonCard(height: 220), SizedBox(height: 16), SkeletonCard()]),
                error: (e, _) => Center(
                  child: ErrorState(error: e, onRetry: () => ref.invalidate(candidateProvider(id))),
                ),
                data: (c) => RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(candidateActivityProvider(id));
                    ref.invalidate(candidateProvider(id));
                    await ref.read(candidateProvider(id).future);
                  },
                  child: _Body(c: c),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: c == null ? null : _BottomBar(c: c),
    );
  }
}

// ───────────────────────────── Actions ─────────────────────────────

Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function(Api api) call, String done) async {
  try {
    await call(ref.read(apiProvider));
    ref.read(dataRevisionProvider.notifier).bump();
    ref.invalidate(homeProvider);
    if (context.mounted) showToast(context, done);
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  }
}

Future<void> archiveCandidate(BuildContext context, WidgetRef ref, Map c) async {
  final ok = await confirmDialog(
    context,
    title: 'Archive ${c['fullName']}?',
    message: 'Archived candidates leave your active list and can’t be submitted. You can restore them at any time.',
    confirmLabel: 'Archive',
    danger: true,
  );
  if (ok && context.mounted) await _run(context, ref, (api) => api.post('/candidates/${c['id']}/archive'), 'Candidate archived');
}

Future<void> restoreCandidate(BuildContext context, WidgetRef ref, Map c) => _run(context, ref, (api) => api.post('/candidates/${c['id']}/restore'), 'Candidate restored. They’re available again.');

class _Actions extends ConsumerWidget {
  const _Actions({required this.c});
  final Map<String, dynamic> c;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = '${c['status']}';
    final archived = status == 'ARCHIVED';
    return MoreMenu(
      items: [
        if (!archived) ('Edit details', AppIcons.userEdit, () => context.push('/supply/candidates/${c['id']}/edit'), false),
        if (!archived) ('Regenerate CV', AppIcons.refresh, () => _run(context, ref, (api) => api.post('/candidates/${c['id']}/cv/regenerate'), 'A new CV version was generated'), false),
        if (status == 'AVAILABLE' && c['activeSubmission'] == null) ('Archive candidate', AppIcons.archive, () => archiveCandidate(context, ref, c), true),
        if (archived) ('Restore candidate', AppIcons.refresh, () => restoreCandidate(context, ref, c), false),
      ],
    );
  }
}

class _BottomBar extends ConsumerWidget {
  const _BottomBar({required this.c});
  final Map<String, dynamic> c;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = '${c['status']}';
    final sub = c['activeSubmission'] is Map ? c['activeSubmission'] as Map : null;
    final reservation = sub?['reservation'] is Map ? sub!['reservation'] as Map : null;
    final cvReady = c['cv']?['status'] == 'READY';
    return switch (status) {
      'AVAILABLE' => BottomActionBar(
        note: cvReady ? 'Send this CV to a receiving agency' : 'The CV isn’t ready. Pull down to refresh, or tap Regenerate in the CV section.',
        noteIcon: cvReady ? AppIcons.send : AppIcons.clock,
        child: AppButton(label: 'Submit CV', icon: AppIcons.send, onPressed: c['canSubmit'] == true ? () => context.push('/supply/submit?candidateId=${c['id']}') : null),
      ),
      'RESERVED' => BottomActionBar(
        note: reservation == null ? 'Reserved by a receiving agency' : 'Exclusively reserved until ${fmtDateTime(reservation['expiresAt'])}',
        noteIcon: AppIcons.lock,
        child: Row(
          children: [
            const Expanded(child: AppButton(label: 'Submit CV', onPressed: null)),
            if (sub != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(label: 'View submission', kind: ButtonKind.secondary, onPressed: () => context.push('/supply/submissions/${sub['id']}')),
              ),
            ],
          ],
        ),
      ),
      'ARCHIVED' => BottomActionBar(
        note: 'Archived ${fmtDate(c['archivedAt'])}. Restore to edit or submit.',
        noteIcon: AppIcons.archive,
        child: AppButton(label: 'Restore candidate', icon: AppIcons.refresh, onPressed: () => restoreCandidate(context, ref, c)),
      ),
      _ => BottomActionBar(
        note: sub == null ? null : 'With ${sub['demandAgency']?['name'] ?? 'a receiving agency'} since ${fmtDate(sub['submittedAt'])}',
        noteIcon: AppIcons.building,
        child: AppButton(label: 'View submission', icon: AppIcons.submissions, onPressed: sub == null ? null : () => context.push('/supply/submissions/${sub['id']}')),
      ),
    };
  }
}

// ───────────────────────────── Body ─────────────────────────────

class _Body extends ConsumerWidget {
  const _Body({required this.c});
  final Map<String, dynamic> c;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = (c['id'] as num).toInt();
    final status = '${c['status']}';
    final sub = c['activeSubmission'] is Map ? Map<String, dynamic>.from(c['activeSubmission'] as Map) : null;
    final reservation = sub?['reservation'] is Map ? sub!['reservation'] as Map : null;
    final agencyName = '${sub?['demandAgency']?['name'] ?? 'The receiving agency'}';
    final activity = ref.watch(candidateActivityProvider(id));
    final skills = [for (final s in (c['skills'] as List? ?? const [])) '$s'];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        _Header(c: c),
        if (status == 'RESERVED' && reservation != null) ...[
          const SizedBox(height: 22),
          const SectionHeader('Recruitment status'),
          CountdownPanel(startedAt: reservation['startedAt'], expiresAt: reservation['expiresAt'], title: 'Exclusive reservation ends in', subtitle: 'Reserved by $agencyName'),
          const SizedBox(height: 12),
          NoteBox(
            tone: Tone.warning,
            icon: AppIcons.lock,
            text:
                '$agencyName is marketing this CV under a 72-hour reservation, so it can’t be submitted to another agency. '
                'If no sponsor is found by ${fmtDateTime(reservation['expiresAt'])}, it returns to you as Available.',
          ),
        ] else if (status == 'SUBMITTED' && sub != null) ...[
          const SizedBox(height: 22),
          const SectionHeader('Recruitment status'),
          NoteBox(
            tone: Tone.info,
            icon: AppIcons.send,
            title: 'Waiting at $agencyName',
            text:
                'Submitted ${fmtDateTime(sub['submittedAt'])}. They can reserve it for 72 hours or decide on it. '
                'While it’s there, it can’t go to another agency.',
          ),
        ] else if ((status == 'SELECTED' || status == 'HIRED') && sub != null) ...[
          const SizedBox(height: 22),
          const SectionHeader('Recruitment status'),
          NoteBox(
            tone: Tone.success,
            icon: AppIcons.tickCircle,
            title: status == 'HIRED' ? 'Hired by $agencyName' : 'Selected by $agencyName',
            text: status == 'HIRED' ? 'Hiring is confirmed. Follow the post-hiring procedures from the submission.' : 'They found a sponsor and are recording the sponsor and contract details.',
          ),
        ],
        const SizedBox(height: 22),
        const SectionHeader('Candidate information'),
        DetailCard(
          rows: [
            ('Candidate code', '${c['code']}'),
            ('Profession', c['professionTitle'] as String?),
            ('Experience', c['yearsOfExperience'] == null ? null : '${c['yearsOfExperience']} years'),
            ('Nationality', c['nationality']?['nameEn'] as String?),
            ('Residence', c['residenceCountry']?['nameEn'] as String?),
            ('Date of birth', c['dateOfBirth'] == null ? null : '${fmtDate(c['dateOfBirth'])} · ${ageFrom(c['dateOfBirth'])} yrs'),
            ('Phone', c['phone'] as String?),
            ('Email', c['email'] as String?),
            ('Added by', c['createdBy']?['fullName'] as String?),
            ('Added on', fmtDate(c['createdAt'])),
          ],
        ),
        if (skills.isNotEmpty || (c['qualifications'] as String?)?.isNotEmpty == true) ...[
          const SizedBox(height: 22),
          const SectionHeader('Skills & qualifications'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (skills.isNotEmpty) TagWrap(skills),
                if (skills.isNotEmpty && (c['qualifications'] as String?)?.isNotEmpty == true) const SizedBox(height: 14),
                if ((c['qualifications'] as String?)?.isNotEmpty == true) Text('${c['qualifications']}', style: AppText.body.copyWith(height: 1.6)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        const SectionHeader('Generated CV'),
        _CvCard(c: c),
        const SizedBox(height: 22),
        SectionHeader('Documents', action: status == 'ARCHIVED' ? null : 'Add', onAction: () => addCandidateDocument(context, ref, c)),
        _Documents(c: c),
        const SizedBox(height: 22),
        const SectionHeader('Submission history'),
        _SubmissionHistory(items: c['submissions'] as List? ?? const []),
        const SizedBox(height: 22),
        const SectionHeader('Activity'),
        activity.when(
          loading: () => const SkeletonCard(height: 140),
          error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(candidateActivityProvider(id))),
          data: (items) => ActivityList(items: items),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.c});
  final Map<String, dynamic> c;
  @override
  Widget build(BuildContext context) {
    final status = '${c['status']}';
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CandidatePhoto(candidateId: c['id'], photoDocId: c['photoDocumentId'], name: '${c['fullName']}', size: 72),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c['fullName']}', style: AppText.h2),
                    Text('${c['professionTitle'] ?? ''}', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              if (c['nationality'] is Map) MetaItem(AppIcons.location, '${c['nationality']['nameEn']}'),
              if (c['yearsOfExperience'] != null) MetaItem(AppIcons.briefcase, '${c['yearsOfExperience']} yrs experience'),
              MetaItem(AppIcons.calendar, 'Added ${fmtDate(c['createdAt'])}'),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Row(
              children: [
                Expanded(
                  child: Text('CV status', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                ),
                StatusChip(candidateStatusLabel(status), tone: candidateStatusTone(status)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CvCard extends ConsumerWidget {
  const _CvCard({required this.c});
  final Map<String, dynamic> c;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cv = c['cv'] is Map ? c['cv'] as Map : null;
    final status = '${cv?['status'] ?? 'NONE'}';
    final ready = status == 'READY';
    final (label, tone) = switch (status) {
      'READY' => ('Ready', Tone.success),
      'FAILED' => ('Failed', Tone.error),
      'NONE' => ('Not generated', Tone.neutral),
      _ => ('Preparing', Tone.warning),
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(AppIcons.document, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cv == null ? 'No CV yet' : 'CV · version ${cv['version']}', style: AppText.labelLarge),
                    Text(
                      cv?['generatedAt'] != null ? 'Generated ${fmtDateTime(cv!['generatedAt'])}' : 'Built by MyCV from the candidate’s details',
                      style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              StatusChip(label, tone: tone),
            ],
          ),
          if (status == 'FAILED') ...[const SizedBox(height: 12), const NoteBox(tone: Tone.error, text: 'The CV couldn’t be generated. Try again; if it keeps failing, check the photo.')],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'View CV',
                  icon: AppIcons.eye,
                  small: true,
                  onPressed: ready
                      ? () => context.push(
                          '/file',
                          extra: FileRef(path: '/candidates/${c['id']}/cv/file', name: 'CV · ${c['fullName']}', mimeType: 'application/pdf', note: 'Version ${cv!['version']}'),
                        )
                      : null,
                ),
              ),
              if (c['status'] != 'ARCHIVED') ...[
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Regenerate',
                    icon: AppIcons.refresh,
                    small: true,
                    kind: ButtonKind.secondary,
                    onPressed: () => _run(context, ref, (api) => api.post('/candidates/${c['id']}/cv/regenerate'), 'A new CV version was generated'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Documents ─────────────────────────────

/// Photo and passport image are replaced; passport copies and supporting documents are added.
Future<void> addCandidateDocument(BuildContext context, WidgetRef ref, Map c, {String? type}) async {
  final kind =
      type ??
      await showModalBottomSheet<String>(
        useRootNavigator: true,
        context: context,
        showDragHandle: true,
        backgroundColor: Colors.white,
        builder: (s) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text('Add a document', style: AppText.h3),
                ),
                for (final (t, label, hint, icon) in const [
                  ('SUPPORTING', 'Supporting document', 'Certificates, references, licences', AppIcons.document),
                  ('PASSPORT_COPY', 'Passport copy', 'Other passport pages', AppIcons.personalCard),
                  ('PHOTO', 'Replace photo', 'Shown on the CV. JPG or PNG', AppIcons.gallery),
                  ('PASSPORT_IMAGE', 'Replace passport data page', 'Private to your agency', AppIcons.lock),
                ])
                  ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                    leading: IconBadge(icon, size: 40),
                    title: Text(label, style: AppText.labelLarge),
                    subtitle: Text(hint, style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                    onTap: () => Navigator.pop(s, t),
                  ),
              ],
            ),
          ),
        ),
      );
  if (kind == null || !context.mounted) return;

  String? label;
  if (kind == 'SUPPORTING') {
    label = await _askLabel(context);
    if (label == null || !context.mounted) return;
  }
  final file = await pickAndUpload(context, ref.read(apiProvider), imagesOnly: kind == 'PHOTO', title: kind == 'PHOTO' ? 'Candidate photo' : 'Add a document');
  if (file == null || !context.mounted) return;
  await _run(
    context,
    ref,
    (api) => api.post('/candidates/${c['id']}/documents', {'type': kind, 'fileId': file.id, if (label != null && label.isNotEmpty) 'label': label}),
    kind == 'PHOTO' ? 'Photo updated. The CV was regenerated.' : (kind == 'PASSPORT_IMAGE' ? 'Passport data page replaced' : 'Document added'),
  );
}

Future<String?> _askLabel(BuildContext context) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('What is this document?', style: AppText.h3),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 190,
        decoration: const InputDecoration(hintText: 'e.g. Driving licence'),
        onSubmitted: (v) => Navigator.pop(c, v.trim()),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        Row(
          children: [
            Expanded(
              child: AppButton(label: 'Cancel', kind: ButtonKind.secondary, small: true, onPressed: () => Navigator.pop(c)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(label: 'Continue', small: true, onPressed: () => Navigator.pop(c, ctrl.text.trim())),
            ),
          ],
        ),
      ],
    ),
  ).whenComplete(ctrl.dispose);
}

class _Documents extends ConsumerWidget {
  const _Documents({required this.c});
  final Map<String, dynamic> c;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = [for (final d in (c['documents'] as List? ?? const [])) Map<String, dynamic>.from(d as Map)];
    if (docs.isEmpty) {
      return AppCard(
        child: Text('No documents yet.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
      );
    }
    final archived = c['status'] == 'ARCHIVED';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < docs.length; i++) ...[
            if (i > 0) const Divider(),
            _DocRow(
              d: docs[i],
              onOpen: () => context.push(
                '/file',
                extra: FileRef(
                  path: '/candidates/${c['id']}/documents/${docs[i]['id']}/file',
                  name: documentTypeLabel(docs[i]),
                  mimeType: '${docs[i]['file']?['mimeType']}',
                  note: docs[i]['isPrivate'] == true ? 'Private · only your agency sees this' : docs[i]['file']?['originalName'] as String?,
                ),
              ),
              onReplace: archived || !(docs[i]['type'] == 'PHOTO' || docs[i]['type'] == 'PASSPORT_IMAGE') ? null : () => addCandidateDocument(context, ref, c, type: '${docs[i]['type']}'),
              onDelete: archived || docs[i]['type'] == 'PHOTO' || docs[i]['type'] == 'PASSPORT_IMAGE'
                  ? null
                  : () async {
                      final ok = await confirmDialog(
                        context,
                        title: 'Remove this document?',
                        message: '${documentTypeLabel(docs[i])} will be removed from the candidate. The history keeps a record.',
                        confirmLabel: 'Remove',
                        danger: true,
                      );
                      if (ok && context.mounted) await _run(context, ref, (api) => api.delete('/candidates/${c['id']}/documents/${docs[i]['id']}'), 'Document removed');
                    },
            ),
          ],
        ],
      ),
    );
  }
}

class _DocRow extends StatelessWidget {
  const _DocRow({required this.d, required this.onOpen, this.onReplace, this.onDelete});
  final Map<String, dynamic> d;
  final VoidCallback onOpen;
  final VoidCallback? onReplace;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) {
    final f = d['file'] is Map ? d['file'] as Map : const {};
    final pdf = f['mimeType'] == 'application/pdf';
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            IconBadge(pdf ? AppIcons.document : AppIcons.gallery, tone: d['isPrivate'] == true ? Tone.warning : Tone.brand, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(documentTypeLabel(d), style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      if (d['isPrivate'] == true) ...[const SizedBox(width: 6), const Icon(AppIcons.lock, size: 14, color: AppColors.warningFg)],
                    ],
                  ),
                  Text(
                    [if (f['originalName'] != null) '${f['originalName']}', if (f['sizeBytes'] != null) fileSizeLabel((f['sizeBytes'] as num).toInt())].join(' · '),
                    style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (onReplace != null)
              IconButton(
                tooltip: 'Replace',
                onPressed: onReplace,
                icon: const Icon(AppIcons.refresh, size: 20, color: AppColors.textSecondary),
              ),
            if (onDelete != null)
              IconButton(
                tooltip: 'Remove',
                onPressed: onDelete,
                icon: const Icon(AppIcons.trash, size: 20, color: AppColors.error),
              ),
            if (onReplace == null && onDelete == null) const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _SubmissionHistory extends StatelessWidget {
  const _SubmissionHistory({required this.items});
  final List items;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return AppCard(
        child: Text('This CV hasn’t been submitted yet.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
      );
    }
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(),
            InkWell(
              onTap: () => context.push('/supply/submissions/${items[i]['id']}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    const IconBadge(AppIcons.building, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${items[i]['demandAgency']?['name'] ?? 'Receiving agency'}', style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(
                            'Submitted ${fmtDate(items[i]['submittedAt'])}${items[i]['closedAt'] != null ? ' · closed ${fmtDate(items[i]['closedAt'])}' : ''}',
                            style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    StatusChip(submissionLabel('${items[i]['status']}'), tone: submissionTone('${items[i]['status']}')),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
