/// Classifies libmpv log payloads and error messages surfaced through
/// `media_kit` so video loading can separate fatal media failures from
/// harmless audio/subtitle warnings.
abstract final class VideoPlaybackErrorClassifier {
  /// Identifies non-fatal libmpv audio-device initialization warnings that still
  /// allow video frames to decode and render normally.
  static bool isNonFatalAudioWarning(String message) {
    final lower = message.toLowerCase();
    return lower.contains('could not open/initialize audio device') ||
        lower.contains('-> no sound') ||
        (lower.contains('audio device') && lower.contains('no sound'));
  }

  /// Returns whether [prefix] is an audio-only libmpv log channel (`ad`/`ao`).
  static bool isAudioLogPrefix(String prefix) {
    final main = _mainPrefix(prefix);
    return main == 'ad' || main == 'ao';
  }

  /// Returns whether [prefix] is the audio decoder channel (`ad`/`ad/...`),
  /// which indicates undecodable audio rather than a missing output device.
  static bool isAudioDecoderLogPrefix(String prefix) {
    final main = _mainPrefix(prefix);
    return main == 'ad';
  }

  /// Returns whether [prefix] belongs to a non-video channel whose errors must
  /// not fail video initialization. The video track may still decode normally
  /// even when audio or subtitles fail.
  static bool isNonFatalLogPrefix(String prefix) {
    final main = _mainPrefix(prefix);
    return main == 'ad' ||
        main == 'ao' ||
        main == 'ass' ||
        main == 'sub' ||
        main == 'osd';
  }

  /// Returns whether [message] indicates the container or codec cannot be
  /// decoded by the bundled libmpv build (unsupported or corrupted media).
  static bool isUnsupportedMediaError(String message) {
    final lower = message.toLowerCase();
    return lower.contains('failed to initialize a decoder') ||
        lower.contains('could not open codec') ||
        lower.contains("couldn't open codec") ||
        lower.contains('decoder for codec') ||
        lower.contains('no video decoder') ||
        lower.contains('failed to recognize file format') ||
        lower.contains('unknown format') ||
        lower.contains('could not find codec parameters');
  }

  static String _mainPrefix(String prefix) {
    final normalized = prefix.trim().toLowerCase();
    if (normalized.isEmpty) return '';
    return normalized.split('/').first;
  }
}
