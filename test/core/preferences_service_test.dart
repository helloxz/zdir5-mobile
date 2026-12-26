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
}
