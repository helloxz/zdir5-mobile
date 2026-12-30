import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:dio/dio.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/errors/api_exception.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/network/zdir_api_client.dart';
import 'package:zdir5_mobile/core/providers/app_providers.dart';
import 'package:zdir5_mobile/core/storage/secure_storage_service.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/features/preview/data/preview_repository.dart';
import 'package:zdir5_mobile/features/preview/presentation/preview_launcher.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';

class _EmptySecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}

class _GatedPreviewRepository extends PreviewRepository {
  _GatedPreviewRepository({required this.gate})
      : super(
          clientFactory: ZdirApiClientFactory(
            SecureStorageService(_EmptySecureStore()),
          ),
          secureStorage: SecureStorageService(_EmptySecureStore()),
        );

  final Completer<void> gate;
  CancelToken? lastCancelToken;

  @override
  Future<File> downloadToTempFile({
    required Server server,
    required int storageId,
    required FileEntry entry,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
    int? maxBytes,
  }) async {
    lastCancelToken = cancelToken;
    if (cancelToken != null) {
      await Future.any<void>([
        gate.future,
        cancelToken.whenCancel.then((_) {}),
      ]);
    } else {
      await gate.future;
    }
    if (cancelToken?.isCancelled ?? false) {
      throw const ApiException(errorKey: 'ui.errors.aborted');
    }
    throw const ApiException(errorKey: 'ui.errors.network');
  }
}

void main() {
  testWidgets(
    'PreviewLauncher.downloadAndDispatch cancels on system back without popping root page',
    (tester) async {
      final gate = Completer<void>();
      final repo = _GatedPreviewRepository(gate: gate);
      final server = Server(
        id: 1,
        name: 'NAS',
        baseUrl: 'https://nas.example.com',
        createdAt: DateTime(2026, 12, 29),
      );
      final entry = FileEntry(
        name: 'slides.pptx',
        path: 'docs/slides.pptx',
        isDir: false,
        size: 1024 * 1024,
        modifiedAt: DateTime(2026, 12, 29),
        modifiedAtRaw: '2026-12-29T00:00:00Z',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            previewRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: CloudAirTheme.light(),
            locale: const Locale('en'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => Center(
                  child: FilledButton(
                    onPressed: () {
                      PreviewLauncher.downloadAndDispatch(
                        context: context,
                        ref: ref,
                        server: server,
                        storageId: 1,
                        entry: entry,
                        share: false,
                      );
                    },
                    child: const Text('OPEN_DOC'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OPEN_DOC'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(repo.lastCancelToken?.isCancelled, isFalse);

      // Simulate Android system back button while download dialog is open.
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.lastCancelToken?.isCancelled, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
      // Root host screen must remain mounted and intact.
      expect(find.text('OPEN_DOC'), findsOneWidget);
    },
  );
}
