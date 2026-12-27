import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/features/preview/domain/image_preview_limits.dart';

Future<void> _writePng(File target, {required int width, required int height}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFF0000),
  );
  final image = await recorder.endRecording().toImage(width, height);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await target.writeAsBytes(data!.buffer.asUint8List());
  } finally {
    image.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ImagePreviewLimits source size', () {
    test('rejects only sizes above the 20 MiB cap', () {
      expect(ImagePreviewLimits.maxSourceBytes, 20 * 1024 * 1024);
      expect(ImagePreviewLimits.exceedsSourceSize(0), isFalse);
      expect(
        ImagePreviewLimits.exceedsSourceSize(ImagePreviewLimits.maxSourceBytes),
        isFalse,
      );
      expect(
        ImagePreviewLimits.exceedsSourceSize(
          ImagePreviewLimits.maxSourceBytes + 1,
        ),
        isTrue,
      );
    });
  });

  group('ImagePreviewLimits pixel dimensions', () {
    test('enforces single-side 12000 px and 32 MP budget', () {
      expect(ImagePreviewLimits.exceedsDimensions(4000, 3000), isFalse);
      expect(ImagePreviewLimits.exceedsDimensions(12000, 2000), isFalse);
      expect(ImagePreviewLimits.exceedsDimensions(8000, 4000), isFalse);
      // Single side over the limit even though total pixels stay low.
      expect(ImagePreviewLimits.exceedsDimensions(12001, 100), isTrue);
      expect(ImagePreviewLimits.exceedsDimensions(100, 12001), isTrue);
      // Total pixels over 32 MP even though each side is under 12000.
      expect(ImagePreviewLimits.exceedsDimensions(8000, 4001), isTrue);
      expect(ImagePreviewLimits.exceedsDimensions(6000, 6000), isTrue);
      // Zero / negative dimensions are invalid and must be rejected.
      expect(ImagePreviewLimits.exceedsDimensions(0, 100), isTrue);
      expect(ImagePreviewLimits.exceedsDimensions(100, -1), isTrue);
    });

    test('computes bounded decode targets with aspect ratio preserved', () {
      final small = ImagePreviewLimits.decodeTarget(4000, 3000);
      expect(small.cacheWidth, isNull);
      expect(small.cacheHeight, isNull);

      final exact = ImagePreviewLimits.decodeTarget(4096, 4096);
      expect(exact.cacheWidth, isNull);
      expect(exact.cacheHeight, isNull);

      final landscape = ImagePreviewLimits.decodeTarget(6000, 4000);
      expect(landscape.cacheWidth, ImagePreviewLimits.maxDecodeDimension);
      expect(landscape.cacheHeight, isNull);

      final portrait = ImagePreviewLimits.decodeTarget(4000, 6000);
      expect(portrait.cacheWidth, isNull);
      expect(portrait.cacheHeight, ImagePreviewLimits.maxDecodeDimension);

      final square = ImagePreviewLimits.decodeTarget(5000, 5000);
      expect(square.cacheWidth, ImagePreviewLimits.maxDecodeDimension);
      expect(square.cacheHeight, isNull);

      final invalid = ImagePreviewLimits.decodeTarget(0, 0);
      expect(invalid.cacheWidth, isNull);
      expect(invalid.cacheHeight, isNull);
    });
  });

  group('ImagePreviewLimits.probeDimensions', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('zdir5_image_probe_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('reads dimensions from the image header without full decoding',
        () async {
      final file = File('${tempDir.path}/sample.png');
      await _writePng(file, width: 3, height: 2);

      final size = await ImagePreviewLimits.probeDimensions(file);

      expect(size, isNotNull);
      expect(size!.width, 3);
      expect(size.height, 2);
    });

    test('returns null for corrupt or missing files', () async {
      final corrupt = File('${tempDir.path}/broken.png');
      await corrupt.writeAsBytes(const [1, 2, 3, 4, 5]);

      expect(await ImagePreviewLimits.probeDimensions(corrupt), isNull);
      expect(
        await ImagePreviewLimits.probeDimensions(
          File('${tempDir.path}/missing.png'),
        ),
        isNull,
      );
    });
  });
}
