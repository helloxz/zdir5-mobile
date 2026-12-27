import 'package:flutter_test/flutter_test.dart';
import 'package:zdir5_mobile/shared/models/file_models.dart';
import 'package:zdir5_mobile/shared/models/storage_models.dart';
import 'package:zdir5_mobile/shared/utils/formatters.dart';

void main() {
  group('StorageInfo & StorageCapabilities', () {
    test('parses backend JSON fields accurately', () {
      final info = StorageInfo.fromJson({
        'id': 2,
        'name': 'Local Disk',
        'type': 'local',
        'enabled': true,
        'is_default': true,
        'sort_order': 1,
        'base_url': '',
        'capabilities': {
          'list': true,
          'read': true,
          'download': true,
          'preview': true,
          'upload': true,
          'chunked_upload': true,
          'direct_upload': false,
          'search': true,
          'share': true,
          'public': true,
          'trash': true,
        },
      });

      expect(info.id, 2);
      expect(info.isDefault, isTrue);
      expect(info.capabilities.search, isTrue);
      expect(info.capabilities.directUpload, isFalse);
      expect(info.capabilities.trash, isTrue);
    });
  });

  group('FileEntry & FileEntryList', () {
    test('detects thumbnail support and parent paths', () {
      final img = FileEntry.fromJson({
        'name': 'sunset.WEBP',
        'path': 'photos/2026/sunset.WEBP',
        'is_dir': false,
        'size': 204800,
        'modified_at': '2026-12-26T08:00:00Z',
      });
      final pdf = FileEntry.fromJson({
        'name': 'manual.pdf',
        'path': 'manual.pdf',
        'is_dir': false,
        'size': 1024,
        'modified_at': '2026-12-26T08:00:00Z',
      });
      final dir = FileEntry.fromJson({
        'name': 'photos',
        'path': 'photos',
        'is_dir': true,
        'size': 0,
        'modified_at': '2026-12-26T08:00:00Z',
      });

      expect(img.supportsThumbnail, isTrue);
      expect(img.parentPath, 'photos/2026');
      expect(pdf.supportsThumbnail, isFalse);
      expect(pdf.parentPath, '');
      expect(dir.supportsThumbnail, isFalse);
    });

    test('parses cursor pagination hasMore flag', () {
      final withMore = FileEntryList.fromJson({
        'entries': [],
        'total': 120,
        'next_cursor': 'abc123',
      });
      final lastPage = FileEntryList.fromJson({
        'entries': [],
        'total': 120,
        'next_cursor': null,
      });

      expect(withMore.hasMore, isTrue);
      expect(lastPage.hasMore, isFalse);
    });
  });

  group('Formatters', () {
    test('formats binary byte sizes cleanly', () {
      expect(Formatters.fileSize(0), '0 B');
      expect(Formatters.fileSize(512), '512 B');
      expect(Formatters.fileSize(2048), '2.00 KB');
      expect(Formatters.fileSize(13421772), '12.8 MB');
      expect(Formatters.fileSize(1610612736), '1.50 GB');
    });

    test('formats relative dates in Chinese and English', () {
      final now = DateTime(2026, 12, 26, 14, 30);
      final today = DateTime(2026, 12, 26, 9, 5);
      final yesterday = DateTime(2026, 12, 25, 21, 15);
      final olderYear = DateTime(2025, 3, 4, 10, 0);

      expect(
        Formatters.relativeDateTime(today, isZh: true, now: now),
        '今天 09:05',
      );
      expect(
        Formatters.relativeDateTime(yesterday, isZh: false, now: now),
        'Yesterday 21:15',
      );
      expect(
        Formatters.relativeDateTime(olderYear, isZh: true, now: now),
        '2025-03-04',
      );
    });

    test('formats minute-precision timestamps without seconds', () {
      final value = DateTime(2027, 1, 1, 9, 48, 37);

      expect(Formatters.minuteDateTime(value), '2027-01-01 09:48');
      expect(Formatters.fullDateTime(value), '2027-01-01 09:48:37');
    });
  });
}
