import '../../../shared/models/file_models.dart';
import '../../../shared/models/storage_models.dart';

/// Native preview renderer categories supported in Zdir5 Mobile (zero WebView).
enum PreviewKind {
  image,
  video,
  audio,
  pdf,
  markdown,
  code,
  unsupported;

  bool get isSupported => this != unsupported;
  bool get isTextBased => this == markdown || this == code;
}

/// Classifies Zdir5 files into native preview renderers, mirroring the backend
/// allowlists in `zdir5/internal/service/preview.go`.
///
/// Office documents (`.docx`, `.xlsx`, `.pptx`) are intentionally classified as
/// [PreviewKind.unsupported] and handled via download + system open/share.
/// Active web content (`.svg`, `.html`, `.xml`) is classified as [PreviewKind.code]
/// so it is always displayed safely as highlighted source text.
abstract final class PreviewClassifier {
  /// Maximum UTF-8 text size allowed for inline preview and editing (100 KiB).
  static const int maxTextPreviewBytes = 100 * 1024;

  static const Set<String> _imageExts = {
    'png',
    'jpg',
    'jpeg',
    'gif',
    'webp',
    'bmp',
    'ico',
    'avif',
    'heic',
  };

  static const Set<String> _videoExts = {
    'mp4',
    'm4v',
    'webm',
    'ogv',
    'mov',
    'mkv',
    'avi',
    'flv',
    'wmv',
    'mts',
    'm2ts',
    'mpg',
    'mpeg',
    '3gp',
    'rmvb',
  };

  static const Set<String> _audioExts = {
    'mp3',
    'wav',
    'ogg',
    'oga',
    'm4a',
    'aac',
    'flac',
    'wma',
    'opus',
    'ape',
    'aiff',
    'mid',
    'midi',
  };

  static const Set<String> _markdownExts = {'md', 'markdown'};

  static const Set<String> _textExts = {
    'txt', 'json', 'jsonc', 'json5', 'yaml', 'yml', 'toml', 'ini', 'conf',
    'cfg', 'properties', 'log', 'csv', 'tsv', 'rst', 'tex', 'xml', 'html',
    'htm', 'xhtml', 'svg', 'css', 'scss', 'sass', 'less', 'js', 'mjs', 'cjs',
    'ts', 'tsx', 'jsx', 'vue', 'svelte', 'go', 'py', 'rb', 'php', 'java',
    'kt', 'kts', 'c', 'h', 'cc', 'cpp', 'cxx', 'hpp', 'hxx', 'cs', 'rs',
    'swift', 'm', 'mm', 'scala', 'lua', 'dart', 'r', 'groovy', 'gradle',
    'ex', 'exs', 'erl', 'hs', 'clj', 'cljs', 'cljc', 'pl', 'pm', 'asm', 's',
    'vb', 'fs', 'sh', 'bash', 'zsh', 'fish', 'ps1', 'psm1', 'bat', 'cmd',
    'cmake', 'proto', 'vim', 'nginx', 'sql', 'graphql', 'gql', 'env',
    'gitignore', 'dockerignore', 'editorconfig', 'mod', 'sum', 'diff', 'patch',
  };

  static const Set<String> _textSpecialNames = {
    'dockerfile',
    'makefile',
    'license',
    'readme',
    'changelog',
    'justfile',
    '.env',
    'jenkinsfile',
    'vagrantfile',
    'authors',
    'notice',
  };

  /// Determines the native [PreviewKind] for [entry].
  static PreviewKind classify(FileEntry entry) {
    if (entry.isDir) return PreviewKind.unsupported;

    final ext = entry.extension;
    if (_imageExts.contains(ext)) return PreviewKind.image;
    if (_videoExts.contains(ext) ||
        (ext == 'ts' && entry.size > maxTextPreviewBytes)) {
      return PreviewKind.video;
    }
    if (_audioExts.contains(ext)) return PreviewKind.audio;
    if (ext == 'pdf') return PreviewKind.pdf;
    if (_markdownExts.contains(ext)) return PreviewKind.markdown;
    if (_textExts.contains(ext) ||
        _textSpecialNames.contains(entry.name.toLowerCase())) {
      return PreviewKind.code;
    }
    return PreviewKind.unsupported;
  }

  /// Whether [entry] can be opened in the native text editor under [caps].
  static bool canEditText(FileEntry entry, StorageCapabilities caps) {
    final kind = classify(entry);
    return caps.upload &&
        kind.isTextBased &&
        entry.size <= maxTextPreviewBytes;
  }

  /// Maps a filename to a `highlight` package language key, or `null` for plain text.
  static String? highlightLanguageFor(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower == 'dockerfile') return 'dockerfile';
    if (lower == 'makefile') return 'makefile';

    final dot = lower.lastIndexOf('.');
    if (dot < 0 || dot == lower.length - 1) return null;
    final ext = lower.substring(dot + 1);

    return switch (ext) {
      'dart' => 'dart',
      'go' => 'go',
      'py' => 'python',
      'js' || 'mjs' || 'cjs' || 'jsx' => 'javascript',
      'ts' || 'tsx' => 'typescript',
      'json' || 'jsonc' || 'json5' => 'json',
      'yaml' || 'yml' => 'yaml',
      'xml' || 'html' || 'htm' || 'xhtml' || 'svg' || 'vue' => 'xml',
      'css' => 'css',
      'scss' || 'sass' => 'scss',
      'less' => 'less',
      'sh' || 'bash' || 'zsh' => 'bash',
      'sql' => 'sql',
      'rs' => 'rust',
      'java' => 'java',
      'kt' || 'kts' => 'kotlin',
      'swift' => 'swift',
      'c' || 'h' || 'cc' || 'cpp' || 'cxx' || 'hpp' => 'cpp',
      'cs' => 'cs',
      'php' => 'php',
      'rb' => 'ruby',
      'lua' => 'lua',
      'md' || 'markdown' => 'markdown',
      'diff' || 'patch' => 'diff',
      'ini' || 'toml' || 'conf' || 'cfg' || 'properties' || 'env' => 'ini',
      'nginx' => 'nginx',
      'makefile' => 'makefile',
      'gradle' || 'groovy' => 'gradle',
      _ => null,
    };
  }
}
