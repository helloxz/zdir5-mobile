import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/file_models.dart';
import '../../../shared/models/storage_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import '../domain/code_highlighter.dart';
import '../domain/preview_classifier.dart';

/// Native text, source code, and Markdown viewer with inline editor supporting
/// Zdir5's 100 KiB UTF-8 limit and ETag (`If-Match`) optimistic concurrency.
class TextPreviewEditorPage extends ConsumerStatefulWidget {
  const TextPreviewEditorPage({
    super.key,
    required this.server,
    required this.storageId,
    required this.entry,
    required this.capabilities,
  });

  final Server server;
  final int storageId;
  final FileEntry entry;
  final StorageCapabilities capabilities;

  @override
  ConsumerState<TextPreviewEditorPage> createState() =>
      _TextPreviewEditorPageState();
}

class _TextPreviewEditorPageState extends ConsumerState<TextPreviewEditorPage> {
  final _editController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _editing = false;
  bool _showMarkdownSource = false;
  bool _tooLarge = false;
  bool _didModifyFile = false;
  String? _errorKey;

  String _baselineContent = '';
  String _etag = '';
  List<HighlightToken> _highlightTokens = const [];

  String _lastEditorText = '';
  int _cachedByteCount = 0;
  bool _cachedDirty = false;
  String _cachedLineNumbers = '1';
  TextSpan? _cachedCodeSpan;
  Brightness? _cachedCodeBrightness;
  List<HighlightToken>? _cachedCodeTokens;

  bool get _isMarkdown =>
      PreviewClassifier.classify(widget.entry) == PreviewKind.markdown;

  bool get _canEdit =>
      !_tooLarge &&
      PreviewClassifier.canEditText(widget.entry, widget.capabilities);

  bool get _hasUnsavedChanges => _editing && _cachedDirty;

  int get _currentByteCount => _cachedByteCount;

  bool get _exceedsEditLimit =>
      _cachedByteCount > PreviewClassifier.maxTextPreviewBytes;

  @override
  void initState() {
    super.initState();
    _editController.addListener(_onEditorTextChanged);
    _loadText();
  }

  @override
  void dispose() {
    _editController.removeListener(_onEditorTextChanged);
    _editController.dispose();
    super.dispose();
  }

  void _syncEditorMetrics(String text) {
    _lastEditorText = text;
    _cachedByteCount = utf8.encode(text).length;
    _cachedDirty = text != _baselineContent;
  }

  void _updateCachedReadOnlyDerived(
    String content,
    List<HighlightToken> tokens,
  ) {
    final lineCount = '\n'.allMatches(content).length + 1;
    _cachedLineNumbers = List.generate(lineCount, (i) => '${i + 1}').join('\n');
    _highlightTokens = tokens;
    _cachedCodeSpan = null;
    _cachedCodeTokens = null;
  }

  void _onEditorTextChanged() {
    final text = _editController.text;
    // Ignore cursor/selection-only notifications so caret taps never trigger
    // full-buffer UTF-8 encoding or widget rebuilds.
    if (text == _lastEditorText) return;
    _syncEditorMetrics(text);
    if (_editing && mounted) {
      setState(() {});
    }
  }

