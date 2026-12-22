import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/theme.dart';
import '../../core/session.dart';
import '../../ui/icons.dart';
import '../../ui/widgets.dart';

/// What to open: an API path that returns the file, its name, and its type.
class FileRef {
  const FileRef({required this.path, required this.name, required this.mimeType, this.note});
  final String path;
  final String name;
  final String mimeType;

  /// Shown under the title, e.g. "Private · visible to your agency only".
  final String? note;

  bool get isPdf => mimeType == 'application/pdf';
}

/// Protected files need the auth header, so they are downloaded here and shown in the app
/// (images with zoom, PDFs page by page) instead of being handed to the browser.
class FileViewerScreen extends ConsumerStatefulWidget {
  const FileViewerScreen({super.key, required this.file});
  final FileRef file;
  @override
  ConsumerState<FileViewerScreen> createState() => _FileViewerScreenState();
}

class _FileViewerScreenState extends ConsumerState<FileViewerScreen> {
  late Future<Uint8List> _bytes = _load();

  Future<Uint8List> _load() => ref.read(apiProvider).bytes('${widget.file.path}${widget.file.path.contains('?') ? '&' : '?'}inline=true');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            PageTopBar(title: widget.file.name, subtitle: widget.file.note),
            Expanded(
              child: FutureBuilder<Uint8List>(
                future: _bytes,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                      child: ErrorState(error: snap.error!, onRetry: () => setState(() => _bytes = _load())),
                    );
                  }
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final data = snap.data!;
                  return Container(
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: widget.file.isPdf
                        ? PdfViewer.data(
                            data,
                            sourceName: widget.file.path,
                            params: PdfViewerParams(
                              backgroundColor: AppColors.canvas,
                              loadingBannerBuilder: (_, _, _) => const Center(child: CircularProgressIndicator()),
                              errorBannerBuilder: (_, _, _, _) => const Center(
                                child: EmptyState(icon: AppIcons.danger, title: 'Couldn’t open this PDF', message: 'The file may be damaged. Ask for a new copy.'),
                              ),
                            ),
                          )
                        : InteractiveViewer(
                            maxScale: 5,
                            child: Center(
                              child: Image.memory(
                                data,
                                fit: BoxFit.contain,
                                semanticLabel: widget.file.name,
                                errorBuilder: (_, _, _) => const EmptyState(icon: AppIcons.danger, title: 'Couldn’t show this image'),
                              ),
                            ),
                          ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
