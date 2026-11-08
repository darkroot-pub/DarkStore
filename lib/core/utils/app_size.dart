/// Parses and formats the app size a developer submits.
///
/// Accepts what people actually type: `18`, `18.5`, `18,5`, `18 MB`, `850kb`,
/// `1.2 GB`, `18 MiB`. A bare number means MB. The stored label is always
/// clean ("18.5 MB", "850 KB", "1.2 GB"), which is what the store shows.
class AppSize {
  /// Size in megabytes.
  final double mb;

  /// Clean display text, e.g. "18.5 MB".
  final String label;

  const AppSize(this.mb, this.label);

  /// Smaller than any real APK (about 20 KB).
  static const minMb = 0.02;

  /// Android's 4 GB file ceiling.
  static const maxMb = 4096.0;

  static final _re = RegExp(
      r'^(\d+(?:[.,]\d+)?)\s*(kib|kb|k|mib|mb|m|gib|gb|g|bytes|byte|b)?$',
      caseSensitive: false);

  /// Null when [raw] is empty, not a size, or outside [minMb]..[maxMb].
  static AppSize? parse(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    final m = _re.firstMatch(t);
    if (m == null) return null;
    final n = double.tryParse(m.group(1)!.replaceAll(',', '.'));
    if (n == null || n <= 0) return null;
    final unit = (m.group(2) ?? 'mb').toLowerCase();
    final double mb;
    switch (unit) {
      case 'kib':
      case 'kb':
      case 'k':
        mb = n / 1024;
      case 'gib':
      case 'gb':
      case 'g':
        mb = n * 1024;
      case 'bytes':
      case 'byte':
      case 'b':
        mb = n / (1024 * 1024);
      default:
        mb = n;
    }
    if (mb < minMb || mb > maxMb) return null;
    return AppSize(mb, _label(mb));
  }

  /// Exact byte count (e.g. a Content-Length header) -> "18.5 MB".
  static String fromBytes(int bytes) => _label(bytes / (1024 * 1024));

  /// Why [raw] was rejected, in words a developer can act on; null if valid.
  static String? problem(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return 'Enter the app size, for example 18.5 MB.';
    final p = parse(t);
    if (p != null) return null;
    final m = _re.firstMatch(t);
    if (m == null) return 'Size looks wrong. Use a number with MB, KB or GB, for example 18.5 MB.';
    return 'That size is out of range. An APK is between 20 KB and 4 GB.';
  }

  static String _label(double mb) {
    String trim(double v) {
      final s = v.toStringAsFixed(1);
      return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    }

    if (mb < 1) return '${(mb * 1024).round()} KB';
    if (mb >= 1024) return '${trim(mb / 1024)} GB';
    return '${trim(mb)} MB';
  }
}
