import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:open_filex/open_filex.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/vault_models.dart';
import '../../preview/domain/preview_classifier.dart';
import 'vault_controller.dart';

/// Dispatches 100% native Vault previews and system Open-With / Share actions
/// using isolated [VaultCacheService] temp storage (or memory-only text fetch).
abstract final class VaultPreviewLauncher {
  /// Opens a native viewer for [entry] when supported, or falls back to
  /// streaming to isolated temp cache for system Open-With.
  static Future<void> openPreview({
    required BuildContext context,
    required WidgetRef ref,
    required Server server,
    required VaultEntry entry,
  }) async {
    final kind = PreviewClassifier.classify(entry.toFileEntry());
    switch (kind) {
      case PreviewKind.markdown:
      case PreviewKind.code:
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultTextPreviewPage(
              server: server,
              entry: entry,
              isMarkdown: kind == PreviewKind.markdown,
            ),
          ),
        );
      case PreviewKind.image:
        final file = await _downloadWithProgress(
          context: context,
          ref: ref,
          server: server,
          entry: entry,
          title: AppLocalizations.of(context).vaultPreparingPreview,
        );
        if (file == null || !context.mounted) return;
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultImagePreviewPage(
              title: entry.name,
              file: file,
            ),
          ),
        );
      case PreviewKind.pdf:
        final file = await _downloadWithProgress(
          context: context,
          ref: ref,
          server: server,
          entry: entry,
          title: AppLocalizations.of(context).vaultPreparingPreview,
        );
        if (file == null || !context.mounted) return;
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultPdfPreviewPage(
              title: entry.name,
              file: file,
            ),
          ),
        );
      case PreviewKind.video:
        final file = await _downloadWithProgress(
          context: context,
          ref: ref,
          server: server,
          entry: entry,
          title: AppLocalizations.of(context).vaultPreparingPreview,
        );
        if (file == null || !context.mounted) return;
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultVideoPreviewPage(
              title: entry.name,
              file: file,
            ),
          ),
        );
      case PreviewKind.audio:
        final file = await _downloadWithProgress(
          context: context,
          ref: ref,
          server: server,
          entry: entry,
          title: AppLocalizations.of(context).vaultPreparingPreview,
        );
        if (file == null || !context.mounted) return;
        await Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute(
            builder: (_) => _VaultAudioPreviewPage(
              title: entry.name,
              file: file,
            ),
          ),
        );
      case PreviewKind.unsupported:
        await downloadAndDispatch(
          context: context,
          ref: ref,
          server: server,
          entry: entry,
          share: false,
        );
    }
  }

  /// Streams [entry] into the isolated Vault cache and dispatches to OS Open-With
  /// or OS Share sheet.
  static Future<void> downloadAndDispatch({
    required BuildContext context,
    required WidgetRef ref,
    required Server server,
    required VaultEntry entry,
    required bool share,
  }) async {
    final l10n = AppLocalizations.of(context);
    final file = await _downloadWithProgress(
      context: context,
      ref: ref,
      server: server,
      entry: entry,
      title: share ? l10n.previewPreparingShare : l10n.previewPreparingOpen,
    );
    if (file == null || !context.mounted) return;
    if (share) {
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } else {
      await OpenFilex.open(file.path);
    }
  }

  static Future<File?> _downloadWithProgress({
    required BuildContext context,
    required WidgetRef ref,
    required Server server,
    required VaultEntry entry,
    required String title,
  }) async {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final cancelToken = CancelToken();
    final progress = ValueNotifier<double?>(null);
    var dialogOpen = true;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (_, value, _) => Column(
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
                value: value,
                borderRadius: BorderRadius.circular(99),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancelToken.cancel();
              if (dialogOpen) {
                dialogOpen = false;
                Navigator.of(ctx).pop();
              }
            },
            child: Text(l10n.cancelAction),
          ),
        ],
      ),
    );

    try {
      final file = await ref.read(vaultRepositoryProvider).downloadToVaultCache(
            server: server,
            entry: entry,
            cancelToken: cancelToken,
            onProgress: (received, total) {
              if (total > 0) {
                progress.value = (received / total).clamp(0.0, 1.0);
              }
            },
          );
      ref.read(vaultControllerProvider.notifier).touchActivity();
      if (dialogOpen && context.mounted) {
        dialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      return file;
    } on ApiException catch (err) {
      if (dialogOpen && context.mounted) {
        dialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (err.errorKey == 'vault.locked') {
        await ref.read(vaultControllerProvider.notifier).refreshStatus();
      }
      if (!cancelToken.isCancelled && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(BackendErrorMapper.translate(err.errorKey, locale)),
            backgroundColor: context.cloudAir.danger,
          ),
        );
      }
      return null;
    } catch (_) {
      if (dialogOpen && context.mounted) {
        dialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (!cancelToken.isCancelled && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.networkError),
            backgroundColor: context.cloudAir.danger,
          ),
        );
      }
      return null;
    } finally {
      progress.dispose();
    }
  }
}

