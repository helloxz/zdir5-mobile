import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/router/app_destinations.dart';
import 'package:zdir5_mobile/features/files/presentation/files_controller.dart';
import 'package:zdir5_mobile/features/preview/presentation/audio_session_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/widgets/adaptive_shell.dart';

class _FakeFilesController extends FilesController {
  @override
  FilesState build() => const FilesState();
}

class _FakeAudioSessionController extends AudioSessionController {
  @override
  AudioSessionState build() => const AudioSessionState();
}

void main() {
  testWidgets(
    'tablet landscape sidebar keeps brand title untruncated without role badge',
    (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          filesControllerProvider.overrideWith(_FakeFilesController.new),
          audioSessionControllerProvider.overrideWith(
            _FakeAudioSessionController.new,
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: AdaptiveShell(
              currentDestination: AppDestination.files,
              role: UserRole.admin,
              username: 'admin',
              serverName: 'Test Server',
              onSelectDestination: (_) {},
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Zdir5'), findsOneWidget);
      expect(find.text('Administrator'), findsNothing);

      final titleWidth = tester.getSize(find.text('Zdir5')).width;
      final titlePainter = TextPainter(
        text: const TextSpan(
          text: 'Zdir5',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      expect(titleWidth, greaterThanOrEqualTo(titlePainter.width));
    },
  );
}
