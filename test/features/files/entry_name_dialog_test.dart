import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/l10n/generated/app_localizations.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/features/files/presentation/widgets/file_operation_dialogs.dart';

void main() {
  testWidgets('showEntryNameDialog cancels cleanly without dispose assertion',
      (tester) async {
    String? dialogResult = 'sentinel';

    await tester.pumpWidget(
      MaterialApp(
        theme: CloudAirTheme.light(),
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                dialogResult = await showEntryNameDialog(
                  context: context,
                  title: '重命名',
                  hint: '请输入新名称',
                  confirmLabel: '保存',
                  initialValue: 'archive.tar.gz',
                  selectBaseName: true,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.text('取消'));
    // Pump frame-by-frame across the exit animation to catch premature disposal.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(dialogResult, isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
