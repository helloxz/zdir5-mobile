import 'dart:isolate';

import 'package:highlight/highlight.dart' show highlight, Node;
import 'package:material_ui/material_ui.dart';

/// Lightweight token emitted from the background syntax-highlighting isolate.
class HighlightToken {
  const HighlightToken(this.text, this.className);

  final String text;
  final String? className;
}

/// Parses and highlights source code off the main UI thread using [Isolate.run]
/// so large text/code files (up to 100 KiB) render without jank.
abstract final class CodeHighlighter {
  /// Tokenizes [source] in a background isolate. Falls back to plain text if
  /// [language] is null or unsupported.
  static Future<List<HighlightToken>> tokenize({
    required String source,
    String? language,
  }) async {
    if (source.isEmpty || language == null || language.isEmpty) {
      return [HighlightToken(source, null)];
    }

    return Isolate.run(() {
      try {
        final result = highlight.parse(source, language: language);
        final nodes = result.nodes;
        if (nodes == null || nodes.isEmpty) {
          return [HighlightToken(source, null)];
        }
        final out = <HighlightToken>[];
        void walk(List<Node> list, String? inheritedClass) {
          for (final node in list) {
            final cls = node.className ?? inheritedClass;
            if (node.value != null && node.value!.isNotEmpty) {
              out.add(HighlightToken(node.value!, cls));
            } else if (node.children != null) {
              walk(node.children!, cls);
            }
          }
        }

        walk(nodes, null);
        return out.isEmpty ? [HighlightToken(source, null)] : out;
      } catch (_) {
        return [HighlightToken(source, null)];
      }
    });
  }

  /// Builds styled [TextSpan] children matching Cloud Air light/dark palettes.
  static TextSpan buildTextSpan({
    required List<HighlightToken> tokens,
    required Brightness brightness,
    required TextStyle baseStyle,
  }) {
    final palette = brightness == Brightness.dark ? _darkPalette : _lightPalette;
    return TextSpan(
      style: baseStyle,
      children: [
        for (final token in tokens)
          TextSpan(
            text: token.text,
            style: token.className != null && palette.containsKey(token.className)
                ? TextStyle(color: palette[token.className])
                : null,
          ),
      ],
    );
  }

  static const Map<String, Color> _lightPalette = {
    'keyword': Color(0xFF7C3AED),
    'built_in': Color(0xFF0E7090),
    'type': Color(0xFF0E7090),
    'literal': Color(0xFF1D4ED8),
    'number': Color(0xFFB54708),
    'string': Color(0xFF067647),
    'regexp': Color(0xFF067647),
    'symbol': Color(0xFF067647),
    'comment': Color(0xFF6B7280),
    'doctag': Color(0xFF6B7280),
    'meta': Color(0xFF9333EA),
    'title': Color(0xFF2563EB),
    'section': Color(0xFF2563EB),
    'attr': Color(0xFF1D4ED8),
    'attribute': Color(0xFF1D4ED8),
    'variable': Color(0xFFB42318),
    'tag': Color(0xFF1D4ED8),
    'name': Color(0xFF1D4ED8),
    'addition': Color(0xFF067647),
    'deletion': Color(0xFFB42318),
  };

  static const Map<String, Color> _darkPalette = {
    'keyword': Color(0xFFC4B5FD),
    'built_in': Color(0xFF38BDF8),
    'type': Color(0xFF38BDF8),
    'literal': Color(0xFF93C5FD),
    'number': Color(0xFFFBBF24),
    'string': Color(0xFF6EE7B7),
    'regexp': Color(0xFF6EE7B7),
    'symbol': Color(0xFF6EE7B7),
    'comment': Color(0xFF7D8590),
    'doctag': Color(0xFF7D8590),
    'meta': Color(0xFFD8B4FE),
    'title': Color(0xFF82B1FF),
    'section': Color(0xFF82B1FF),
    'attr': Color(0xFF93C5FD),
    'attribute': Color(0xFF93C5FD),
    'variable': Color(0xFFFCA5A5),
    'tag': Color(0xFF93C5FD),
    'name': Color(0xFF93C5FD),
    'addition': Color(0xFF6EE7B7),
    'deletion': Color(0xFFFCA5A5),
  };
}
