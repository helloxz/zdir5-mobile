import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/router/app_destinations.dart';
import 'package:zdir5_mobile/features/files/presentation/files_controller.dart';
import 'package:zdir5_mobile/features/preview/presentation/audio_session_controller.dart';
import 'package:zdir5_mobile/shared/models/auth_models.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/widgets/adaptive_shell.dart';

class _FakeFilesController extends FilesController {
  @override
  FilesState build() => const FilesState();

  void setPath(String path) {
    state = state.copyWith(currentPath: path);
  }

  @override
  Future<bool> goUp() async {
    final segments = state.breadcrumbs;
    final parent = segments.length <= 1
        ? ''
        : segments.sublist(0, segments.length - 1).join('/');
    state = state.copyWith(currentPath: parent);
    return true;
  }

  @override
  void enterSelectionMode([FileEntry? initial]) {
    state = state.copyWith(selectionMode: true);
  }

  @override
  void exitSelectionMode() {
    state = state.copyWith(selectionMode: false, selectedPaths: const {});
  }

  void beginOperation(FileOperationKind kind) {
    state = state.copyWith(operating: true, activeOperation: kind);
  }

  void endOperation() {
    state = state.copyWith(operating: false, clearActiveOperation: true);
  }
}

class _FakeAudioSessionController extends AudioSessionController {
  @override
  AudioSessionState build() => const AudioSessionState();
}

void main() {
  testWidgets(
    'system back at shell root navigates up and exits selection before popping',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          filesControllerProvider.overrideWith(_FakeFilesController.new),
          audioSessionControllerProvider.overrideWith(
            _FakeAudioSessionController.new,
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        initialLocation: AppDestination.files.routePath,
        routes: [
          ShellRoute(
            builder: (context, state, child) => AdaptiveShell(
              currentDestination: AppDestination.fromPath(
                state.matchedLocation,
              ),
              role: UserRole.admin,
              username: 'admin',
              serverName: 'Test Server',
              onSelectDestination: (_) {},
              child: child,
            ),
            routes: [
              GoRoute(
                path: AppDestination.files.routePath,
                pageBuilder: (_, _) => const NoTransitionPage(
                  child: SizedBox.shrink(),
                ),
              ),
              GoRoute(
                path: AppDestination.transfers.routePath,
                pageBuilder: (_, _) => const NoTransitionPage(
                  child: SizedBox.shrink(),
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final controller =
          container.read(filesControllerProvider.notifier)
              as _FakeFilesController;
      controller.setPath('docs/2026');
      await tester.pump();

      // System back inside a subdirectory navigates to the parent folder.
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      expect(container.read(filesControllerProvider).currentPath, 'docs');

      // System back exits multi-select mode before navigating.
      controller.enterSelectionMode();
      await tester.pump();
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      expect(container.read(filesControllerProvider).selectionMode, isFalse);

      // Files root keeps the platform default exit behavior.
      controller.setPath('');
      await tester.pump();
      expect(await tester.binding.handlePopRoute(), isFalse);

      // Back on another tab is not intercepted by the files controller.
      controller.setPath('docs');
      router.go(AppDestination.transfers.routePath);
      await tester.pumpAndSettle();
      expect(await tester.binding.handlePopRoute(), isFalse);
    },
  );

  testWidgets(
    'operation overlay blocks interaction and system back until finished',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          filesControllerProvider.overrideWith(_FakeFilesController.new),
          audioSessionControllerProvider.overrideWith(
            _FakeAudioSessionController.new,
          ),
        ],
      );
      addTearDown(container.dispose);

      var tapped = false;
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
              child: Center(
                child: FilledButton(
                  onPressed: () => tapped = true,
                  child: const Text('Underlying action'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final controller =
          container.read(filesControllerProvider.notifier)
              as _FakeFilesController;
      controller.beginOperation(FileOperationKind.rename);
      await tester.pump();

      expect(find.text('Renaming...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.text('Underlying action'), warnIfMissed: false);
      expect(tapped, isFalse);
      expect(await tester.binding.handlePopRoute(), isTrue);
      expect(
        container.read(filesControllerProvider).activeOperation,
        FileOperationKind.rename,
      );

      controller.endOperation();
      await tester.pumpAndSettle();
      expect(find.text('Renaming...'), findsNothing);

      await tester.tap(find.text('Underlying action'));
      expect(tapped, isTrue);
    },
  );
}
