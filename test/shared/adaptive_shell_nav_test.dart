import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/router/app_destinations.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_tokens.dart';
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
    'phone floating nav uses filled icon and brand highlight without tab background fill',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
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

      // Selected tab renders filled icon in brand color; unselected tabs stay outlined.
      final selectedIcon = tester.widget<Icon>(
        find.byIcon(CupertinoIcons.folder_fill),
      );
      expect(selectedIcon.color, CloudAirTokens.light.brand);
      expect(find.byIcon(CupertinoIcons.folder), findsNothing);

      final unselectedIcon = tester.widget<Icon>(
        find.byIcon(CupertinoIcons.gear_alt),
      );
      expect(unselectedIcon.color, CloudAirTokens.light.inkSecondary);
      expect(find.byIcon(CupertinoIcons.gear_alt_fill), findsNothing);

      // No floating tab item should render a brandSoft background pill.
      final softBgContainers = find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).color ==
                CloudAirTokens.light.brandSoft,
      );
      expect(softBgContainers, findsNothing);

      final softBgAnimatedContainers = find.byWidgetPredicate(
        (widget) =>
            widget is AnimatedContainer &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).color ==
                CloudAirTokens.light.brandSoft,
      );
      expect(softBgAnimatedContainers, findsNothing);

      // No InkWell splash/overlay flash should exist on phone floating tabs.
      expect(find.byType(InkWell), findsNothing);
    },
  );

  testWidgets(
    'phone floating nav swaps unlocked vault icon between filled and outline states',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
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

      Widget buildShell(AppDestination current) {
        return UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: AdaptiveShell(
              currentDestination: current,
              role: UserRole.admin,
              username: 'admin',
              serverName: 'Test Server',
              vaultUnlocked: true,
              onSelectDestination: (_) {},
              child: const SizedBox.shrink(),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildShell(AppDestination.vault));
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.checkmark_shield_fill), findsOneWidget);

      await tester.pumpWidget(buildShell(AppDestination.settings));
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.checkmark_shield), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.gear_alt_fill), findsOneWidget);
    },
  );
}
