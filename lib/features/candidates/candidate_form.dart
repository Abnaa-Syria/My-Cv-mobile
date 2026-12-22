import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/lookups.dart';
import '../../core/revision.dart';
import '../../core/session.dart';
import '../../ui/fields.dart';
import '../../ui/icons.dart';
import '../../ui/kit.dart';
import '../../ui/widgets.dart';
import '../home/home_screens.dart';
import 'candidate_detail.dart';

/// "Other" in the profession list: the user types the profession instead.
const _otherProfession = 0;

const _steps = ['Personal information', 'Professional details', 'Documents', 'Review'];

/// Which step holds each field, so a server error can take the user back to it.
const _fieldStep = {
  'photoFileId': 0,
  'fullName': 0,
  'nationalityId': 0,
  'residenceCountryId': 0,
  'phone': 0,
  'email': 0,
  'dateOfBirth': 0,
  'professionId': 1,
  'professionTitle': 1,
  'yearsOfExperience': 1,
  'skills': 1,
  'qualifications': 1,
  'passportFileId': 2,
  'supportingDocuments': 2,
};

class _Doc {
  _Doc(this.file, this.type, this.label);
  final UploadedFile file;
  final String type; // SUPPORTING or PASSPORT_COPY
  final String label;
}

/// S-CAN-3 / S-CAN-4: add a candidate in four steps (BR-02: photo and passport page are required),
/// or edit an existing candidate's details on one page ([id] given).
class CandidateFormScreen extends ConsumerStatefulWidget {
  const CandidateFormScreen({super.key, this.id});
  final int? id;
  bool get isEdit => id != null;
  @override
  ConsumerState<CandidateFormScreen> createState() => _CandidateFormScreenState();
}