  Future<void> _loadText() async {
    if (widget.entry.size > PreviewClassifier.maxTextPreviewBytes) {
      setState(() {
        _loading = false;
        _tooLarge = true;
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorKey = null;
      _tooLarge = false;
    });

    try {
      final payload = await ref.read(previewRepositoryProvider).fetchText(
            server: widget.server,
            storageId: widget.storageId,
            path: widget.entry.path,
          );
      final tokens = await CodeHighlighter.tokenize(
        source: payload.content,
        language: PreviewClassifier.highlightLanguageFor(widget.entry.name),
      );
      if (!mounted) return;
      setState(() {
        _baselineContent = payload.content;
        _etag = payload.etag;
        _updateCachedReadOnlyDerived(payload.content, tokens);
        _syncEditorMetrics(payload.content);
        _editController.text = payload.content;
        _loading = false;
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _tooLarge = err.errorKey == 'files.preview_too_large';
        _errorKey = _tooLarge ? null : err.errorKey;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorKey = 'ui.errors.network';
      });
    }
  }

  Future<void> _save({bool forceOverwrite = false}) async {
    if (_saving || _exceedsEditLimit) return;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final content = _editController.text;
    final ifMatch = forceOverwrite ? '*' : (_etag.isNotEmpty ? _etag : '*');

    setState(() => _saving = true);
    try {
      final res = await ref.read(previewRepositoryProvider).saveText(
            server: widget.server,
            storageId: widget.storageId,
            path: widget.entry.path,
            content: content,
            ifMatch: ifMatch,
          );
      final tokens = await CodeHighlighter.tokenize(
        source: content,
        language: PreviewClassifier.highlightLanguageFor(widget.entry.name),
      );
      if (!mounted) return;
      setState(() {
        _baselineContent = content;
        _etag = res.etag.isNotEmpty ? res.etag : _etag;
        _updateCachedReadOnlyDerived(content, tokens);
        _syncEditorMetrics(content);
        _saving = false;
        _didModifyFile = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.previewEditSaved)),
      );
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (err.statusCode == 409 || err.errorKey == 'files.edit_conflict') {
        await _handleEditConflict();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(BackendErrorMapper.translate(err.errorKey, locale)),
          backgroundColor: context.cloudAir.danger,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.networkError),
          backgroundColor: context.cloudAir.danger,
        ),
      );
    }
  }

  Future<void> _handleEditConflict() async {
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.previewConflictTitle),
        content: Text(l10n.previewConflictMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.cancelAction),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop('reload'),
            child: Text(l10n.previewConflictReload),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.warning),
            onPressed: () => Navigator.of(ctx).pop('overwrite'),
            child: Text(l10n.previewConflictOverwrite),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (choice == 'reload') {
      await _loadText();
    } else if (choice == 'overwrite') {
      await _save(forceOverwrite: true);
    }
  }

  Future<bool> _confirmDiscardIfDirty() async {
    if (!_hasUnsavedChanges) return true;
    final l10n = AppLocalizations.of(context);
    final tokens = context.cloudAir;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.previewDiscardTitle),
        content: Text(l10n.previewDiscardMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.previewDiscardConfirm),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _exitEditMode() async {
    if (!await _confirmDiscardIfDirty()) return;
    if (!mounted) return;
    setState(() {
      _syncEditorMetrics(_baselineContent);
      _editController.text = _baselineContent;
      _editing = false;
    });
  }

  Future<void> _downloadAndOpenExternal() async {
    final l10n = AppLocalizations.of(context);
    try {
      final file = await ref.read(previewRepositoryProvider).downloadToTempFile(
            server: widget.server,
            storageId: widget.storageId,
            entry: widget.entry,
          );
      await OpenFilex.open(file.path);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.previewLoadFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscardIfDirty() && context.mounted) {
          Navigator.of(context).pop(_didModifyFile);
        }
      },
      child: Scaffold(
        backgroundColor: tokens.canvas,
        appBar: AppBar(
          leading: IconButton(
            onPressed: () async {
              if (_editing) {
                await _exitEditMode();
                return;
              }
              if (context.mounted) {
                Navigator.of(context).pop(_didModifyFile);
              }
            },
            icon: Icon(
              _editing ? LucideIcons.x : LucideIcons.arrowLeft,
              color: tokens.ink,
            ),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              Text(
                _editing
                    ? '${Formatters.fileSize(_currentByteCount)} / 100 KB'
                    : Formatters.fileSize(widget.entry.size),
                style: TextStyle(
                  fontSize: 12,
                  color:
                      _exceedsEditLimit ? tokens.danger : tokens.inkSecondary,
                ),
              ),
            ],
          ),
          actions: [
            if (!_loading && !_tooLarge && _errorKey == null) ...[
              if (!_editing) ...[
                if (_isMarkdown)
                  IconButton(
                    tooltip: _showMarkdownSource
                        ? l10n.previewMarkdownRendered
                        : l10n.previewMarkdownSource,
                    onPressed: () => setState(
                      () => _showMarkdownSource = !_showMarkdownSource,
                    ),
                    icon: Icon(
                      _showMarkdownSource
                          ? LucideIcons.bookOpen
                          : LucideIcons.code,
                      size: 19,
                    ),
                  ),
                IconButton(
                  tooltip: l10n.previewCopyText,
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: _baselineContent),
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.previewCopied)),
                    );
                  },
                  icon: const Icon(LucideIcons.copy, size: 18),
                ),
                if (_canEdit)
                  IconButton(
                    tooltip: l10n.previewEditAction,
                    onPressed: () => setState(() => _editing = true),
                    icon: const Icon(LucideIcons.pencil, size: 18),
                  ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onPressed:
                        (_saving || _exceedsEditLimit || !_hasUnsavedChanges)
                            ? null
                            : () => _save(),
                    child: _saving
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            l10n.saveAction,
                            style: const TextStyle(fontSize: 13),
                          ),
                  ),
                ),
            ],
          ],
        ),
        body: _buildBody(context, tokens, l10n, locale),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    CloudAirTokens tokens,
    AppLocalizations l10n,
    Locale locale,
  ) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_tooLarge) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: CloudAirCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.fileWarning,
                    size: 36,
                    color: tokens.warning,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.previewTextTooLargeTitle,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.previewTextTooLargeSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _downloadAndOpenExternal,
                    icon: const Icon(LucideIcons.externalLink, size: 16),
                    label: Text(l10n.previewOpenExternal),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_errorKey != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: CloudAirCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.circleAlert, size: 34, color: tokens.danger),
                const SizedBox(height: 10),
                Text(
                  BackendErrorMapper.translate(_errorKey!, locale),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: tokens.ink),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _loadText,
                  child: Text(l10n.retryAction),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_editing) {
      return Column(
        children: [
          if (_exceedsEditLimit)
            Container(
              width: double.infinity,
              color: tokens.danger.withValues(alpha: 0.12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                l10n.previewEditTooLargeWarning,
                style: TextStyle(fontSize: 12, color: tokens.danger),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: CloudAirCard(
                padding: const EdgeInsets.all(14),
                child: TextField(
                  controller: _editController,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13.5,
                    height: 1.55,
                    color: tokens.ink,
                  ),
                  decoration: const InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_isMarkdown && !_showMarkdownSource) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: CloudAirCard(
          child: Markdown(
            data: _baselineContent,
            selectable: true,
            padding: const EdgeInsets.all(18),
            styleSheet: MarkdownStyleSheet(
              p: TextStyle(fontSize: 14.5, height: 1.65, color: tokens.ink),
              h1: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
              h2: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
              h3: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: tokens.ink,
              ),
              a: TextStyle(color: tokens.brandText),
              listBullet: TextStyle(fontSize: 14.5, color: tokens.inkSecondary),
              blockquote: TextStyle(
                fontSize: 14,
                color: tokens.inkSecondary,
              ),
              blockquoteDecoration: BoxDecoration(
                color: tokens.canvas,
                border: Border(
                  left: BorderSide(color: tokens.brand, width: 3),
                ),
              ),
              code: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                backgroundColor: tokens.surfaceVariant,
                color: tokens.ink,
              ),
              codeblockDecoration: BoxDecoration(
                color: tokens.canvas,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tokens.hairline),
              ),
              horizontalRuleDecoration: BoxDecoration(
                border: Border(top: BorderSide(color: tokens.hairline)),
              ),
            ),
          ),
        ),
      );
    }

    // Syntax-highlighted code viewer with synchronized line-number gutter
    final brightness = Theme.of(context).brightness;
    final codeStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 13,
      height: 1.55,
      color: tokens.ink,
    );
    if (_cachedCodeSpan == null ||
        _cachedCodeBrightness != brightness ||
        !identical(_cachedCodeTokens, _highlightTokens)) {
      _cachedCodeSpan = CodeHighlighter.buildTextSpan(
        tokens: _highlightTokens,
        brightness: brightness,
        baseStyle: codeStyle,
      );
      _cachedCodeBrightness = brightness;
      _cachedCodeTokens = _highlightTokens;
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: CloudAirCard(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  border: Border(right: BorderSide(color: tokens.hairline)),
                ),
                child: Text(
                  _cachedLineNumbers,
                  textAlign: TextAlign.right,
                  style: codeStyle.copyWith(color: tokens.inkTertiary),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: SelectableText.rich(_cachedCodeSpan!),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
