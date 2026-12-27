import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/database/app_database.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/features/preview/domain/image_preview_limits.dart';
import 'package:zdir5_mobile/features/preview/presentation/image_gallery_page.dart';
import 'package:zdir5_mobile/features/preview/presentation/widgets/image_preview_blocked_view.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';

Widget _app(Widget home, {Locale locale = const Locale('zh')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
}

FileEntry _entry(String name, {required int size}) => FileEntry(
      name: name,
      path: name,
      isDir: false,
      size: size,
      modifiedAt: DateTime(2026, 12, 27),
      modifiedAtRaw: '2026-12-27T00:00:00Z',
    );

void main() {
  final server = Server(
    id: 1,
    name: 'NAS',
    baseUrl: 'http://192.168.1.10:8060',
    createdAt: DateTime(2026, 12, 27),
  );

  testWidgets('gallery shows size-limit placeholder without decoding',
      (tester) async {
    final oversized = _entry(
      'huge.png',
      size: ImagePreviewLimits.maxSourceBytes + 1,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: _app(
          ImageGalleryPage(
            server: server,
            storageId: 1,
            images: [oversized],
            initialIndex: 0,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('图片超过 20 MiB 预览上限'), findsOneWidget);
    expect(
      find.text('无法在应用内预览。可返回文件列表，用其他应用打开或分享。'),
      findsOneWidget,
    );
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('blocked view formats pixel dimensions and vault hint',
      (tester) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ImagePreviewBlockedView(
            reason: const ImageDimensionsTooLarge(
              width: 13000,
              height: 9000,
            ),
            onTapCanvas: () {},
            isVault: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('图片尺寸过大（13000 × 9000）'), findsOneWidget);
    expect(find.text('无法在应用内预览该保险库图片。'), findsOneWidget);
  });

  testWidgets('blocked view renders English copy', (tester) async {
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ImagePreviewBlockedView(
            reason: const ImageSourceTooLarge(),
            onTapCanvas: () {},
          ),
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pump();

    expect(
      find.text('Image exceeds the 20 MiB preview limit'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Preview is unavailable in the app. Return to the file list to open it with another app or share it.',
      ),
      findsOneWidget,
    );
  });
}
