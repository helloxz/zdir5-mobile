import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zdir5_mobile/core/storage/preferences_service.dart';

void main() {
  group('PreferencesService video playback preferences', () {
    test('defaults video speed to 1.0 and volume to 100', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());

      expect(prefs.getVideoPlaybackSpeed(), 1.0);
      expect(prefs.getVideoVolume(), 100.0);
    });

    test('persists video speed and volume across service instances', () async {
      SharedPreferences.setMockInitialValues({});
      final first = PreferencesService(await SharedPreferences.getInstance());
      await first.setVideoPlaybackSpeed(1.5);
      await first.setVideoVolume(42.0);

      final second = PreferencesService(await SharedPreferences.getInstance());
      expect(second.getVideoPlaybackSpeed(), 1.5);
      expect(second.getVideoVolume(), 42.0);
    });

    test('ignores unsupported speed and clamps out-of-range volume', () async {
      SharedPreferences.setMockInitialValues({
        'pref_video_speed': 3.0,
        'pref_video_volume': 180.0,
      });
      final prefs = PreferencesService(await SharedPreferences.getInstance());

      expect(prefs.getVideoPlaybackSpeed(), 1.0);
      expect(prefs.getVideoVolume(), 100.0);

      await prefs.setVideoVolume(-20.0);
      expect(prefs.getVideoVolume(), 0.0);
    });
  });

  group('PreferencesService telemetry preferences', () {
    test('defaults telemetry to enabled and persists opt-out', () async {
      SharedPreferences.setMockInitialValues({});
      final first = PreferencesService(await SharedPreferences.getInstance());
      expect(first.getTelemetryEnabled(), isTrue);
      expect(first.getTelemetryInstallId(), isNull);
      expect(first.getTelemetryLastAttemptDay(), isNull);
      expect(first.getTelemetryLastStatus(), isNull);

      await first.setTelemetryEnabled(false);
      await first.setTelemetryInstallId('11111111-1111-4111-8111-111111111111');
      await first.setTelemetryLastAttemptDay('2026-12-28');
      await first.setTelemetryLastStatus('ok');

      final second = PreferencesService(await SharedPreferences.getInstance());
      expect(second.getTelemetryEnabled(), isFalse);
      expect(
        second.getTelemetryInstallId(),
        '11111111-1111-4111-8111-111111111111',
      );
      expect(second.getTelemetryLastAttemptDay(), '2026-12-28');
      expect(second.getTelemetryLastStatus(), 'ok');
    });
  });

  group('PreferencesService audio playback preferences', () {
    test('defaults audio speed to 1.0 and volume to 100', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesService(await SharedPreferences.getInstance());

      expect(prefs.getAudioPlaybackSpeed(), 1.0);
      expect(prefs.getAudioVolume(), 100.0);
    });

    test('persists audio speed and volume across service instances',
        () async {
      SharedPreferences.setMockInitialValues({});
      final first = PreferencesService(await SharedPreferences.getInstance());
      await first.setAudioPlaybackSpeed(1.5);
      await first.setAudioVolume(35.0);

      final second = PreferencesService(await SharedPreferences.getInstance());
      expect(second.getAudioPlaybackSpeed(), 1.5);
      expect(second.getAudioVolume(), 35.0);
    });

    test('ignores unsupported audio speed and clamps invalid volume',
        () async {
      SharedPreferences.setMockInitialValues({
        'pref_audio_speed': 3.0,
        'pref_audio_volume': -10.0,
      });
      final prefs = PreferencesService(await SharedPreferences.getInstance());

      expect(prefs.getAudioPlaybackSpeed(), 1.0);
      expect(prefs.getAudioVolume(), 0.0);
    });
  });

  group('PreferencesService app update preferences', () {
    test('persists silent check timestamp and skipped version', () async {
      SharedPreferences.setMockInitialValues({});
      final first = PreferencesService(await SharedPreferences.getInstance());
      expect(first.getUpdateLastSilentCheckMs(), isNull);
      expect(first.getUpdateSkippedVersion(), isNull);

      await first.setUpdateLastSilentCheckMs(1767000000000);
      await first.setUpdateSkippedVersion('0.0.7');

      final second = PreferencesService(await SharedPreferences.getInstance());
      expect(second.getUpdateLastSilentCheckMs(), 1767000000000);
      expect(second.getUpdateSkippedVersion(), '0.0.7');

      await second.setUpdateSkippedVersion(null);
      expect(second.getUpdateSkippedVersion(), isNull);
    });
  });
}
