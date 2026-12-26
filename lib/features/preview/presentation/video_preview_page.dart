import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/utils/formatters.dart';

/// Native streaming video player powered by `media_kit` (libmpv).
///
/// Obtains a 24-hour cookie-free temporary link via `/file-links` first to avoid
/// cookie compatibility pitfalls across iOS/Android hardware decoders.
class VideoPreviewPage extends ConsumerStatefulWidget {
  const VideoPreviewPage({
    super.key,
    required this.server,
    required this.storageId,
    required this.entry,
  });

  final Server server;
  final int storageId;
  final FileEntry entry;

  @override
  ConsumerState<VideoPreviewPage> createState() => _VideoPreviewPageState();
}

class _VideoPreviewPageState extends ConsumerState<VideoPreviewPage> {
  static const List<double> _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  late final Player _player;
  late final VideoController _videoController;
  StreamSubscription<String>? _errorSub;

  bool _resolving = true;
  double _speed = 1.0;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _videoController = VideoController(_player);
    _errorSub = _player.stream.error.listen((msg) {
      if (!mounted || msg.isEmpty) return;
      setState(() => _errorMessage = msg);
    });
    _openStream();
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _openStream() async {
    setState(() {
      _resolving = true;
      _errorMessage = null;
    });

    try {
      final source = await ref.read(previewRepositoryProvider).resolveMediaSource(
            server: widget.server,
            storageId: widget.storageId,
            entry: widget.entry,
          );
      if (!mounted) return;
      await _player.open(
        Media(source.url, httpHeaders: source.headers),
      );
      if (!mounted) return;
      setState(() => _resolving = false);
    } on ApiException catch (err) {
      if (!mounted) return;
      final locale = Localizations.localeOf(context);
      setState(() {
        _resolving = false;
        _errorMessage = BackendErrorMapper.translate(err.errorKey, locale);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _errorMessage = AppLocalizations.of(context).previewLoadFailed;
      });
    }
  }

  Future<void> _cycleSpeed() async {
    final idx = _speeds.indexOf(_speed);
    final next = _speeds[(idx + 1) % _speeds.length];
    setState(() => _speed = next);
    await _player.setRate(next);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              Formatters.fileSize(widget.entry.size),
              style: const TextStyle(color: Color(0xB8FFFFFF), fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _cycleSpeed,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(CloudAirTokens.radiusPill),
              ),
              child: Text(
                '${_speed}x',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _resolving
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.circleAlert,
                            size: 38,
                            color: tokens.danger,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: _openStream,
                            child: Text(l10n.retryAction),
                          ),
                        ],
                      ),
                    ),
                  )
                : Center(
                    child: Video(
                      controller: _videoController,
                    ),
                  ),
      ),
    );
  }
}
