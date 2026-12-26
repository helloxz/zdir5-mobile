import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';

/// Native PDF viewer backed by `pdfrx` (zero WebView).
///
/// Streams the remote PDF onto local disk cache before handing the file path
/// to PDFium so large documents never load fully into Dart heap memory.
class PdfPreviewPage extends ConsumerStatefulWidget {
  const PdfPreviewPage({
    super.key,
    required this.server,
    required this.storageId,
    required this.entry,
  });

  final Server server;
  final int storageId;
  final FileEntry entry;

  @override
  ConsumerState<PdfPreviewPage> createState() => _PdfPreviewPageState();
}

class _PdfPreviewPageState extends ConsumerState<PdfPreviewPage> {
  final _pdfController = PdfViewerController();
  final _cancelToken = CancelToken();

  File? _localFile;
  bool _loading = true;
  double? _progress;
  int _lastProgressPct = -1;
  String? _errorKey;
  int _currentPage = 1;
  int _pageCount = 0;

  @override
  void initState() {
    super.initState();
    _downloadAndOpen();
  }

  @override
  void dispose() {
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    super.dispose();
  }

  Future<void> _downloadAndOpen() async {
    setState(() {
      _loading = true;
      _errorKey = null;
      _progress = null;
      _lastProgressPct = -1;
    });

    try {
      final file = await ref.read(previewRepositoryProvider).downloadToTempFile(
            server: widget.server,
            storageId: widget.storageId,
            entry: widget.entry,
            cancelToken: _cancelToken,
            onProgress: (received, total) {
              if (!mounted || total <= 0) return;
              final ratio = (received / total).clamp(0.0, 1.0);
              final pct = (ratio * 100).round();
              if (pct == _lastProgressPct) return;
              _lastProgressPct = pct;
              setState(() => _progress = ratio);
            },
          );
      if (!mounted) return;
      setState(() {
        _localFile = file;
        _loading = false;
      });
    } on ApiException catch (err) {
      if (!mounted || _cancelToken.isCancelled) return;
      setState(() {
        _errorKey = err.errorKey;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || _cancelToken.isCancelled) return;
      setState(() {
        _errorKey = 'ui.errors.network';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              Formatters.fileSize(widget.entry.size),
              style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
            ),
          ],
        ),
        actions: [
          if (_localFile != null) ...[
            IconButton(
              tooltip: l10n.previewOpenExternal,
              onPressed: () => OpenFilex.open(_localFile!.path),
              icon: const Icon(LucideIcons.externalLink, size: 19),
            ),
            IconButton(
              tooltip: l10n.previewShareFile,
              onPressed: () => SharePlus.instance.share(
                ShareParams(files: [XFile(_localFile!.path)]),
              ),
              icon: const Icon(LucideIcons.share2, size: 19),
            ),
          ],
        ],
      ),
      body: _loading
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: CloudAirCard(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          value: _progress,
                          color: tokens.brand,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _progress != null
                              ? '${l10n.previewDownloading} ${(_progress! * 100).round()}%'
                              : l10n.previewDownloading,
                          style: TextStyle(
                            fontSize: 13,
                            color: tokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : _errorKey != null || _localFile == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: CloudAirCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.circleAlert,
                            size: 34,
                            color: tokens.danger,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _errorKey != null
                                ? BackendErrorMapper.translate(
                                    _errorKey!,
                                    locale,
                                  )
                                : l10n.previewLoadFailed,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: tokens.ink),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: _downloadAndOpen,
                            child: Text(l10n.retryAction),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Stack(
                  children: [
                    PdfViewer.file(
                      _localFile!.path,
                      controller: _pdfController,
                      params: PdfViewerParams(
                        backgroundColor: tokens.canvas,
                        onViewerReady: (document, controller) {
                          if (!mounted) return;
                          setState(() {
                            _pageCount = document.pages.length;
                            _currentPage = controller.pageNumber ?? 1;
                          });
                        },
                        onPageChanged: (pageNumber) {
                          if (!mounted || pageNumber == null) return;
                          setState(() => _currentPage = pageNumber);
                        },
                      ),
                    ),
                    if (_pageCount > 0)
                      Positioned(
                        bottom: 20,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.navGlass,
                              borderRadius: BorderRadius.circular(
                                  CloudAirTokens.radiusPill),
                              border: Border.all(color: tokens.hairline),
                              boxShadow: tokens.navShadow,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  onTap: _currentPage > 1
                                      ? () => _pdfController.goToPage(
                                            pageNumber: _currentPage - 1,
                                          )
                                      : null,
                                  child: Icon(
                                    LucideIcons.chevronLeft,
                                    size: 18,
                                    color: _currentPage > 1
                                        ? tokens.ink
                                        : tokens.inkTertiary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '$_currentPage / $_pageCount',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.ink,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                InkWell(
                                  onTap: _currentPage < _pageCount
                                      ? () => _pdfController.goToPage(
                                            pageNumber: _currentPage + 1,
                                          )
                                      : null,
                                  child: Icon(
                                    LucideIcons.chevronRight,
                                    size: 18,
                                    color: _currentPage < _pageCount
                                        ? tokens.ink
                                        : tokens.inkTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
