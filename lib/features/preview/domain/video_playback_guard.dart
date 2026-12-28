import 'dart:async';

/// Monitors one in-flight video load attempt with an inactivity deadline.
///
/// Unlike a fixed total timeout, the inactivity deadline is reset whenever
/// [noteProgress] reports real progress (buffering advancing, header parsed or
/// playback position moving), so slow remote streams can keep loading as long
/// as data flows. [onSlowLoading] fires once after [slowHintDelay] to surface a
/// gentle "still buffering" hint, while [onInactivityTimeout] fires only after
/// [inactivityTimeout] with no progress. After a timeout, [continueWaiting]
/// lets the user extend the same attempt without reopening the media.
class VideoLoadWatchdog {
  VideoLoadWatchdog({
    required this.onSlowLoading,
    required this.onInactivityTimeout,
    this.inactivityTimeout = defaultInactivityTimeout,
    this.slowHintDelay = defaultSlowHintDelay,
  });

  /// Default no-progress window before declaring a load attempt stalled.
  static const Duration defaultInactivityTimeout = Duration(seconds: 28);

  /// Default delay before surfacing a "still buffering" hint.
  static const Duration defaultSlowHintDelay = Duration(seconds: 8);

  final Duration inactivityTimeout;
  final Duration slowHintDelay;
  final void Function() onSlowLoading;
  final void Function() onInactivityTimeout;

  Timer? _inactivityTimer;
  Timer? _slowHintTimer;
  bool _active = false;
  bool _timedOut = false;
  bool _slowLoadingNotified = false;

  /// Whether a load attempt is currently being monitored.
  bool get isActive => _active;

  /// Whether the current attempt timed out without progress.
  bool get isTimedOut => _timedOut;

  /// Starts a fresh load attempt and arms both timers.
  void start() {
    _inactivityTimer?.cancel();
    _slowHintTimer?.cancel();
    _active = true;
    _timedOut = false;
    _slowLoadingNotified = false;
    _armInactivityTimer();
    _armSlowHintTimer();
  }

  /// Reports real loading/buffering/playback progress.
  ///
  /// Returns `true` when progress resumed after a timeout so the caller can
  /// clear its timeout UI state.
  bool noteProgress() {
    if (!_active) return false;
    final resumed = _timedOut;
    _timedOut = false;
    _armInactivityTimer();
    return resumed;
  }

  /// Lets the user keep waiting after an inactivity timeout.
  void continueWaiting() {
    if (!_active) return;
    _timedOut = false;
    _slowLoadingNotified = true;
    _armInactivityTimer();
  }

  /// Stops monitoring once playback is ready, failed or the page is disposed.
  void stop() {
    _inactivityTimer?.cancel();
    _slowHintTimer?.cancel();
    _inactivityTimer = null;
    _slowHintTimer = null;
    _active = false;
    _timedOut = false;
  }

  void _armInactivityTimer() {
    _inactivityTimer?.cancel();
    if (!_active) return;
    _inactivityTimer = Timer(inactivityTimeout, () {
      _inactivityTimer = null;
      if (!_active || _timedOut) return;
      _timedOut = true;
      onInactivityTimeout();
    });
  }

  void _armSlowHintTimer() {
    _slowHintTimer?.cancel();
    if (!_active || _slowLoadingNotified) return;
    _slowHintTimer = Timer(slowHintDelay, () {
      _slowHintTimer = null;
      if (!_active || _timedOut || _slowLoadingNotified) return;
      _slowLoadingNotified = true;
      onSlowLoading();
    });
  }
}
