import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Pick photos from the phone and upload them; returns public https URLs.
/// 1) ImgBB (same host as the store apps) when the build has IMGBB_API_KEY (`--dart-define`, GitHub secret).
/// 2) Firebase Storage as a fallback (needs your Storage rules to allow signed-in uploads).
class Uploader {
  static const _key = String.fromEnvironment('IMGBB_API_KEY');
  static const _bucket = 'gs://dark-store-6836d.firebasestorage.app';
  static const maxBytes = 12 * 1024 * 1024;
  static final _picker = ImagePicker();

  static Future<XFile?> one() => _picker.pickImage(source: ImageSource.gallery, maxWidth: 2000, maxHeight: 2000, imageQuality: 88);

  static Future<List<XFile>> many({int limit = 8}) async {
    final l = await _picker.pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 88);
    return l.length > limit ? l.sublist(0, limit) : l;
  }

  /// [onProgress] gets 0.0..1.0 as the bytes leave the phone (1.0 = waiting for the server).
  static Future<String> upload(XFile f, {String folder = 'admin', void Function(double)? onProgress}) async {
    onProgress?.call(0);
    final bytes = await f.readAsBytes();
    if (bytes.length > maxBytes) throw 'Image is too large (max 12 MB).';
    String? err;
    if (_key.isNotEmpty) {
      try {
        return await _imgbb(bytes, f.name, onProgress).timeout(const Duration(seconds: 90));
      } catch (e) {
        err = '$e';
        onProgress?.call(0);
      }
    }
    try {
      final ref = FirebaseStorage.instanceFor(bucket: _bucket).ref('$folder/${DateTime.now().millisecondsSinceEpoch}_${_safe(f.name)}');
      final task = ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      final sub = task.snapshotEvents.listen((e) {
        if (e.totalBytes > 0) onProgress?.call(e.bytesTransferred / e.totalBytes);
      });
      try {
        await task;
      } finally {
        await sub.cancel();
      }
      onProgress?.call(1);
      return await ref.getDownloadURL();
    } catch (e) {
      debugPrint('storage upload: $e');
      throw 'Upload failed${_key.isEmpty ? ' (no IMGBB_API_KEY in this build, and Firebase Storage refused)' : ''}. ${err ?? e}';
    }
  }

  /// Multipart upload written in chunks so the percentage follows the bytes really sent.
  static Future<String> _imgbb(Uint8List bytes, String name, void Function(double)? onProgress) async {
    final boundary = '----darkadmin${DateTime.now().microsecondsSinceEpoch}';
    final head = utf8.encode('--$boundary\r\nContent-Disposition: form-data; name="image"; filename="${_safe(name)}"\r\nContent-Type: application/octet-stream\r\n\r\n');
    final tail = utf8.encode('\r\n--$boundary--\r\n');
    final total = head.length + bytes.length + tail.length;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.postUrl(Uri.parse('https://api.imgbb.com/1/upload?key=$_key'));
      req.headers.set(HttpHeaders.contentTypeHeader, 'multipart/form-data; boundary=$boundary');
      req.contentLength = total;
      req.add(head);
      var sent = head.length;
      const chunk = 24 * 1024;
      for (var i = 0; i < bytes.length; i += chunk) {
        final end = i + chunk < bytes.length ? i + chunk : bytes.length;
        req.add(Uint8List.sublistView(bytes, i, end));
        await req.flush();
        sent += end - i;
        onProgress?.call(sent / total);
      }
      req.add(tail);
      final res = await req.close();
      onProgress?.call(1);
      final body = await res.transform(utf8.decoder).join();
      Map<String, dynamic> j = {};
      try {
        j = jsonDecode(body) as Map<String, dynamic>;
      } catch (_) {}
      final u = '${j['data']?['url'] ?? j['data']?['display_url'] ?? ''}';
      if (res.statusCode == 200 && u.startsWith('http')) return u.replaceFirst('http://', 'https://');
      throw 'ImgBB: ${j['error']?['message'] ?? res.statusCode}';
    } finally {
      client.close(force: true);
    }
  }

  static String _safe(String n) => n.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
}

/// A small ring with the upload percentage inside; "…" once only the server's answer is awaited.
class UpRing extends StatelessWidget {
  final double? value;
  final double size;
  const UpRing(this.value, {super.key, this.size = 28});

  @override
  Widget build(BuildContext context) {
    final v = value;
    final waiting = v == null || v >= 1;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        CircularProgressIndicator(strokeWidth: 2.4, value: waiting ? null : v),
        if (!waiting) Text('${(v * 100).floor()}', style: TextStyle(fontSize: size * .34, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

/// Whole-percent throttle so a fast upload does not rebuild a sheet hundreds of times.
class PctGate {
  int _last = -1;
  bool pass(double f) {
    final p = (f * 100).floor();
    if (p == _last) return false;
    _last = p;
    return true;
  }

  void reset() => _last = -1;
}