class _CandidateFormScreenState extends ConsumerState<CandidateFormScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _years = TextEditingController();
  final _profTitle = TextEditingController();
  final _qual = TextEditingController();
  final _skill = TextEditingController();
  final _scroll = ScrollController();

  int? _nationality;
  int? _residence;
  DateTime? _dob;
  int? _profession;
  List<String> _skills = [];
  UploadedFile? _photo;
  UploadedFile? _passport;
  final _docs = <_Doc>[];

  int _step = 0;
  bool _saving = false;
  bool _dirty = false;
  bool _loaded = false;
  Map<String, String> _errors = {};
  String? _banner;
  Map<String, dynamic>? _original;

  @override
  void initState() {
    super.initState();
    if (widget.isEdit) _loadExisting();
  }

  Future<void> _loadExisting() async {
    try {
      final c = await ref.read(apiProvider).get<Map<String, dynamic>>('/candidates/${widget.id}');
      if (!mounted) return;
      setState(() {
        _original = c;
        _name.text = '${c['fullName'] ?? ''}';
        _phone.text = '${c['phone'] ?? ''}';
        _email.text = '${c['email'] ?? ''}';
        _years.text = c['yearsOfExperience'] == null ? '' : '${c['yearsOfExperience']}';
        _qual.text = '${c['qualifications'] ?? ''}';
        _nationality = (c['nationality']?['id'] as num?)?.toInt();
        _residence = (c['residenceCountry']?['id'] as num?)?.toInt();
        // Date only: read the UTC date as stored, so no timezone can move it by a day.
        final dob = c['dateOfBirth'] == null ? null : DateTime.parse('${c['dateOfBirth']}');
        _dob = dob == null ? null : DateTime(dob.year, dob.month, dob.day);
        _profession = (c['profession']?['id'] as num?)?.toInt();
        if (_profession == null && (c['professionTitle'] as String?)?.isNotEmpty == true) {
          _profession = _otherProfession;
          _profTitle.text = '${c['professionTitle']}';
        }
        _skills = [for (final s in (c['skills'] as List? ?? const [])) '$s'];
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _banner = ApiException.from(e).message);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _years, _profTitle, _qual, _skill]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _touch() {
    if (!_dirty) setState(() => _dirty = true);
  }

  /// Marks the form as changed and clears that field's error as soon as the user fixes it.
  void _edited(String field) {
    _touch();
    if (_errors.containsKey(field)) setState(() => _errors.remove(field));
  }

  // ───────────── Validation ─────────────

  Map<String, String> _validate(int step) {
    final e = <String, String>{};
    if (step == 0) {
      if (!widget.isEdit && _photo == null) e['photoFileId'] = 'Add the candidate’s photo';
      if (_name.text.trim().length < 2) e['fullName'] = 'Enter the full name';
      if (_nationality == null) e['nationalityId'] = 'Choose a nationality';
      if (_residence == null) e['residenceCountryId'] = 'Choose the country of residence';
      final phone = _phone.text.trim();
      if (phone.isEmpty) {
        e['phone'] = 'Enter a phone number';
      } else if (!RegExp(r'^\+?[0-9 ()-]{6,20}$').hasMatch(phone)) {
        e['phone'] = 'Enter a valid phone number, e.g. +20 10 1234 5678';
      }
      final email = _email.text.trim();
      if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) e['email'] = 'Enter a valid email address';
    }
    if (step == 1) {
      if (_profession == null) e['professionId'] = 'Choose a profession';
      if (_profession == _otherProfession && _profTitle.text.trim().length < 2) e['professionTitle'] = 'Enter the profession';
      final y = _years.text.trim();
      if (y.isNotEmpty && (int.tryParse(y) == null || int.parse(y) > 60)) e['yearsOfExperience'] = 'Enter years from 0 to 60';
    }
    if (step == 2 && !widget.isEdit && _passport == null) e['passportFileId'] = 'Upload the passport data page';
    return e;
  }

  void _next() {
    final e = _validate(_step);
    setState(() {
      _errors = e;
      _banner = null;
    });
    if (e.isNotEmpty) return;
    setState(() => _step++);
    _scroll.jumpTo(0);
  }

  void _back() {
    if (_step > 0 && !widget.isEdit) {
      setState(() {
        _step--;
        _errors = {};
      });
      _scroll.jumpTo(0);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // ───────────── Saving ─────────────

  Map<String, dynamic> _fields() {
    final y = _years.text.trim();
    return {
      'fullName': _name.text.trim(),
      'nationalityId': _nationality,
      'residenceCountryId': _residence,
      'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
      'dateOfBirth': _dob == null ? null : DateTime.utc(_dob!.year, _dob!.month, _dob!.day).toIso8601String(),
      if (_profession == _otherProfession) ...{'professionId': null, 'professionTitle': _profTitle.text.trim()} else 'professionId': _profession,
      if (y.isNotEmpty) 'yearsOfExperience': int.parse(y),
      'skills': _skills,
      'qualifications': _qual.text.trim().isEmpty ? null : _qual.text.trim(),
    };
  }

  Future<void> _save() async {
    // Check every step before sending (the user may have jumped back from Review).
    final all = <String, String>{for (var s = 0; s < (widget.isEdit ? 2 : 3); s++) ..._validate(s)};
    if (all.isNotEmpty) {
      setState(() {
        _errors = all;
        if (!widget.isEdit) _step = _fieldStep[all.keys.first] ?? 0;
      });
      return;
    }
    setState(() {
      _saving = true;
      _banner = null;
      _errors = {};
    });
    final api = ref.read(apiProvider);
    try {
      if (widget.isEdit) {
        final body = _fields();
        // Only send what changed (the backend logs which fields changed and tells the receiving agency).
        final o = _original!;
        final before = {
          'fullName': o['fullName'],
          'nationalityId': o['nationality']?['id'],
          'residenceCountryId': o['residenceCountry']?['id'],
          'phone': o['phone'],
          'email': o['email'],
          'dateOfBirth': o['dateOfBirth'] == null ? null : DateTime.parse('${o['dateOfBirth']}').toUtc().toIso8601String(),
          'professionId': o['profession']?['id'],
          'professionTitle': o['professionTitle'],
          'yearsOfExperience': o['yearsOfExperience'],
          'skills': o['skills'] ?? const [],
          'qualifications': o['qualifications'],
        };
        body.removeWhere((k, v) => k == 'skills' ? (v as List).join('|') == (before[k] as List).join('|') : '${before[k]}' == '$v' || (before[k] == null && v == null));
        if (body.isEmpty) {
          if (mounted) Navigator.of(context).pop();
          return;
        }
        await api.patch('/candidates/${widget.id}', body);
        ref.read(dataRevisionProvider.notifier).bump();
        ref.invalidate(candidateProvider(widget.id!));
        if (!mounted) return;
        setState(() => _dirty = false);
        showToast(context, 'Details saved. The CV was regenerated.');
        Navigator.of(context).pop();
      } else {
        final body = {
          ..._fields(),
          'photoFileId': _photo!.id,
          'passportFileId': _passport!.id,
          if (_docs.isNotEmpty)
            'supportingDocuments': [
              for (final d in _docs) {'fileId': d.file.id, 'type': d.type, if (d.label.isNotEmpty) 'label': d.label},
            ],
        }..removeWhere((k, v) => v == null);
        final r = await api.post<Map<String, dynamic>>('/candidates', body);
        ref.read(dataRevisionProvider.notifier).bump();
        ref.invalidate(homeProvider);
        if (!mounted) return;
        setState(() => _dirty = false);
        showToast(context, '${_name.text.trim()} was added. Their CV is ready.');
        context.pushReplacement('/supply/candidates/${r['id']}');
      }
    } on ApiException catch (e) {
      final fe = e.fieldErrors;
      setState(() {
        _errors = fe;
        _banner = fe.isEmpty ? e.message : 'Check the highlighted fields.';
        if (fe.isNotEmpty && !widget.isEdit) {
          final firstKey = fe.keys.map((k) => k.split('.').first).first;
          _step = _fieldStep[firstKey] ?? _step;
        }
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    return confirmDialog(
      context,
      title: 'Discard changes?',
      message: widget.isEdit ? 'Your changes to this candidate won’t be saved.' : 'The candidate won’t be added and the files you uploaded won’t be kept.',
      confirmLabel: 'Discard',
      danger: true,
    );
  }

  // ───────────── UI ─────────────

  @override
  Widget build(BuildContext context) {
    final lookups = ref.watch(lookupsProvider);
    final title = widget.isEdit ? 'Edit Candidate' : 'Add Candidate';
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          setState(() => _dirty = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              PageTopBar(title: title, subtitle: widget.isEdit ? 'Changes regenerate the CV' : 'Step ${_step + 1} of 4 · ${_steps[_step]}', onBack: _back),
              if (!widget.isEdit)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: StepBar(total: 4, done: _step),
                ),
              Expanded(
                child: lookups.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: ErrorState(error: e, onRetry: () => ref.invalidate(lookupsProvider)),
                  ),
                  data: (l) => widget.isEdit && !_loaded
                      ? (_banner != null
                            ? Center(
                                child: ErrorState(
                                  error: ApiException(code: 'LOAD', message: _banner!),
                                  onRetry: _loadExisting,
                                ),
                              )
                            : const Center(child: CircularProgressIndicator()))
                      : ListView(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                          children: [
                            if (_banner != null) ...[NoteBox(tone: Tone.error, icon: AppIcons.danger, text: _banner!), const SizedBox(height: 16)],
                            if (widget.isEdit) ...[
                              const NoteBox(text: 'To change the photo or documents, use the Documents section on the candidate’s page.'),
                              const SizedBox(height: 18),
                              ..._personal(l),
                              const SizedBox(height: 24),
                              ..._professional(l),
                            ] else
                              ...switch (_step) {
                                0 => _personal(l),
                                1 => _professional(l),
                                2 => _documents(),
                                _ => _review(l),
                              },
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: BottomActionBar(
          child: Row(
            children: [
              Expanded(
                child: AppButton(label: _step == 0 || widget.isEdit ? 'Cancel' : 'Back', kind: ButtonKind.secondary, onPressed: _saving ? null : _back),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(label: widget.isEdit ? 'Save changes' : (_step < 3 ? 'Continue' : 'Add candidate'), loading: _saving, onPressed: widget.isEdit || _step == 3 ? _save : _next),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: AppText.h4.copyWith(fontSize: 17)),
      const SizedBox(height: 12),
      AppCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 16), children[i]],
          ],
        ),
      ),
    ],
  );

  List<Widget> _personal(Lookups l) => [
    if (!widget.isEdit) ...[
      _PhotoCard(
        photo: _photo,
        error: _errors['photoFileId'],
        onPick: () async {
          final f = await pickAndUpload(context, ref.read(apiProvider), imagesOnly: true, title: 'Candidate photo');
          if (f != null) {
            setState(() {
              _photo = f;
              _errors.remove('photoFileId');
            });
            _touch();
          }
        },
      ),
      const SizedBox(height: 16),
    ],
    _section('Personal information', [
      AppTextField(
        label: 'Full name',
        required: true,
        controller: _name,
        icon: AppIcons.profile,
        hint: 'As written in the passport',
        error: _errors['fullName'],
        onChanged: (_) => _edited('fullName'),
        maxLength: 190,
      ),
      SelectField(
        label: 'Nationality',
        required: true,
        icon: AppIcons.globe,
        items: l.countries,
        value: _nationality,
        error: _errors['nationalityId'],
        onChanged: (v) {
          setState(() {
            _nationality = v;
            _residence ??= v; // most candidates live in their own country
            _errors.remove('residenceCountryId');
          });
          _edited('nationalityId');
        },
      ),
      SelectField(
        label: 'Country of residence',
        required: true,
        icon: AppIcons.location,
        items: l.countries,
        value: _residence,
        error: _errors['residenceCountryId'],
        onChanged: (v) {
          setState(() => _residence = v);
          _edited('residenceCountryId');
        },
      ),
      AppTextField(
        label: 'Phone number',
        required: true,
        controller: _phone,
        icon: AppIcons.call,
        hint: '+20 10 1234 5678',
        keyboardType: TextInputType.phone,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ()-]'))],
        helper: 'Include the country code',
        error: _errors['phone'],
        onChanged: (_) => _edited('phone'),
      ),
      AppTextField(
        label: 'Email address',
        controller: _email,
        icon: AppIcons.mail,
        hint: 'Optional',
        keyboardType: TextInputType.emailAddress,
        error: _errors['email'],
        onChanged: (_) => _edited('email'),
      ),
      DateField(
        label: 'Date of birth',
        value: _dob,
        last: DateTime.now().subtract(const Duration(days: 16 * 366)),
        first: DateTime(1940, 1, 2),
        helper: 'The candidate must be at least 16',
        error: _errors['dateOfBirth'],
        onChanged: (d) {
          setState(() => _dob = d);
          _edited('dateOfBirth');
        },
      ),
    ]),
  ];

  List<Widget> _professional(Lookups l) => [
    _section('Professional details', [
      SelectField(
        label: 'Profession',
        required: true,
        icon: AppIcons.briefcase,
        items: [...l.professions, const LookupItem(_otherProfession, 'Other (type it)')],
        value: _profession,
        error: _errors['professionId'],
        onChanged: (v) {
          setState(() => _profession = v);
          _edited('professionId');
        },
      ),
      if (_profession == _otherProfession)
        AppTextField(
          label: 'Profession title',
          required: true,
          controller: _profTitle,
          icon: AppIcons.edit,
          hint: 'e.g. Pastry Chef',
          error: _errors['professionTitle'],
          onChanged: (_) => _edited('professionTitle'),
          maxLength: 190,
        ),
      AppTextField(
        label: 'Years of experience',
        controller: _years,
        icon: AppIcons.chart,
        hint: '0',
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
        error: _errors['yearsOfExperience'],
        onChanged: (_) => _edited('yearsOfExperience'),
      ),
      FieldShell(
        label: 'Skills',
        helper: 'Up to 30. Press add after each skill.',
        error: _errors['skills'],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    label: '',
                    controller: _skill,
                    onChanged: (_) => _edited('skills'),
                    hint: 'e.g. Wiring',
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addSkill(),
                    maxLength: 60,
                  ),
                ),
                const SizedBox(width: 8),
                AppButton(label: 'Add', small: true, expand: false, kind: ButtonKind.secondary, onPressed: _addSkill),
              ],
            ),
            if (_skills.isNotEmpty) ...[
              const SizedBox(height: 12),
              TagWrap(
                _skills,
                onRemove: (s) {
                  setState(() => _skills.remove(s));
                  _touch();
                },
              ),
            ],
          ],
        ),
      ),
      AppTextField(
        label: 'Qualifications',
        controller: _qual,
        hint: 'Education, certificates, languages…',
        maxLines: 5,
        maxLength: 5000,
        error: _errors['qualifications'],
        onChanged: (_) => _edited('qualifications'),
      ),
    ]),
  ];

  void _addSkill() {
    final s = _skill.text.trim();
    if (s.isEmpty) return;
    if (_skills.length >= 30) {
      setState(() => _errors['skills'] = 'You can add up to 30 skills');
      return;
    }
    if (!_skills.any((x) => x.toLowerCase() == s.toLowerCase())) setState(() => _skills.add(s));
    _skill.clear();
    _touch();
  }

  List<Widget> _documents() => [
    Text('Passport', style: AppText.h4.copyWith(fontSize: 17)),
    const SizedBox(height: 12),
    _UploadSlot(
      title: 'Passport data page',
      required: true,
      hint: 'The page with the photo and details. Private to your agency.',
      file: _passport,
      error: _errors['passportFileId'],
      onPick: () async {
        final f = await pickAndUpload(context, ref.read(apiProvider), title: 'Passport data page');
        if (f != null) {
          setState(() {
            _passport = f;
            _errors.remove('passportFileId');
          });
          _touch();
        }
      },
    ),
    const SizedBox(height: 24),
    Row(
      children: [
        Expanded(child: Text('Supporting documents', style: AppText.h4.copyWith(fontSize: 17))),
        Text('${_docs.length} of 10', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
      ],
    ),
    const SizedBox(height: 4),
    Text('Optional: certificates, references, other passport pages.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
    const SizedBox(height: 12),
    for (final d in _docs) ...[
      AppCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(
          children: [
            IconBadge(d.file.isPdf ? AppIcons.document : AppIcons.gallery, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.label.isNotEmpty ? d.label : (d.type == 'PASSPORT_COPY' ? 'Passport copy' : 'Supporting document'), style: AppText.label),
                  Text(
                    '${d.file.name} · ${fileSizeLabel(d.file.size)}',
                    style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              icon: const Icon(AppIcons.trash, size: 20, color: AppColors.error),
              onPressed: () => setState(() => _docs.remove(d)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
    ],
    if (_errors['supportingDocuments'] != null) ...[NoteBox(tone: Tone.error, text: _errors['supportingDocuments']!), const SizedBox(height: 10)],
    if (_docs.length < 10) AppButton(label: 'Add document', icon: AppIcons.add, kind: ButtonKind.secondary, onPressed: _addDoc),
  ];

  Future<void> _addDoc() async {
    final kind = await showModalBottomSheet<String>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (s) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const IconBadge(AppIcons.document, size: 40),
              title: Text('Supporting document', style: AppText.labelLarge),
              onTap: () => Navigator.pop(s, 'SUPPORTING'),
            ),
            ListTile(
              leading: const IconBadge(AppIcons.personalCard, size: 40),
              title: Text('Passport copy', style: AppText.labelLarge),
              onTap: () => Navigator.pop(s, 'PASSPORT_COPY'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    var label = '';
    if (kind == 'SUPPORTING') {
      final ctrl = TextEditingController();
      final v = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('What is this document?', style: AppText.h3),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            maxLength: 190,
            decoration: const InputDecoration(hintText: 'e.g. Trade certificate'),
            onSubmitted: (v) => Navigator.pop(c, v),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Continue')),
          ],
        ),
      );
      ctrl.dispose();
      if (v == null || !mounted) return;
      label = v.trim();
    }
    if (!mounted) return;
    final f = await pickAndUpload(context, ref.read(apiProvider));
    if (f != null) {
      setState(() => _docs.add(_Doc(f, kind, label)));
      _touch();
    }
  }

  List<Widget> _review(Lookups l) {
    String? name(List<LookupItem> items, int? id) => items.where((i) => i.id == id).firstOrNull?.label;
    Widget block(String title, int step, List<(String, String?)> rows) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: AppText.h4.copyWith(fontSize: 17))),
              TextLink('Edit', icon: AppIcons.edit, onTap: () => setState(() => _step = step)),
            ],
          ),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 120,
                          child: Text(rows[i].$1, style: AppText.body.copyWith(color: AppColors.textSecondary)),
                        ),
                        Expanded(
                          child: Text((rows[i].$2 ?? '').isEmpty ? '—' : rows[i].$2!, style: AppText.label, textAlign: TextAlign.end),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return [
      Row(
        children: [
          if (_photo?.bytes != null) ClipOval(child: Image.memory(_photo!.bytes!, width: 64, height: 64, fit: BoxFit.cover)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_name.text.trim(), style: AppText.h2),
                Text(_profession == _otherProfession ? _profTitle.text.trim() : (name(l.professions, _profession) ?? ''), style: AppText.body.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      block('Personal information', 0, [
        ('Nationality', name(l.countries, _nationality)),
        ('Residence', name(l.countries, _residence)),
        ('Phone', _phone.text.trim()),
        ('Email', _email.text.trim()),
        ('Date of birth', _dob == null ? null : '${fmtDate(_dob!.toIso8601String())} · ${ageFrom(_dob!.toIso8601String())} yrs'),
      ]),
      block('Professional details', 1, [('Experience', _years.text.trim().isEmpty ? null : '${_years.text.trim()} years'), ('Skills', _skills.join(', ')), ('Qualifications', _qual.text.trim())]),
      block('Documents', 2, [('Photo', _photo?.name), ('Passport page', _passport?.name), ('Other documents', _docs.isEmpty ? 'None' : '${_docs.length}')]),
      const NoteBox(icon: AppIcons.document, text: 'MyCV builds the CV from these details as soon as you add the candidate. You can then submit it to a receiving agency.'),
    ];
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.photo, required this.onPick, this.error});
  final UploadedFile? photo;
  final VoidCallback onPick;
  final String? error;
  @override
  Widget build(BuildContext context) => AppCard(
    borderColor: error != null ? AppColors.error : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 76,
              height: 76,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(color: AppColors.brandSoft, shape: BoxShape.circle),
              child: photo?.bytes != null ? Image.memory(photo!.bytes!, fit: BoxFit.cover) : const Icon(AppIcons.profile, size: 32, color: AppColors.primary),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const RequiredLabel('Candidate photo', required: true),
                  const SizedBox(height: 2),
                  Text(
                    photo == null ? 'A clear face photo. JPG or PNG.' : '${photo!.name} · ${fileSizeLabel(photo!.size)}',
                    style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: photo == null ? 'Add photo' : 'Replace photo',
                    icon: photo == null ? AppIcons.galleryAdd : null,
                    small: true,
                    expand: false,
                    kind: ButtonKind.secondary,
                    onPressed: onPick,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (error != null) ...[const SizedBox(height: 10), Text(error!, style: AppText.bodySmall.copyWith(color: AppColors.errorFg))],
      ],
    ),
  );
}

class _UploadSlot extends StatelessWidget {
  const _UploadSlot({required this.title, required this.hint, required this.file, required this.onPick, this.required = false, this.error});
  final String title;
  final String hint;
  final UploadedFile? file;
  final VoidCallback onPick;
  final bool required;
  final String? error;
  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onPick,
    borderColor: error != null ? AppColors.error : (file != null ? AppColors.success : null),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconBadge(file == null ? AppIcons.documentUpload : AppIcons.tickCircle, tone: file == null ? Tone.brand : Tone.success, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RequiredLabel(title, required: required),
                  Text(file == null ? hint : '${file!.name} · ${fileSizeLabel(file!.size)}', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                ],
              ),
            ),
            Text(file == null ? 'Upload' : 'Replace', style: AppText.label.copyWith(color: AppColors.primaryDark)),
          ],
        ),
        if (error != null) ...[const SizedBox(height: 10), Text(error!, style: AppText.bodySmall.copyWith(color: AppColors.errorFg))],
      ],
    ),
  );
}
