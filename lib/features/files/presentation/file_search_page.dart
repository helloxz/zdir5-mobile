import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_error_state.dart';
import '../../preview/domain/preview_classifier.dart';
import '../../preview/presentation/preview_launcher.dart';
import 'widgets/file_detail_panel.dart';
import 'widgets/file_thumbnail_badge.dart';

/// Recursive storage search screen with Drift-backed recent search history.
///
/// Returns the selected directory path (`String`) via [Navigator.pop] when the
/// user taps a matched directory so the caller can navigate straight into it.
class FileSearchPage extends ConsumerStatefulWidget {
  const FileSearchPage({
    super.key,
    required this.server,
    required this.storage,
    required this.isAdmin,
    this.initialScopePath = '',
  });

  final Server server;
  final StorageInfo storage;
  final bool isAdmin;
  final String initialScopePath;

  @override
  ConsumerState<FileSearchPage> createState() => _FileSearchPageState();
}

class _FileSearchPageState extends ConsumerState<FileSearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  late final Stream<List<SearchHistory>> _historyStream;

  bool _searching = false;
  bool _hasSearched = false;
  String _activeQuery = '';
  FileSearchResult? _result;
  String? _errorKey;
  int _searchGen = 0;
  CancelToken? _searchCancelToken;

  @override
  void initState() {
    super.initState();
    _historyStream =
        ref.read(appDatabaseProvider).watchSearchHistory(widget.server.id);
  }

  @override
  void dispose() {
    _cancelActiveSearch();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _cancelActiveSearch() {
    final token = _searchCancelToken;
    _searchCancelToken = null;
    if (token != null && !token.isCancelled) {
      token.cancel('search_superseded');
    }
  }

  Future<void> _executeSearch(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return;

    _controller.text = query;
    _controller.selection = TextSelection.collapsed(offset: query.length);
    _focusNode.unfocus();

    final gen = ++_searchGen;
    _cancelActiveSearch();
    final cancelToken = CancelToken();
    _searchCancelToken = cancelToken;
    setState(() {
      _searching = true;
      _hasSearched = true;
      _activeQuery = query;
      _errorKey = null;
    });

    await ref.read(appDatabaseProvider).recordSearchQuery(
          widget.server.id,
          query,
        );
    if (!mounted || gen != _searchGen || cancelToken.isCancelled) return;

    try {
      final res = await ref.read(filesRepositoryProvider).searchEntries(
            server: widget.server,
            storageId: widget.storage.id,
            query: query,
            path: widget.initialScopePath,
            cancelToken: cancelToken,
          );
      if (!mounted || gen != _searchGen || cancelToken.isCancelled) return;
      setState(() {
        _result = res;
        _searching = false;
      });
    } on ApiException catch (err) {
      if (!mounted || gen != _searchGen || cancelToken.isCancelled) return;
      setState(() {
        _result = null;
        _errorKey = err.errorKey;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || gen != _searchGen || cancelToken.isCancelled) return;
      setState(() {
        _result = null;
        _errorKey = 'ui.errors.network';
        _searching = false;
      });
    } finally {
      if (identical(_searchCancelToken, cancelToken)) {
        _searchCancelToken = null;
      }
    }
  }

  void _clearSearch() {
    _searchGen++;
    _cancelActiveSearch();
    _controller.clear();
    setState(() {
      _searching = false;
      _hasSearched = false;
      _activeQuery = '';
      _result = null;
      _errorKey = null;
    });
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final isZh = locale.languageCode.startsWith('zh');

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Cloud Air top search bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(LucideIcons.arrowLeft, color: tokens.ink),
                      ),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(
                                CloudAirTokens.radiusPill),
                            boxShadow: tokens.cardShadow,
                            border: Border.all(color: tokens.hairline),
                          ),
                          child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            autofocus: true,
                            textInputAction: TextInputAction.search,
                            onSubmitted: _executeSearch,
                            decoration: InputDecoration(
                              hintText: l10n.filesSearchHint,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              prefixIcon: Icon(
                                LucideIcons.search,
                                size: 17,
                                color: tokens.inkSecondary,
                              ),
                              suffixIcon:
                                  ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _controller,
                                builder: (_, value, _) {
                                  if (value.text.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return IconButton(
                                    onPressed: _clearSearch,
                                    icon: Icon(
                                      LucideIcons.x,
                                      size: 16,
                                      color: tokens.inkSecondary,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                if (widget.initialScopePath.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text(
                      l10n.filesSearchInFolder('/${widget.initialScopePath}'),
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ),

                Expanded(
                  child: _searching
                      ? const Center(child: CircularProgressIndicator())
                      : !_hasSearched
                          ? _buildHistoryView(context)
                          : _errorKey != null
                              ? _buildErrorView(context, locale)
                              : _buildResultsView(context, isZh),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryView(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final db = ref.read(appDatabaseProvider);

    return StreamBuilder<List<SearchHistory>>(
      stream: _historyStream,
      builder: (context, snapshot) {
        final history = snapshot.data ?? const [];
        if (history.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.search, size: 36, color: tokens.inkTertiary),
                  const SizedBox(height: 12),
                  Text(
                    l10n.filesSearchSubmitHint(widget.storage.name),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Row(
              children: [
                Text(
                  l10n.filesSearchHistoryTitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tokens.inkSecondary,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => db.clearSearchHistory(widget.server.id),
                  child: Text(l10n.filesSearchHistoryClear),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in history)
                  InputChip(
                    label: Text(
                      item.query,
                      style: TextStyle(fontSize: 13, color: tokens.ink),
                    ),
                    backgroundColor: tokens.surface,
                    side: BorderSide(color: tokens.hairline),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(CloudAirTokens.radiusPill),
                    ),
                    onPressed: () => _executeSearch(item.query),
                    onDeleted: () => db.deleteSearchHistoryItem(item.id),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildErrorView(BuildContext context, Locale locale) {
    final l10n = AppLocalizations.of(context);
    return CloudAirErrorState(
      message: BackendErrorMapper.translate(_errorKey!, locale),
      retryLabel: l10n.retryAction,
      onRetry: () => _executeSearch(_activeQuery),
    );
  }

  Widget _buildResultsView(BuildContext context, bool isZh) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final res = _result;
    final entries = res?.entries ?? const <FileEntry>[];

    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.folderSearch, size: 40, color: tokens.inkTertiary),
              const SizedBox(height: 12),
              Text(
                l10n.filesSearchNoResults,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: tokens.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.filesSearchNoResultsSubtitle,
                style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
              ),
            ],
          ),
        ),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return CustomScrollView(
      slivers: [
        if (res != null && (res.truncated || res.incomplete))
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            sliver: SliverToBoxAdapter(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: tokens.warning.withValues(alpha: 0.13),
                  borderRadius:
                      BorderRadius.circular(CloudAirTokens.radiusItem),
                ),
                child: Text(
                  res.truncated
                      ? l10n.filesSearchTruncated
                      : l10n.filesSearchIncomplete,
                  style: TextStyle(fontSize: 12, color: tokens.warning),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          sliver: SliverList.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              final isFirst = index == 0;
              final isLast = index == entries.length - 1;
              final radius = BorderRadius.vertical(
                top: isFirst
                    ? const Radius.circular(CloudAirTokens.radiusCard)
                    : Radius.zero,
                bottom: isLast
                    ? const Radius.circular(CloudAirTokens.radiusCard)
                    : Radius.zero,
              );
              final parentLabel =
                  entry.parentPath.isEmpty ? '/' : '/${entry.parentPath}';
              final meta = entry.isDir
                  ? parentLabel
                  : '$parentLabel · ${Formatters.fileSize(entry.size)} · ${Formatters.relativeDateTime(entry.modifiedAt, isZh: isZh)}';
              return Container(
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: radius,
                  border: Border(
                    top: isFirst && isDark
                        ? BorderSide(color: tokens.hairline)
                        : BorderSide.none,
                    left: isDark
                        ? BorderSide(color: tokens.hairline)
                        : BorderSide.none,
                    right: isDark
                        ? BorderSide(color: tokens.hairline)
                        : BorderSide.none,
                    bottom: isLast
                        ? (isDark
                            ? BorderSide(color: tokens.hairline)
                            : BorderSide.none)
                        : BorderSide(color: tokens.hairline),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: radius,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        if (entry.isDir) {
                          Navigator.of(context).pop(entry.path);
                        } else if (widget.storage.capabilities.preview &&
                            PreviewClassifier.classify(entry).isSupported) {
                          PreviewLauncher.openPreview(
                            context: context,
                            server: widget.server,
                            storageId: widget.storage.id,
                            entry: entry,
                            capabilities: widget.storage.capabilities,
                            siblingEntries: entries,
                          );
                        } else {
                          FileDetailPanel.showBottomSheet(
                            context: context,
                            entry: entry,
                            server: widget.server,
                            storageId: widget.storage.id,
                            isAdmin: widget.isAdmin,
                            capabilities: widget.storage.capabilities,
                            actions: FileEntryActions(
                              onOpenExternal: () =>
                                  PreviewLauncher.downloadAndDispatch(
                                context: context,
                                ref: ref,
                                server: widget.server,
                                storageId: widget.storage.id,
                                entry: entry,
                                share: false,
                              ),
                              onShareFile: () =>
                                  PreviewLauncher.downloadAndDispatch(
                                context: context,
                                ref: ref,
                                server: widget.server,
                                storageId: widget.storage.id,
                                entry: entry,
                                share: true,
                              ),
                            ),
                          );
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            FileThumbnailBadge(
                              entry: entry,
                              server: widget.server,
                              storageId: widget.storage.id,
                              size: 40,
                              iconSize: 19,
                              radius: 13,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _HighlightedName(
                                    text: entry.name,
                                    query: _activeQuery,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    meta,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: tokens.inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              entry.isDir
                                  ? LucideIcons.chevronRight
                                  : LucideIcons.ellipsis,
                              size: 16,
                              color: tokens.inkTertiary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _HighlightedName extends StatelessWidget {
  const _HighlightedName({
    required this.text,
    required this.query,
  });

  final String text;
  final String query;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final baseStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: tokens.ink,
    );

    if (query.isEmpty) {
      return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: baseStyle);
    }

    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;

    while (true) {
      final index = lowerText.indexOf(lowerQuery, start);
      if (index < 0) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start)));
        }
        break;
      }
      if (index > start) {
        spans.add(TextSpan(text: text.substring(start, index)));
      }
      spans.add(
        TextSpan(
          text: text.substring(index, index + query.length),
          style: TextStyle(
            color: tokens.brandText,
            backgroundColor: tokens.brandSoft,
          ),
        ),
      );
      start = index + query.length;
    }

    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(style: baseStyle, children: spans),
    );
  }
}
