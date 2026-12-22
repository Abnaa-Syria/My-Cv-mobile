import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import '../core/api.dart';
import '../core/files.dart';
import '../core/revision.dart';
import '../core/session.dart';
import '../features/home/home_screens.dart';
import 'icons.dart';
import 'kit.dart';
import 'widgets.dart';

/// Runs a change against the API, then refreshes every list and the home screen.
/// Returns the result, or null after showing the error.
Future<T?> runAction<T>(BuildContext context, WidgetRef ref, Future<T> Function(Api api) call, {String? done}) async {
  try {
    final result = await call(ref.read(apiProvider));
    ref.read(dataRevisionProvider.notifier).bump();
    ref.invalidate(homeProvider);
    if (done != null && context.mounted) showToast(context, done);
    return result;
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
    return null;
  }
}

/// A full-screen form: top bar, scrolling fields, a pinned submit button,
/// and a "discard changes?" check when leaving with unsaved edits.
class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    required this.submitLabel,
    required this.onSubmit,
    this.saving = false,
    this.dirty = false,
    this.danger = false,
    this.submitIcon,
    this.note,
    this.noteIcon,
  });
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final String submitLabel;
  final VoidCallback? onSubmit;
  final bool saving;
  final bool dirty;
  final bool danger;
  final IconData? submitIcon;
  final String? note;
  final IconData? noteIcon;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !dirty || saving,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final leave = await confirmDialog(context, title: 'Discard changes?', message: 'What you entered on this screen will be lost.', confirmLabel: 'Discard', danger: true);
      if (leave && context.mounted) Navigator.of(context).pop();
    },
    child: Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(title: title, subtitle: subtitle),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: children),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        note: note,
        noteIcon: noteIcon,
        child: AppButton(label: submitLabel, icon: submitIcon, loading: saving, kind: danger ? ButtonKind.danger : ButtonKind.primary, onPressed: saving ? null : onSubmit),
      ),
    ),
  );
}

/// One stored file: icon, title, name and size. Tapping opens it.
class FileRow extends StatelessWidget {
  const FileRow({super.key, required this.title, this.file, this.onOpen, this.trailing, this.locked = false, this.subtitle});
  final String title;
  final Map? file;
  final VoidCallback? onOpen;
  final Widget? trailing;
  final bool locked;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final f = file ?? const {};
    final pdf = f['mimeType'] == 'application/pdf';
    final meta = subtitle ?? [if (f['originalName'] != null) '${f['originalName']}', if (f['sizeBytes'] != null) fileSizeLabel((f['sizeBytes'] as num).toInt())].join(' · ');
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            IconBadge(locked ? AppIcons.lock : (pdf ? AppIcons.document : AppIcons.gallery), tone: locked ? Tone.warning : Tone.brand, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (meta.isNotEmpty)
                    Text(
                      meta,
                      style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            trailing ?? (onOpen != null ? const Icon(AppIcons.eye, size: 20, color: AppColors.primaryDark) : const SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}

/// Picks a file and uploads it; shows a card with the result and a replace action.
class UploadField extends ConsumerWidget {
  const UploadField({super.key, required this.label, required this.value, required this.onChanged, this.existingName, this.onOpenExisting, this.error, this.helper});
  final String label;
  final UploadedFile? value;
  final ValueChanged<UploadedFile?> onChanged;
  final String? existingName;
  final VoidCallback? onOpenExisting;
  final String? error;
  final String? helper;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final has = value != null || existingName != null;
    Future<void> pick() async {
      final f = await pickAndUpload(context, ref.read(apiProvider), title: label);
      if (f != null) onChanged(f);
    }

    return FieldShell(
      label: label,
      error: error,
      helper: helper,
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        borderColor: error != null ? AppColors.error : null,
        child: has
            ? FileRow(
                title: value?.name ?? existingName!,
                subtitle: value != null ? '${fileSizeLabel(value!.size)} · new' : 'Current file',
                file: {'mimeType': value?.mimeType},
                onOpen: value == null ? onOpenExisting : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Replace',
                      onPressed: pick,
                      icon: const Icon(AppIcons.refresh, size: 20, color: AppColors.textSecondary),
                    ),
                    if (value != null)
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => onChanged(null),
                        icon: const Icon(AppIcons.trash, size: 20, color: AppColors.error),
                      ),
                  ],
                ),
              )
            : Semantics(
                container: true,
                button: true,
                label: 'Upload $label',
                excludeSemantics: true,
                onTap: pick,
                child: InkWell(
                  onTap: pick,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        const IconBadge(AppIcons.documentUpload, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Upload a file', style: AppText.label.copyWith(color: AppColors.primaryDark)),
                              Text('PDF, JPG or PNG · up to 10 MB', style: AppText.bodySmall.copyWith(color: AppColors.textSecondary)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Radio-style list of choices shown as cards.
class ChoiceList extends StatelessWidget {
  const ChoiceList({super.key, required this.items, required this.value, required this.onChanged});
  final List<(int, String)> items;
  final int? value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    child: Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          Semantics(
            container: true,
            button: true,
            selected: items[i].$1 == value,
            label: items[i].$2,
            excludeSemantics: true,
            onTap: () => onChanged(items[i].$1),
            child: InkWell(
              onTap: () => onChanged(items[i].$1),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                child: Row(
                  children: [
                    Icon(items[i].$1 == value ? AppIconsBold.tickCircle : AppIcons.emptyCircle, size: 22, color: items[i].$1 == value ? AppColors.primary : AppColors.textTertiary),
                    const SizedBox(width: 12),
                    Expanded(child: Text(items[i].$2, style: AppText.body)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
