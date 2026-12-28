import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/cloud_air_tokens.dart';
import '../../../../shared/models/file_models.dart';
import '../../../../shared/utils/formatters.dart';

/// Scrollable audio playlist shared by the phone bottom sheet and the tablet
/// side queue.
///
/// Rows use a fixed extent so the initial scroll offset can center the active
/// track deterministically. Whenever the active track changes while the list
/// is visible, the list follows it unless the user is actively dragging.
class AudioPlaylistList extends StatefulWidget {
  const AudioPlaylistList({
    super.key,
    required this.tracks,
    required this.currentIndex,
    required this.onTrackTap,
  });

  final List<FileEntry> tracks;
  final int currentIndex;
  final ValueChanged<int> onTrackTap;

  static const double _baseRowExtent = 64.0;

  /// Resolves the fixed row extent, growing slightly with accessibility text
  /// scaling so two-line rows remain readable without overflowing.
  static double rowExtentOf(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return _baseRowExtent * textScale.clamp(1.0, 1.35);
  }

  @override
  State<AudioPlaylistList> createState() => _AudioPlaylistListState();
}

class _AudioPlaylistListState extends State<AudioPlaylistList> {
  ScrollController? _controller;
  bool _userDragging = false;

  @override
  void didUpdateWidget(covariant AudioPlaylistList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex ||
        widget.tracks.length != oldWidget.tracks.length) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _followCurrentTrack(),
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  double _centeredOffset({
    required int index,
    required double rowExtent,
    required double viewportHeight,
    required double maxScrollExtent,
  }) {
    final target = index * rowExtent + rowExtent / 2 - viewportHeight / 2;
    return target.clamp(0.0, maxScrollExtent).toDouble();
  }

  /// Smoothly scrolls the active track to the viewport center when it is not
  /// fully visible. No-op while the user is dragging or when already visible.
  void _followCurrentTrack() {
    if (!mounted || _userDragging || widget.tracks.isEmpty) return;
    final controller = _controller;
    if (controller == null || !controller.hasClients) return;
    final position = controller.position;
    if (!position.hasViewportDimension || !position.hasContentDimensions) {
      return;
    }

    final index = widget.currentIndex.clamp(0, widget.tracks.length - 1);
    final rowExtent = AudioPlaylistList.rowExtentOf(context);
    final itemTop = index * rowExtent;
    final itemBottom = itemTop + rowExtent;
    final viewTop = position.pixels;
    final viewBottom = viewTop + position.viewportDimension;
    if (itemTop >= viewTop && itemBottom <= viewBottom) return;

    final target = _centeredOffset(
      index: index,
      rowExtent: rowExtent,
      viewportHeight: position.viewportDimension,
      maxScrollExtent: position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < 0.5) return;
    controller.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _userDragging = true;
    } else if (notification is ScrollEndNotification) {
      _userDragging = false;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final rowExtent = AudioPlaylistList.rowExtentOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : 0.0;
        final contentHeight = widget.tracks.length * rowExtent;
        final maxScrollExtent = (contentHeight - viewportHeight).clamp(
          0.0,
          double.infinity,
        );
        final safeIndex = widget.tracks.isEmpty
            ? 0
            : widget.currentIndex.clamp(0, widget.tracks.length - 1);
        _controller ??= ScrollController(
          initialScrollOffset: _centeredOffset(
            index: safeIndex,
            rowExtent: rowExtent,
            viewportHeight: viewportHeight,
            maxScrollExtent: maxScrollExtent,
          ),
        );

        return NotificationListener<ScrollNotification>(
          onNotification: _onScrollNotification,
          child: ListView.builder(
            controller: _controller,
            itemExtent: rowExtent,
            itemCount: widget.tracks.length,
            itemBuilder: (ctx, idx) {
              final item = widget.tracks[idx];
              final active = idx == widget.currentIndex;
              return DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: idx == widget.tracks.length - 1
                          ? Colors.transparent
                          : tokens.hairline,
                    ),
                  ),
                ),
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    active ? LucideIcons.volume2 : LucideIcons.music,
                    size: 18,
                    color: active ? tokens.brand : tokens.inkSecondary,
                  ),
                  title: Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? tokens.brandText : tokens.ink,
                    ),
                  ),
                  subtitle: Text(
                    Formatters.fileSize(item.size),
                    style: TextStyle(fontSize: 11, color: tokens.inkSecondary),
                  ),
                  onTap: () => widget.onTrackTap(idx),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
