import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/features/preview/domain/video_playback_error.dart';
import 'package:zdir5_mobile/features/preview/domain/video_playback_guard.dart';

void main() {
  group('VideoLoadWatchdog', () {
    test(
      'emits slow hint at 8s and timeout only after 28s without progress',
      () {
        fakeAsync((async) {
          var slowHints = 0;
          var timeouts = 0;
          final watchdog = VideoLoadWatchdog(
            onSlowLoading: () => slowHints++,
            onInactivityTimeout: () => timeouts++,
          )..start();

          async.elapse(const Duration(seconds: 7));
          expect(slowHints, 0);
          expect(timeouts, 0);

          async.elapse(const Duration(seconds: 1));
          expect(slowHints, 1);
          expect(timeouts, 0);

          async.elapse(const Duration(seconds: 19));
          expect(timeouts, 0);

          async.elapse(const Duration(seconds: 1));
          expect(timeouts, 1);
          expect(watchdog.isTimedOut, isTrue);

          watchdog.stop();
        });
      },
    );

    test('progress resets inactivity deadline for slow remote streams', () {
      fakeAsync((async) {
        var timeouts = 0;
        final watchdog = VideoLoadWatchdog(
          onSlowLoading: () {},
          onInactivityTimeout: () => timeouts++,
        )..start();

        for (var i = 0; i < 5; i++) {
          async.elapse(const Duration(seconds: 20));
          expect(watchdog.noteProgress(), isFalse);
          expect(timeouts, 0);
        }

        async.elapse(const Duration(seconds: 27));
        expect(timeouts, 0);
        async.elapse(const Duration(seconds: 1));
        expect(timeouts, 1);

        watchdog.stop();
      });
    });

    test('continueWaiting restarts the inactivity window after timeout', () {
      fakeAsync((async) {
        var timeouts = 0;
        final watchdog = VideoLoadWatchdog(
          onSlowLoading: () {},
          onInactivityTimeout: () => timeouts++,
        )..start();

        async.elapse(const Duration(seconds: 28));
        expect(timeouts, 1);
        expect(watchdog.isTimedOut, isTrue);

        watchdog.continueWaiting();
        expect(watchdog.isTimedOut, isFalse);

        async.elapse(const Duration(seconds: 27));
        expect(timeouts, 1);
        async.elapse(const Duration(seconds: 1));
        expect(timeouts, 2);

        watchdog.stop();
      });
    });

    test('progress after timeout clears timed-out state', () {
      fakeAsync((async) {
        var timeouts = 0;
        final watchdog = VideoLoadWatchdog(
          onSlowLoading: () {},
          onInactivityTimeout: () => timeouts++,
        )..start();

        async.elapse(const Duration(seconds: 28));
        expect(watchdog.isTimedOut, isTrue);

        expect(watchdog.noteProgress(), isTrue);
        expect(watchdog.isTimedOut, isFalse);

        async.elapse(const Duration(seconds: 27));
        expect(timeouts, 1);

        watchdog.stop();
      });
    });

    test('stop cancels pending timers', () {
      fakeAsync((async) {
        var slowHints = 0;
        var timeouts = 0;
        final watchdog = VideoLoadWatchdog(
          onSlowLoading: () => slowHints++,
          onInactivityTimeout: () => timeouts++,
        )..start();

        async.elapse(const Duration(seconds: 5));
        watchdog.stop();
        async.elapse(const Duration(minutes: 1));

        expect(slowHints, 0);
        expect(timeouts, 0);
        expect(watchdog.isActive, isFalse);
      });
    });
  });

  group('VideoPlaybackErrorClassifier', () {
    test('treats audio, output and subtitle log channels as non-fatal', () {
      expect(VideoPlaybackErrorClassifier.isNonFatalLogPrefix('ad'), isTrue);
      expect(
        VideoPlaybackErrorClassifier.isNonFatalLogPrefix('ad/lavc'),
        isTrue,
      );
      expect(VideoPlaybackErrorClassifier.isNonFatalLogPrefix('ao'), isTrue);
      expect(VideoPlaybackErrorClassifier.isNonFatalLogPrefix('sub'), isTrue);
      expect(
        VideoPlaybackErrorClassifier.isNonFatalLogPrefix('ad/lavc'),
        isTrue,
      );
      expect(
        VideoPlaybackErrorClassifier.isAudioDecoderLogPrefix('ad/lavc'),
        isTrue,
      );
      expect(
        VideoPlaybackErrorClassifier.isAudioDecoderLogPrefix('ao'),
        isFalse,
      );
    });

    test('treats video, container and player log channels as fatal', () {
      expect(VideoPlaybackErrorClassifier.isNonFatalLogPrefix('vd'), isFalse);
      expect(
        VideoPlaybackErrorClassifier.isNonFatalLogPrefix('vd/lavc'),
        isFalse,
      );
      expect(
        VideoPlaybackErrorClassifier.isNonFatalLogPrefix('cplayer'),
        isFalse,
      );
      expect(
        VideoPlaybackErrorClassifier.isNonFatalLogPrefix('ffmpeg'),
        isFalse,
      );
      expect(
        VideoPlaybackErrorClassifier.isNonFatalLogPrefix('stream'),
        isFalse,
      );
      expect(VideoPlaybackErrorClassifier.isNonFatalLogPrefix(''), isFalse);
    });

    test('recognizes unsupported codec and format messages', () {
      expect(
        VideoPlaybackErrorClassifier.isUnsupportedMediaError(
          "Failed to initialize a decoder for codec 'rv40'.",
        ),
        isTrue,
      );
      expect(
        VideoPlaybackErrorClassifier.isUnsupportedMediaError(
          'Could not open codec.',
        ),
        isTrue,
      );
      expect(
        VideoPlaybackErrorClassifier.isUnsupportedMediaError(
          'Failed to recognize file format.',
        ),
        isTrue,
      );
      expect(
        VideoPlaybackErrorClassifier.isUnsupportedMediaError('HTTP error 403'),
        isFalse,
      );
    });

    test('keeps audio device warnings non-fatal', () {
      expect(
        VideoPlaybackErrorClassifier.isNonFatalAudioWarning(
          'Could not open/initialize audio device -> no sound.',
        ),
        isTrue,
      );
      expect(
        VideoPlaybackErrorClassifier.isNonFatalAudioWarning(
          "Failed to initialize a decoder for codec 'cook'.",
        ),
        isFalse,
      );
    });
  });
}
