import 'dart:convert';
import 'dart:io' show gzip;

/// How one dataset of the Firebase copy ("mirror") is packed in the Realtime Database.
///
/// The admin app writes it, the user app reads it, so both apps carry the same copy of this file.
/// A node looks like `{ v: 1, n: <row count>, at: <ms>, gz: "<base64 of gzipped JSON>" }`. The rows
/// are the raw Supabase rows (snake_case, exactly what the REST API returned), so the user app
/// parses them with the code it already has. They travel as ONE string because Realtime Database
/// keys may not hold `. $ # [ ] /` and a row can; gzip keeps a long catalogue small and quick.
class MirrorCodec {
  MirrorCodec._();

  /// Bump when the packing changes in a way an older app cannot read (it then ignores the copy).
  static const int version = 1;

  /// The node to write for [rows], stamped with [nowMs].
  static Map<String, Object?> encode(List<Object?> rows, {required int nowMs}) {
    final json = jsonEncode(rows);
    return {
      'v': version,
      'n': rows.length,
      'at': nowMs,
      'gz': base64Encode(gzip.encode(utf8.encode(json))),
    };
  }

  /// The rows in [node] (what Realtime Database returned), or null when it is empty, from a newer
  /// format, or damaged. Never throws.
  static List<Object?>? decode(Object? node) {
    try {
      if (node is! Map) return null;
      final v = node['v'];
      if (v is num && v > version) return null;
      final gz = node['gz'];
      final plain = node['json'];
      final String text;
      if (gz is String && gz.isNotEmpty) {
        text = utf8.decode(gzip.decode(base64Decode(gz)));
      } else if (plain is String && plain.isNotEmpty) {
        text = plain;
      } else {
        return null;
      }
      final rows = jsonDecode(text);
      return rows is List ? List<Object?>.from(rows) : null;
    } catch (_) {
      return null;
    }
  }

  /// When the copy was written (ms since epoch), 0 when unknown.
  static int stamp(Object? node) {
    if (node is Map && node['at'] is num) return (node['at'] as num).toInt();
    return 0;
  }
}