class _VaultTextPreviewPage extends ConsumerStatefulWidget {
  const _VaultTextPreviewPage({
    required this.server,
    required this.entry,
    required this.isMarkdown,
  });

  final Server server;
  final VaultEntry entry;
  final bool isMarkdown;

  @override
  ConsumerState<_VaultTextPreviewPage> createState() =>
      _VaultTextPreviewPageState();
}

class _VaultTextPreviewPageState extends ConsumerState<_VaultTextPreviewPage> {
  String? _content;
  String? _errorKey;
  bool _loading = true;
  bool _renderMarkdown = true;

  @override
  void initState() {
    super.initState();
    _renderMarkdown = widget.isMarkdown;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _errorKey = null;
    });
    try {
      final text = await ref.read(vaultRepositoryProvider).readTextPreview(
            server: widget.server,
            path: widget.entry.path,
          );
      ref.read(vaultControllerProvider.notifier).touchActivity();
      if (!mounted) return;
      setState(() {
        _content = text;
        _loading = false;
      });
    } on ApiException catch (err) {
      if (err.errorKey == 'vault.locked') {
        await ref.read(vaultControllerProvider.notifier).refreshStatus();
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorKey = err.errorKey;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorKey = 'ui.errors.network';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(
          widget.entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (widget.isMarkdown && _content != null)
            IconButton(
              onPressed: () =>
                  setState(() => _renderMarkdown = !_renderMarkdown),
              icon: Icon(
                _renderMarkdown ? LucideIcons.code : LucideIcons.eye,
                size: 19,
              ),
              tooltip: _renderMarkdown
                  ? l10n.previewMarkdownSource
                  : l10n.previewMarkdownRendered,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.2))
          : _errorKey != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      BackendErrorMapper.translate(
                        _errorKey!,
                        Localizations.localeOf(context),
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: tokens.inkSecondary),
                    ),
                  ),
                )
              : _renderMarkdown
                  ? Markdown(
                      data: _content ?? '',
                      selectable: true,
                      padding: const EdgeInsets.all(16),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: SelectableText(
                        _content ?? '',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          height: 1.5,
                          color: tokens.ink,
                        ),
                      ),
                    ),
    );
  }
}

class _VaultImagePreviewPage extends StatelessWidget {
  const _VaultImagePreviewPage({
    required this.title,
    required this.file,
  });

  final String title;
  final File file;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: Image.file(file, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _VaultPdfPreviewPage extends StatelessWidget {
  const _VaultPdfPreviewPage({
    required this.title,
    required this.file,
  });

  final String title;
  final File file;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: PdfViewer.file(file.path),
    );
  }
}

class _VaultVideoPreviewPage extends StatefulWidget {
  const _VaultVideoPreviewPage({
    required this.title,
    required this.file,
  });

  final String title;
  final File file;

  @override
  State<_VaultVideoPreviewPage> createState() => _VaultVideoPreviewPageState();
}

class _VaultVideoPreviewPageState extends State<_VaultVideoPreviewPage> {
  late final Player _player;
  late final VideoController _controller;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _controller = VideoController(_player);
    _player.open(Media(widget.file.path));
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: Center(
        child: Video(controller: _controller),
      ),
    );
  }
}

class _VaultAudioPreviewPage extends StatefulWidget {
  const _VaultAudioPreviewPage({
    required this.title,
    required this.file,
  });

  final String title;
  final File file;

  @override
  State<_VaultAudioPreviewPage> createState() => _VaultAudioPreviewPageState();
}

class _VaultAudioPreviewPageState extends State<_VaultAudioPreviewPage> {
  final ja.AudioPlayer _player = ja.AudioPlayer();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await _player.setFilePath(widget.file.path);
      if (mounted) {
        setState(() => _ready = true);
        _player.play();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: tokens.brandSoft,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Icon(LucideIcons.music, size: 36, color: tokens.brand),
              ),
              const SizedBox(height: 18),
              Text(
                widget.title,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 22),
              if (!_ready)
                const CircularProgressIndicator(strokeWidth: 2.2)
              else
                StreamBuilder<ja.PlayerState>(
                  stream: _player.playerStateStream,
                  builder: (ctx, snapshot) {
                    final playing = snapshot.data?.playing == true;
                    return FilledButton.icon(
                      onPressed: () =>
                          playing ? _player.pause() : _player.play(),
                      icon: Icon(
                        playing ? LucideIcons.pause : LucideIcons.play,
                        size: 18,
                      ),
                      label: Text(
                        playing
                            ? AppLocalizations.of(context).transfersActionPause
                            : AppLocalizations.of(context).transfersActionResume,
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
