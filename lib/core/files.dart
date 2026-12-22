import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app/theme.dart';
import '../ui/icons.dart';
import '../ui/widgets.dart';
import 'api.dart';

/// A file that was picked on the device and uploaded (POST /uploads). Its [id] goes into the next request.
class UploadedFile {
  const UploadedFile({required this.id, required this.name, required this.mimeType, required this.size, this.bytes});
  final int id;
  final String name;
  final String mimeType;
  final int size;

  /// Kept for images so the form can show a preview without downloading again.
  final Uint8List? bytes;

  bool get isImage => mimeType.startsWith('image/');
  bool get isPdf => mimeType == 'application/pdf';

  factory UploadedFile.fromJson(Map<String, dynamic> j, {Uint8List? bytes}) =>
      UploadedFile(id: (j['id'] as num).toInt(), name: '${j['originalName']}', mimeType: '${j['mimeType']}', size: (j['sizeBytes'] as num?)?.toInt() ?? 0, bytes: bytes);
}

/// Same limit and types as the backend settings (upload.maxMb = 10; JPG, PNG, PDF).
const maxUploadBytes = 10 * 1024 * 1024;

String fileSizeLabel(int bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

enum _Source { camera, gallery, file }

/// Asks where the file comes from (camera, photos, or files), checks type and size, then uploads it.
/// Returns null when the user cancels. Errors are shown as a toast.
Future<UploadedFile?> pickAndUpload(BuildContext context, Api api, {bool imagesOnly = false, String title = 'Add a file'}) async {
  final source = await showModalBottomSheet<_Source>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.h3),
            const SizedBox(height: 4),
            Text(imagesOnly ? 'JPG or PNG, up to 10 MB.' : 'JPG, PNG or PDF, up to 10 MB.', style: AppText.body.copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            if (!kIsWeb) _SourceRow(icon: AppIcons.camera, label: 'Take a photo', onTap: () => Navigator.pop(c, _Source.camera)),
            _SourceRow(icon: AppIcons.gallery, label: kIsWeb ? 'Choose an image' : 'Choose from photos', onTap: () => Navigator.pop(c, _Source.gallery)),
            if (!imagesOnly) _SourceRow(icon: AppIcons.folder, label: 'Choose a PDF or file', onTap: () => Navigator.pop(c, _Source.file)),
          ],
        ),
      ),
    ),
  );
  if (source == null) return null;

  Uint8List? bytes;
  String? name;
  try {
    if (source == _Source.file) {
      final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png']);
      if (f == null) return null;
      bytes = await f.readAsBytes();
      name = f.name;
    } else {
      final x = await ImagePicker().pickImage(source: source == _Source.camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 2000, imageQuality: 88);
      if (x == null) return null;
      bytes = await x.readAsBytes();
      name = x.name;
    }
  } catch (_) {
    if (context.mounted) showToast(context, 'Couldn’t open that file. Try another one.', error: true);
    return null;
  }

  final ext = name.split('.').last.toLowerCase();
  final allowed = imagesOnly ? const ['jpg', 'jpeg', 'png'] : const ['jpg', 'jpeg', 'png', 'pdf'];
  if (!allowed.contains(ext)) {
    if (context.mounted) showToast(context, imagesOnly ? 'Use a JPG or PNG image' : 'Use a JPG, PNG or PDF file', error: true);
    return null;
  }
  if (bytes.length > maxUploadBytes) {
    if (context.mounted) showToast(context, 'The file is larger than 10 MB', error: true);
    return null;
  }
  if (!context.mounted) return null;

  // Upload with a small blocking progress dialog so the form can't be sent half-way.
  final progress = ValueNotifier<double>(0);
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Uploading…', style: AppText.h4),
              const SizedBox(height: 4),
              Text(
                name!,
                style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: v == 0 ? null : v, minHeight: 6),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  try {
    final r = await api.upload(bytes, name, onProgress: (v) => progress.value = v);
    return UploadedFile.fromJson(r, bytes: ext == 'pdf' ? null : bytes);
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.fieldErrors['file'] ?? e.message, error: true);
    return null;
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    await dialog;
    progress.dispose();
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(AppRadius.md),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          IconBadge(icon, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: AppText.labelLarge)),
          const Icon(AppIcons.chevronRight, size: 18, color: AppColors.textTertiary),
        ],
      ),
    ),
  );
}
