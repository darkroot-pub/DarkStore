import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

/// Picks an image and uploads it, returning a public https URL.
///
/// 1. **ImgBB** first – the same host the Kotlin DarkStore uses, so links look
///    identical in both apps. Needs the key at build time:
///    `--dart-define=IMGBB_API_KEY=xxxx` (GitHub secret `IMGBB_API_KEY`).
/// 2. **Firebase Storage** as a fallback, with the bucket spelled out
///    (the default-bucket lookup is what produced "object not found").
class ImageUploadException implements Exception {
  final String message;
  const ImageUploadException(this.message);
  @override
  String toString() => message;
}

class ImageUploadService {
  ImageUploadService._();
  static final instance = ImageUploadService._();

  static const int maxBytes = 12 * 1024 * 1024;
  static const String _imgbbKey = String.fromEnvironment('IMGBB_API_KEY');
  static const String _bucket = 'gs://dark-store-6836d.firebasestorage.app';
  final ImagePicker _picker = ImagePicker();

  /// Opens the gallery. Returns null when the user cancels.
  Future<XFile?> pickImage() {
    return _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
  }

  Future<String> upload(XFile file, {String folder = 'submissions'}) async {
    final Uint8List bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) {
      throw const ImageUploadException(
          'This image is too large (max 12 MB). Please pick a smaller one.');
    }
    String? lastError;

    if (_imgbbKey.isNotEmpty) {
      try {
        return await _uploadImgbb(bytes, file.name);
      } catch (e) {
        lastError = '$e';
        debugPrint('ImgBB upload failed: $e');
      }
    }

    try {
      return await _uploadFirebase(bytes, file.name, folder);
    } catch (e) {
      lastError ??= '$e';
      debugPrint('Firebase Storage upload failed: $e');
      final hint = _imgbbKey.isEmpty
          ? ' (IMGBB_API_KEY is not set in this build)'
          : '';
      throw ImageUploadException(
          'Image upload failed$hint. ${_short(lastError)}');
    }
  }

  Future<String> _uploadImgbb(Uint8List bytes, String name) async {
    final res = await http
        .post(
          Uri.parse('https://api.imgbb.com/1/upload?key=$_imgbbKey'),
          body: {'image': base64Encode(bytes), 'name': _safe(name)},
        )
        .timeout(const Duration(seconds: 45));
    Map<String, dynamic> j = {};
    try {
      j = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {}
    final data = j['data'];
    if (res.statusCode == 200 && data is Map) {
      final url = (data['url'] ?? data['display_url'] ?? '').toString();
      if (url.startsWith('http')) return url.replaceFirst('http://', 'https://');
    }
    final err = (j['error'] is Map ? j['error']['message'] : null) ??
        'HTTP ${res.statusCode}';
    throw ImageUploadException('ImgBB: $err');
  }

  Future<String> _uploadFirebase(
      Uint8List bytes, String name, String folder) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final ref = FirebaseStorage.instanceFor(bucket: _bucket)
        .ref('$folder/${ts}_${_safe(name)}');
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  String _safe(String n) => n.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  String _short(String s) => s.length > 120 ? '${s.substring(0, 120)}…' : s;

  /// Pick + upload in one step. Null when cancelled.
  /// Several photos from the gallery (at most [limit]).
  Future<List<XFile>> pickMany({int limit = 6}) async {
    final l = await _picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
    return l.length > limit ? l.sublist(0, limit) : l;
  }

  Future<XFile?> pickCamera() => _picker.pickImage(
      source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);

  Future<String?> pickAndUpload({String folder = 'submissions'}) async {
    final f = await pickImage();
    if (f == null) return null;
    return upload(f, folder: folder);
  }
}
