import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api.dart';
import '../../core/revision.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';
import '../agencies/agency_screens.dart';
import '../candidates/candidate_common.dart';
import '../home/home_screens.dart';

enum _Step { agency, candidates, review, result }

/// Backend limit per request (BR-08).
const _maxPerSubmission = 50;

/// S-SUB-5..8: send one or more available CVs to one receiving agency.
/// Starts from an agency (pick candidates), a candidate (pick agency), or nothing (both).
class SubmitFlowScreen extends ConsumerStatefulWidget {
  const SubmitFlowScreen({super.key, this.agencyId, this.candidateId});
  final int? agencyId;
  final int? candidateId;
  @override
  ConsumerState<SubmitFlowScreen> createState() => _SubmitFlowScreenState();
}

class _SubmitFlowScreenState extends ConsumerState<SubmitFlowScreen> {
  _Step _step = _Step.agency;
  Map<String, dynamic>? _agency;
  final _selected = <int, Map<String, dynamic>>{}; // id → candidate card
  List<Map<String, dynamic>>? _available;
  Object? _loadError;
  String _search = '';
  bool _sending = false;
  bool _booting = true;
  Map<String, dynamic>? _result;
  String? _banner;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    final api = ref.read(apiProvider);
    try {
      if (widget.candidateId != null) {
        final c = await api.get<Map<String, dynamic>>('/candidates/${widget.candidateId}');
        _selected[(c['id'] as num).toInt()] = c;
      }
      if (widget.agencyId != null) {
        _agency = await api.get<Map<String, dynamic>>('/agencies/${widget.agencyId}');
        _step = widget.candidateId != null ? _Step.review : _Step.candidates;
      }
    } catch (e) {
      _loadError = e;
    }
    if (_step == _Step.candidates) await _loadAvailable();
    if (mounted) setState(() => _booting = false);
  }

  Future<void> _loadAvailable() async {
    setState(() => _loadError = null);
    try {
      final r = await ref.read(apiProvider).get<Map<String, dynamic>>('/candidates', query: {'status': 'AVAILABLE', 'pageSize': 100, 'sort': 'newest'});
      if (mounted) setState(() => _available = [for (final e in r['data'] as List) Map<String, dynamic>.from(e as Map)]);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _goto(_Step s) {
    setState(() {
      _step = s;
      _banner = null;
    });
    if (s == _Step.candidates && _available == null) _loadAvailable();
  }

  void _back() {
    switch (_step) {
      case _Step.agency || _Step.result:
        Navigator.of(context).maybePop();
      case _Step.candidates:
        widget.agencyId != null ? Navigator.of(context).maybePop() : _goto(_Step.agency);
      case _Step.review:
        if (widget.candidateId != null && _selected.length == 1 && widget.agencyId == null) {
          _goto(_Step.agency);
        } else if (widget.candidateId != null && widget.agencyId != null) {
          Navigator.of(context).maybePop();
        } else {
          _goto(_Step.candidates);
        }
    }
  }

  Future<void> _submit() async {
    setState(() {
      _sending = true;
      _banner = null;
    });
    try {
      final r = await ref.read(apiProvider).post<Map<String, dynamic>>('/submissions', {'demandAgencyId': _agency!['id'], 'candidateIds': _selected.keys.toList()});
      ref.read(dataRevisionProvider.notifier).bump();
      ref.invalidate(homeProvider);
      setState(() {
        _result = r;
        _step = _Step.result;
      });
    } on ApiException catch (e) {
      final skipped = e.details is Map ? (e.details as Map)['skipped'] : null;
      if (skipped is List) {
        ref.read(dataRevisionProvider.notifier).bump();
        setState(() {
          _result = {'submitted': const [], 'skipped': skipped};
          _step = _Step.result;
        });
      } else {
        setState(() => _banner = e.fieldErrors['demandAgencyId'] ?? e.fieldErrors['candidateIds'] ?? e.message);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String get _subtitle => switch (_step) {
    _Step.agency => 'Choose the receiving agency',
    _Step.candidates => _agency == null ? '' : '${_agency!['name']} · ${agencyLocation(_agency!)}',
    _Step.review => 'Check and send',
    _Step.result => '',
  };

  String get _title => switch (_step) {
    _Step.agency => 'Submit CV',
    _Step.candidates => 'Select Candidates',
    _Step.review => 'Review Submission',
    _Step.result => 'Submission Sent',
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == _Step.agency || _step == _Step.result || (_step == _Step.candidates && widget.agencyId != null),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              PageTopBar(title: _title, subtitle: _subtitle.isEmpty ? null : _subtitle, onBack: _back),
              Expanded(
                child: _booting
                    ? const Center(child: CircularProgressIndicator())
                    : (_loadError != null && _step != _Step.candidates)
                    ? Center(
                        child: ErrorState(
                          error: _loadError!,
                          onRetry: () {
                            setState(() => _booting = true);
                            _boot();
                          },
                        ),
                      )
                    : switch (_step) {
                        _Step.agency => Column(
                          children: [
                            if (_selected.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                                child: NoteBox(
                                  icon: AppIcons.send,
                                  text: 'Sending ${_selected.values.first['fullName']}${_selected.length > 1 ? ' and ${_selected.length - 1} more' : ''}. Choose who receives the CV.',
                                ),
                              ),
                            Expanded(
                              child: AgencyPicker(
                                bottomPadding: 24,
                                selectedId: (_agency?['id'] as num?)?.toInt() ?? -1,
                                onTap: (a) {
                                  setState(() => _agency = a);
                                  _goto(_selected.isNotEmpty ? _Step.review : _Step.candidates);
                                },
                              ),
                            ),
                          ],
                        ),
                        _Step.candidates => _candidatesStep(),
                        _Step.review => _reviewStep(),
                        _Step.result => _resultStep(),
                      },
              ),
            ],
          ),
        ),
        bottomNavigationBar: _booting ? null : _bottom(),
      ),
    );
  }

  Widget? _bottom() => switch (_step) {
    _Step.candidates => BottomActionBar(
      note: _selected.isEmpty ? 'Tap a card to select it' : '${_selected.length} selected · tap a card to deselect',
      noteIcon: AppIcons.tickCircle,
      child: AppButton(
        label: _selected.isEmpty ? 'Select candidates' : 'Continue with ${_selected.length} candidate${_selected.length == 1 ? '' : 's'}',
        onPressed: _selected.isEmpty ? null : () => _goto(_Step.review),
      ),
    ),
    _Step.review => BottomActionBar(
      note: 'The agency is notified right away',
      noteIcon: AppIcons.bell,
      child: AppButton(
        label: 'Submit ${_selected.length} CV${_selected.length == 1 ? '' : 's'}',
        icon: AppIcons.send,
        loading: _sending,
        onPressed: _selected.isEmpty || _agency == null ? null : _submit,
      ),
    ),
    _Step.result => BottomActionBar(
      child: Row(
        children: [
          Expanded(
            child: AppButton(label: 'Done', kind: ButtonKind.secondary, onPressed: () => Navigator.of(context).maybePop()),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AppButton(label: 'Track CVs', onPressed: () => context.go('/supply/submissions')),
          ),
        ],
      ),
    ),
    _Step.agency => null,
  };

  Widget _candidatesStep() {
    if (_loadError != null) {
      return Center(
        child: ErrorState(error: _loadError!, onRetry: _loadAvailable),
      );
    }
    if (_available == null) {
      return ListView(padding: const EdgeInsets.all(20), children: const [SkeletonCard(height: 120), SizedBox(height: 12), SkeletonCard(height: 120)]);
    }
    final q = _search.toLowerCase();
    final shown = _available!.where((c) => q.isEmpty || '${c['fullName']} ${c['code']} ${c['professionTitle']}'.toLowerCase().contains(q)).toList();
    final allShownSelected = shown.isNotEmpty && shown.every((c) => _selected.containsKey((c['id'] as num).toInt()));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SearchBox(hint: 'Search your candidates…', onChanged: (v) => setState(() => _search = v)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
          child: Row(
            children: [
              Expanded(
                child: Text('${_selected.length} of ${_available!.length} available selected', style: AppText.label.copyWith(color: AppColors.textSecondary)),
              ),
              if (shown.isNotEmpty)
                TextLink(
                  allShownSelected ? 'Clear all' : 'Select all',
                  onTap: () {
                    setState(() {
                      if (allShownSelected) {
                        for (final c in shown) {
                          _selected.remove((c['id'] as num).toInt());
                        }
                      } else {
                        for (final c in shown) {
                          if (_selected.length >= _maxPerSubmission) break;
                          _selected[(c['id'] as num).toInt()] = c;
                        }
                      }
                    });
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: _available!.isEmpty
              ? EmptyState(
                  icon: AppIcons.candidates,
                  title: 'No available candidates',
                  message: 'Only available candidates can be submitted. Add a candidate or wait for a CV to come back.',
                  action: AppButton(label: 'Add candidate', icon: AppIcons.addUser, expand: false, onPressed: () => context.push('/supply/candidates/new')),
                )
              : shown.isEmpty
              ? const EmptyState(icon: AppIcons.search, title: 'No matches', message: 'Try another name or code.')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final c = shown[i];
                    final id = (c['id'] as num).toInt();
                    final on = _selected.containsKey(id);
                    return CandidateCard(
                      c: c,
                      selected: on,
                      onTap: () {
                        if (!on && _selected.length >= _maxPerSubmission) {
                          showToast(context, 'You can send up to $_maxPerSubmission CVs at once', error: true);
                          return;
                        }
                        setState(() => on ? _selected.remove(id) : _selected[id] = c);
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _reviewStep() {
    final a = _agency!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        if (_banner != null) ...[NoteBox(tone: Tone.error, icon: AppIcons.danger, text: _banner!), const SizedBox(height: 14)],
        Row(
          children: [
            Expanded(child: Text('Receiving agency', style: AppText.h4.copyWith(fontSize: 17))),
            if (widget.agencyId == null) TextLink('Change', icon: AppIcons.edit, onTap: () => _goto(_Step.agency)),
          ],
        ),
        const SizedBox(height: 10),
        AgencyCard(a: a),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(child: Text('Candidates (${_selected.length})', style: AppText.h4.copyWith(fontSize: 17))),
            TextLink('Add more', icon: AppIcons.add, onTap: () => _goto(_Step.candidates)),
          ],
        ),
        const SizedBox(height: 10),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              for (final (i, c) in _selected.values.indexed) ...[
                if (i > 0) const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      CandidatePhoto(candidateId: c['id'], photoDocId: c['photoDocumentId'], name: '${c['fullName']}', size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${c['fullName']}', style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(
                              '${c['professionTitle'] ?? ''} · ${c['code']}',
                              style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove ${c['fullName']}',
                        icon: const Icon(AppIcons.close, size: 20, color: AppColors.textSecondary),
                        onPressed: () => setState(() => _selected.remove((c['id'] as num).toInt())),
                      ),
                    ],
                  ),
                ),
              ],
              if (_selected.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('No candidates selected.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        NoteBox(
          icon: AppIcons.timer,
          title: 'What happens next',
          text:
              '${a['name']} can reserve each CV for 72 hours to market it to their clients. While a CV is with them, it can’t be sent to another agency. '
              'If they don’t select the candidate in time, the CV comes back to you as Available.',
        ),
      ],
    );
  }

  Widget _resultStep() {
    final submitted = _result?['submitted'] as List? ?? const [];
    final skipped = _result?['skipped'] as List? ?? const [];
    final ok = submitted.isNotEmpty;
    String reason(Map s) => switch ('${s['reason']}') {
      'CV_NOT_READY' => 'The CV isn’t ready yet',
      'NOT_AVAILABLE' => 'No longer available${s['status'] != null ? ' (${candidateStatusLabel('${s['status']}').toLowerCase()})' : ''}',
      'NOT_FOUND' => 'Candidate not found',
      _ => 'Couldn’t be submitted',
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(color: ok ? AppColors.successBg : AppColors.errorBg, shape: BoxShape.circle),
            child: Icon(ok ? AppIconsBold.tickCircle : AppIcons.danger, size: 44, color: ok ? AppColors.success : AppColors.error),
          ),
        ),
        const SizedBox(height: 18),
        Text(ok ? '${submitted.length} CV${submitted.length == 1 ? '' : 's'} sent' : 'Nothing was sent', style: AppText.h1, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(
          ok ? '${_agency?['name']} was notified and can now reserve ${submitted.length == 1 ? 'it' : 'them'}.' : 'None of the selected candidates could be submitted.',
          style: AppText.body.copyWith(color: AppColors.textSecondary),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 22),
        if (ok) ...[
          Text('Sent', style: AppText.h4.copyWith(fontSize: 17)),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (final (i, s) in submitted.indexed) ...[
                  if (i > 0) const Divider(),
                  InkWell(
                    onTap: () => context.push('/supply/submissions/${s['submissionId']}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          const Icon(AppIconsBold.tickCircle, size: 20, color: AppColors.success),
                          const SizedBox(width: 10),
                          Expanded(child: Text('${s['fullName']}', style: AppText.label)),
                          const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (skipped.isNotEmpty) ...[
          Text('Not sent (${skipped.length})', style: AppText.h4.copyWith(fontSize: 17)),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (final (i, s) in skipped.indexed) ...[
                  if (i > 0) const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        const Icon(AppIcons.closeCircle, size: 20, color: AppColors.error),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${s['fullName'] ?? 'Candidate #${s['candidateId']}'}', style: AppText.label),
                              Text(reason(s as Map), style: AppText.bodySmall.copyWith(color: AppColors.errorFg)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
