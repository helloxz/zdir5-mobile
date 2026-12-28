import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zdir5_mobile/core/theme/cloud_air_theme.dart';
import 'package:zdir5_mobile/features/preview/presentation/widgets/audio_playlist_list.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';

List<FileEntry> _tracks(int count) => [
  for (var i = 0; i < count; i++)
    FileEntry(
      name: 'track-${i + 1}.mp3',
      path: 'music/track-${i + 1}.mp3',
      isDir: false,
      size: 1024 * (i + 1),
      modifiedAt: DateTime(2026),
      modifiedAtRaw: '2026-01-01T00:00:00Z',
    ),
];

Widget _harness({
  required List<FileEntry> tracks,
  required int currentIndex,
  ValueChanged<int>? onTap,
  double height = 320,
}) {
  return MaterialApp(
    theme: CloudAirTheme.light(),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          height: height,
          child: AudioPlaylistList(
            tracks: tracks,
            currentIndex: currentIndex,
            onTrackTap: onTap ?? (_) {},
          ),
        ),
      ),
    ),
  );
}

double _listOffset(WidgetTester tester) {
  final listView = tester.widget<ListView>(find.byType(ListView));
  return listView.controller!.offset;
}

Rect _tileRect(WidgetTester tester, String name) {
  return tester.getRect(
    find.ancestor(of: find.text(name), matching: find.byType(ListTile)),
  );
}

void main() {
  testWidgets('centers the active track when the playlist is opened', (
    tester,
  ) async {
    final tracks = _tracks(30);

    await tester.pumpWidget(_harness(tracks: tracks, currentIndex: 14));
    await tester.pump();

    // Row extent 64, viewport 320: center item index 14 (15th track).
    final expectedOffset = 14 * 64.0 + 32.0 - 160.0;
    expect(_listOffset(tester), closeTo(expectedOffset, 0.01));

    final listRect = tester.getRect(find.byType(ListView));
    final activeTile = _tileRect(tester, 'track-15.mp3');
    expect(activeTile.center.dy, closeTo(listRect.center.dy, 1.0));
    expect(find.text('track-1.mp3'), findsNothing);
  });

  testWidgets('clamps scroll position near the start and end of the list', (
    tester,
  ) async {
    final tracks = _tracks(30);

    await tester.pumpWidget(_harness(tracks: tracks, currentIndex: 0));
    await tester.pump();
    expect(_listOffset(tester), 0);
    expect(find.text('track-1.mp3'), findsOneWidget);

    await tester.pumpWidget(_harness(tracks: tracks, currentIndex: 29));
    await tester.pumpAndSettle();
    expect(_listOffset(tester), closeTo(30 * 64.0 - 320.0, 0.01));
    expect(find.text('track-30.mp3'), findsOneWidget);
  });

  testWidgets('follows the active track when playback advances off-screen', (
    tester,
  ) async {
    final tracks = _tracks(30);

    await tester.pumpWidget(_harness(tracks: tracks, currentIndex: 0));
    await tester.pump();
    expect(_listOffset(tester), 0);

    await tester.pumpWidget(_harness(tracks: tracks, currentIndex: 20));
    await tester.pumpAndSettle();

    expect(_listOffset(tester), closeTo(20 * 64.0 + 32.0 - 160.0, 0.01));
    final listRect = tester.getRect(find.byType(ListView));
    final activeTile = _tileRect(tester, 'track-21.mp3');
    expect(activeTile.center.dy, closeTo(listRect.center.dy, 1.0));
  });

  testWidgets('keeps position when the new active track is already visible', (
    tester,
  ) async {
    final tracks = _tracks(30);

    await tester.pumpWidget(_harness(tracks: tracks, currentIndex: 0));
    await tester.pump();

    await tester.pumpWidget(_harness(tracks: tracks, currentIndex: 2));
    await tester.pumpAndSettle();
    expect(_listOffset(tester), 0);
  });

  testWidgets('invokes onTrackTap with the tapped row index', (tester) async {
    final tracks = _tracks(30);
    int? tapped;

    await tester.pumpWidget(
      _harness(
        tracks: tracks,
        currentIndex: 14,
        onTap: (index) => tapped = index,
      ),
    );
    await tester.pump();

    await tester.tap(find.text('track-16.mp3'));
    await tester.pump();
    expect(tapped, 15);
  });
}
