/// Human-friendly byte size and timestamp formatters used across file lists
/// and detail views.
abstract final class Formatters {
  static const List<String> _units = ['B', 'KB', 'MB', 'GB', 'TB'];

  /// Formats [bytes] into a compact binary-prefixed size string (e.g. `12.8 MB`).
  static String fileSize(int bytes) {
    if (bytes < 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    double value = bytes.toDouble();
    var unitIndex = 0;
    while (value >= 1024 && unitIndex < _units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    final decimals = value >= 100 ? 0 : (value >= 10 ? 1 : 2);
    return '${value.toStringAsFixed(decimals)} ${_units[unitIndex]}';
  }

  /// Formats [dateTime] concisely relative to [now] (`Today HH:mm`, `Yesterday HH:mm`,
  /// `MM-DD HH:mm`, or `YYYY-MM-DD`).
  static String relativeDateTime(
    DateTime dateTime, {
    required bool isZh,
    DateTime? now,
  }) {
    final local = dateTime.toLocal();
    final ref = (now ?? DateTime.now()).toLocal();
    final today = DateTime(ref.year, ref.month, ref.day);
    final targetDay = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(targetDay).inDays;
    final hhmm = '${_pad2(local.hour)}:${_pad2(local.minute)}';

    if (diffDays == 0) {
      return isZh ? '今天 $hhmm' : 'Today $hhmm';
    }
    if (diffDays == 1) {
      return isZh ? '昨天 $hhmm' : 'Yesterday $hhmm';
    }
    if (local.year == ref.year) {
      return '${_pad2(local.month)}-${_pad2(local.day)} $hhmm';
    }
    return '${local.year}-${_pad2(local.month)}-${_pad2(local.day)}';
  }

  /// Formats [dateTime] as `YYYY-MM-DD HH:mm` for labels whose precision is
  /// limited to minutes, such as share link expiration times.
  static String minuteDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${local.year}-${_pad2(local.month)}-${_pad2(local.day)} '
        '${_pad2(local.hour)}:${_pad2(local.minute)}';
  }

  /// Formats [dateTime] as `YYYY-MM-DD HH:mm:ss` for file detail panels.
  static String fullDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    return '${local.year}-${_pad2(local.month)}-${_pad2(local.day)} '
        '${_pad2(local.hour)}:${_pad2(local.minute)}:${_pad2(local.second)}';
  }

  static String _pad2(int value) => value < 10 ? '0$value' : '$value';
}
