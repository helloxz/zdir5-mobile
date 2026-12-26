import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/features/preview/domain/code_highlighter.dart';
import 'package:zdir5_mobile/features/preview/domain/preview_classifier.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';

FileEntry _entry(String name, {bool isDir = false, int size = 1024}) {
  return FileEntry(
    name: name,
    path: name,
    isDir: isDir,
    size: size,
    modifiedAt: DateTime(2026, 12, 26),
    modifiedAtRaw: '2026-12-26T10:00:00Z',
  );
}

void main() {
  group('PreviewClassifier', () {
    test('classifies media, PDF, Markdown, code, and excludes Office / folders',
        () {
      expect(PreviewClassifier.classify(_entry('photo.webp')), PreviewKind.image);
      expect(PreviewClassifier.classify(_entry('clip.mkv')), PreviewKind.video);
      expect(PreviewClassifier.classify(_entry('movie.mpeg')), PreviewKind.video);
      expect(PreviewClassifier.classify(_entry('clip.mpg')), PreviewKind.video);
      // Small `.ts` files remain TypeScript code; large `.ts` files play as MPEG-TS video.
      expect(PreviewClassifier.classify(_entry('app.ts', size: 4096)), PreviewKind.code);
      expect(
        PreviewClassifier.classify(
          _entry('stream.ts', size: PreviewClassifier.maxTextPreviewBytes + 1),
        ),
        PreviewKind.video,
      );
      expect(PreviewClassifier.classify(_entry('track.flac')), PreviewKind.audio);
      expect(PreviewClassifier.classify(_entry('book.pdf')), PreviewKind.pdf);
      expect(
        PreviewClassifier.classify(_entry('README.md')),
        PreviewKind.markdown,
      );
      expect(PreviewClassifier.classify(_entry('main.go')), PreviewKind.code);
      expect(PreviewClassifier.classify(_entry('Dockerfile')), PreviewKind.code);

      // Active web content (SVG / HTML) must be previewed safely as source code.
      expect(PreviewClassifier.classify(_entry('vector.svg')), PreviewKind.code);
      expect(PreviewClassifier.classify(_entry('index.html')), PreviewKind.code);

      // Office documents are intentionally excluded (zero WebView policy).
      expect(
        PreviewClassifier.classify(_entry('report.docx')),
        PreviewKind.unsupported,
      );
      expect(
        PreviewClassifier.classify(_entry('budget.xlsx')),
        PreviewKind.unsupported,
      );
      expect(
        PreviewClassifier.classify(_entry('deck.pptx')),
        PreviewKind.unsupported,
      );
      expect(
        PreviewClassifier.classify(_entry('docs', isDir: true)),
        PreviewKind.unsupported,
      );
    });

    test('enforces upload capability and 100 KiB limit for text editing', () {
      const writable = StorageCapabilities(upload: true);
      const readOnly = StorageCapabilities(upload: false);

      expect(
        PreviewClassifier.canEditText(_entry('notes.md', size: 2048), writable),
        isTrue,
      );
      expect(
        PreviewClassifier.canEditText(_entry('notes.md', size: 2048), readOnly),
        isFalse,
      );
      expect(
        PreviewClassifier.canEditText(
          _entry('huge.log', size: PreviewClassifier.maxTextPreviewBytes + 1),
          writable,
        ),
        isFalse,
      );
      expect(
        PreviewClassifier.canEditText(_entry('pic.png', size: 100), writable),
        isFalse,
      );
    });
  });

  group('CodeHighlighter', () {
    test('highlights source code in background isolate without losing text',
        () async {
      const code = 'void main() {\n  final x = 42;\n}\n';
      final tokens = await CodeHighlighter.tokenize(
        source: code,
        language: PreviewClassifier.highlightLanguageFor('app.dart'),
      );

      expect(tokens, isNotEmpty);
      expect(tokens.map((t) => t.text).join(), code);
      expect(tokens.any((t) => t.className == 'keyword'), isTrue);
    });
  });
}
