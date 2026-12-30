import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/storage_models.dart';
import '../domain/preview_classifier.dart';
import 'audio_preview_page.dart';
import 'image_gallery_page.dart';
import 'pdf_preview_page.dart';
import 'text_preview_editor_page.dart';
import 'video_preview_page.dart';

/// Dispatches file preview requests to the appropriate 100% native viewer or
/// streams unsupported files to temp cache for system Open-With / Share.
abstract final class PreviewLauncher {
  /// Opens the native preview screen for [entry].
  ///
  /// Returns `true` if the user saved edits to a text file so callers can
  /// refresh directory metadata.
  static Future<bool> openPreview({
    required BuildContext context,
    required Server server,
    required int storageId,
    required FileEntry entry,
    required StorageCapabilities capabilities,
    List<FileEntry> siblingEntries = const [],
  }) async {
    final kind = PreviewClassifier.classify(entry);
    switch (kind) {
      case PreviewKind.image:
        final images = siblingEntries
            .where((e) => PreviewClassifier.classify(e) == PreviewKind.image)
            .toList(growable: false);
        final list = images.isEmpty ? [entry] : images;
        final idx = list.indexWhere((e) => e.path == entry.path);
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => ImageGalleryPage(
              server: server,
              storageId: storageId,
              images: list,
              initialIndex: idx < 0 ? 0 : idx,
            ),
          ),
        );
        return false;

      case PreviewKind.video:
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => VideoPreviewPage(
              server: server,
              storageId: storageId,
              entry: entry,
            ),
          ),
        );
        return false;

      case PreviewKind.audio:
        final tracks = siblingEntries
            .where((e) => PreviewClassifier.classify(e) == PreviewKind.audio)
            .toList(growable: false);
        final list = tracks.isEmpty ? [entry] : tracks;
        final idx = list.indexWhere((e) => e.path == entry.path);
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => AudioPreviewPage(
              server: server,
              storageId: storageId,
              tracks: list,
              initialIndex: idx < 0 ? 0 : idx,
            ),
          ),
        );
        return false;

      case PreviewKind.pdf:
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => PdfPreviewPage(
              server: server,
              storageId: storageId,
              entry: entry,
            ),
          ),
        );
        return false;

      case PreviewKind.markdown:
      case PreviewKind.code:
        final modified =
            await Navigator.of(context, rootNavigator: true).push<bool>(
          MaterialPageRoute(
            builder: (_) => TextPreviewEditorPage(
              server: server,
              storageId: storageId,
              entry: entry,
              capabilities: capabilities,
            ),
          ),
        );
        return modified == true;

      case PreviewKind.unsupported:
        return false;
    }
  }

  /// Streams [entry] to local temporary storage with a cancellable progress
  /// dialog, then opens it with a system app ([share] = `false`) or triggers
  /// the OS share sheet ([share] = `true`).
  static Future<void> downloadAndDispatch({
    required BuildContext context,
    required WidgetRef ref,
    required Server server,
    required int storageId,
    required FileEntry entry,
    required bool share,
  }) async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final cancelToken = CancelToken();
    final progressNotifier = ValueNotifier<double?>(null);
    var dialogOpen = true;
    var dismissedBeforeMount = false;
    BuildContext? dialogContext;

    void closeDialog() {
      if (!dialogOpen) return;
      dialogOpen = false;
      final ctx = dialogContext;
      if (ctx != null && ctx.mounted) {
        Navigator.of(ctx).pop();
      } else {
        dismissedBeforeMount = true;
      }
    }

    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        if (dismissedBeforeMount) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (ctx.mounted) {
              Navigator.of(ctx).pop();
            }
          });
        }
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (!cancelToken.isCancelled) cancelToken.cancel();
            closeDialog();
          },
          child: AlertDialog(
            title: Text(
              share ? l10n.previewPreparingShare : l10n.previewPreparingOpen,
            ),
            content: ValueListenableBuilder<double?>(
              valueListenable: progressNotifier,
              builder: (_, progress, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: ctx.cloudAir.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: progress,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  if (!cancelToken.isCancelled) cancelToken.cancel();
                  closeDialog();
                },
                child: Text(l10n.cancelAction),
              ),
            ],
          ),
        );
      },
    );
    dialogFuture.whenComplete(() {
      dialogOpen = false;
    });

    try {
      final file = await ref.read(previewRepositoryProvider).downloadToTempFile(
            server: server,
            storageId: storageId,
            entry: entry,
            cancelToken: cancelToken,
            onProgress: (received, total) {
              if (total > 0) {
                progressNotifier.value = (received / total).clamp(0.0, 1.0);
              }
            },
          );
      closeDialog();
      if (!context.mounted || cancelToken.isCancelled) return;

      if (share) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path)]),
        );
      } else {
        await OpenFilex.open(file.path);
      }
    } on ApiException catch (err) {
      closeDialog();
      if (!context.mounted || cancelToken.isCancelled) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(BackendErrorMapper.translate(err.errorKey, locale)),
          backgroundColor: context.cloudAir.danger,
        ),
      );
    } catch (_) {
      closeDialog();
      if (!context.mounted || cancelToken.isCancelled) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.previewLoadFailed),
          backgroundColor: context.cloudAir.danger,
        ),
      );
    } finally {
      progressNotifier.dispose();
    }
  }
}
