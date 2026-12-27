import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_tokens.dart';
import 'package:zdir5_mobile/shared/widgets/cloud_air_error_state.dart';

Widget _app(Widget child, {Brightness brightness = Brightness.light}) {
  return MaterialApp(
    theme: brightness == Brightness.dark
        ? CloudAirTheme.dark()
        : CloudAirTheme.light(),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('renders borderless error state and invokes retry callback', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      _app(
        CloudAirErrorState(
          title: '加载目录失败',
          message: '连接服务器超时，请检查地址与网络状态。',
          retryLabel: '重试',
          onRetry: () => retries++,
        ),
      ),
    );

    expect(find.text('加载目录失败'), findsOneWidget);
    expect(find.text('连接服务器超时，请检查地址与网络状态。'), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
    expect(find.byType(Card), findsNothing);

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('title is optional for compact inline errors', (tester) async {
    await tester.pumpWidget(
      _app(
        CloudAirErrorState(
          message: '网络连接失败',
          retryLabel: 'Retry',
          onRetry: () {},
        ),
      ),
    );

    expect(find.text('网络连接失败'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('retry action uses compact tonal styling', (tester) async {
    await tester.pumpWidget(
      _app(
        CloudAirErrorState(message: '网络连接失败', retryLabel: '重试', onRetry: () {}),
      ),
    );

    const tokens = CloudAirTokens.light;
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    final style = button.style!;
    const states = <WidgetState>{};

    expect(style.backgroundColor?.resolve(states), tokens.brandSoft);
    expect(style.foregroundColor?.resolve(states), tokens.brandText);
    expect(style.minimumSize?.resolve(states), const Size(0, 42));
    expect(style.textStyle?.resolve(states)?.fontSize, 14);
    expect(style.textStyle?.resolve(states)?.fontWeight, FontWeight.w600);
    expect(find.byIcon(LucideIcons.rotateCw), findsOneWidget);
  });

  testWidgets('dark mode uses a stronger danger tint on the badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        CloudAirErrorState(message: '网络连接失败', retryLabel: '重试', onRetry: () {}),
        brightness: Brightness.dark,
      ),
    );

    final badge = tester.widget<Container>(
      find.ancestor(
        of: find.byIcon(LucideIcons.circleAlert),
        matching: find.byType(Container),
      ),
    );
    final decoration = badge.decoration! as BoxDecoration;
    expect(
      decoration.color,
      CloudAirTokens.dark.danger.withValues(alpha: 0.16),
    );
  });

  testWidgets('scrollable variant keeps pull-to-refresh working', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      _app(
        RefreshIndicator(
          onRefresh: () async => refreshes++,
          child: CloudAirErrorState(
            scrollable: true,
            message: '网络连接失败',
            retryLabel: '重试',
            onRetry: () {},
          ),
        ),
      ),
    );

    await tester.fling(find.text('网络连接失败'), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(refreshes, 1);
  });
}
