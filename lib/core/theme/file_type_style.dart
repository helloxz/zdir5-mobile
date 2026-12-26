import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Semantic visual representation for a file or directory entry.
@immutable
class FileTypeStyle {
  const FileTypeStyle({
    required this.icon,
    required this.foreground,
    required this.background,
  });

  final IconData icon;
  final Color foreground;
  final Color background;
}

/// Resolves consistent Lucide icons and semantic category colors matching
/// Zdir5's file type taxonomy across light and dark modes.
abstract final class FileTypeStyleResolver {
  /// Returns the icon and tinted badge colors for [fileName] or directory.
  static FileTypeStyle resolve({
    required String fileName,
    required bool isDir,
    required Brightness brightness,
  }) {
    final isDark = brightness == Brightness.dark;
    if (isDir) {
      return _tinted(
        LucideIcons.folder,
        isDark ? const Color(0xFF638CFF) : const Color(0xFF3B6EF6),
        isDark,
      );
    }

    final dot = fileName.lastIndexOf('.');
    final ext = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : '';

    return switch (ext) {
      'pdf' => _tinted(
          LucideIcons.fileText,
          isDark ? const Color(0xFFF97066) : const Color(0xFFB42318),
          isDark,
        ),
      'doc' || 'docx' || 'txt' || 'md' || 'markdown' || 'rtf' => _tinted(
          LucideIcons.fileText,
          isDark ? const Color(0xFF84ADFF) : const Color(0xFF175CD3),
          isDark,
        ),
      'jpg' || 'jpeg' || 'png' || 'gif' || 'webp' || 'bmp' || 'svg' || 'avif' || 'heic' =>
        _tinted(
          LucideIcons.fileImage,
          isDark ? const Color(0xFFB692F6) : const Color(0xFF5925DC),
          isDark,
        ),
      'mp4' || 'mkv' || 'avi' || 'mov' || 'webm' || 'm4v' || 'flv' || 'wmv' ||
      'mpg' || 'mpeg' || 'ogv' || 'mts' || 'm2ts' || '3gp' || 'rmvb' =>
        _tinted(
          LucideIcons.filePlay,
          isDark ? const Color(0xFF8098F9) : const Color(0xFF3538CD),
          isDark,
        ),
      'mp3' || 'wav' || 'flac' || 'm4a' || 'aac' || 'ogg' || 'opus' => _tinted(
          LucideIcons.fileMusic,
          isDark ? const Color(0xFFF670C7) : const Color(0xFFC11574),
          isDark,
        ),
      'xls' || 'xlsx' || 'csv' || 'tsv' => _tinted(
          LucideIcons.fileSpreadsheet,
          isDark ? const Color(0xFF47CD89) : const Color(0xFF067647),
          isDark,
        ),
      'ppt' || 'pptx' || 'odp' || 'key' => _tinted(
          LucideIcons.presentation,
          isDark ? const Color(0xFFFD853A) : const Color(0xFFC4320A),
          isDark,
        ),
      'zip' || 'rar' || '7z' || 'tar' || 'gz' || 'bz2' || 'xz' => _tinted(
          LucideIcons.fileArchive,
          isDark ? const Color(0xFFFDB022) : const Color(0xFFB54708),
          isDark,
        ),
      'js' || 'ts' || 'tsx' || 'jsx' || 'go' || 'py' || 'dart' || 'json' ||
      'yaml' || 'yml' || 'toml' || 'xml' || 'html' || 'css' || 'sh' ||
      'sql' || 'rs' || 'java' || 'kt' || 'swift' || 'c' || 'cpp' || 'h' =>
        _tinted(
          LucideIcons.fileCode,
          isDark ? const Color(0xFF36BFFA) : const Color(0xFF0E7090),
          isDark,
        ),
      'apk' || 'ipa' => _tinted(
          LucideIcons.smartphone,
          isDark ? const Color(0xFF2ED3B7) : const Color(0xFF0E9384),
          isDark,
        ),
      'iso' || 'dmg' || 'img' => _tinted(
          LucideIcons.disc,
          isDark ? const Color(0xFF98A2B3) : const Color(0xFF344054),
          isDark,
        ),
      _ => _tinted(
          LucideIcons.file,
          isDark ? const Color(0xFF98A2B3) : const Color(0xFF475467),
          isDark,
        ),
    };
  }

  static FileTypeStyle _tinted(IconData icon, Color fg, bool isDark) {
    return FileTypeStyle(
      icon: icon,
      foreground: fg,
      background: fg.withValues(alpha: isDark ? 0.16 : 0.10),
    );
  }
}
