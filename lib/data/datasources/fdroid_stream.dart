import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Decides from the package name alone whether an app's record is worth decoding.
typedef PackageWanted = bool Function(String key);

/// Receives one decoded app record (`index-v2.json` -> "packages" -> <package name>).
typedef PackageSink = void Function(String key, dynamic value);

/// Reads the `"packages"` map of an F-Droid `index-v2.json` ONE APP AT A TIME.
///
/// The old parser called `json.decode` on the whole file: a 40-60 MB index becomes ~250 MB of
/// Dart maps and strings at once, which is what killed the app on 4 GB phones. This is a byte
/// scanner (the same idea as a browser's streaming HTML/JSON parser): it walks the file in 256 KB
/// chunks, follows only the brace depth, and cuts out each package's own `{...}` slice. Only that
/// slice (a few KB, rarely a few hundred KB) is decoded and handed to [onPackage], then freed.
///
/// Peak memory is therefore  chunk + largest single app,  independent of the catalogue size.
/// Records whose key [want] rejects are skipped without being decoded at all.
///
/// Returns how many records were delivered. Throws [FormatException] when the file has no
/// "packages" object, and lets I/O errors through (the caller decides).
int streamIndexPackages(
  String path, {
  required PackageWanted want,
  required PackageSink onPackage,
  void Function()? onTick,
  int chunkSize = 256 * 1024,
}) {
  const quote = 0x22, backslash = 0x5C, open = 0x7B, close = 0x7D;

  final raf = File(path).openSync();
  final buf = Uint8List(chunkSize);
  final keyBytes = BytesBuilder(copy: true);
  final cap = BytesBuilder(copy: true);
  final decoder = json.fuse(utf8);

  var depth = 0;
  var inStr = false;
  var esc = false;
  var collecting = false; // inside a string whose text we need (a key)
  var lastStr = ''; // the most recent key seen at depth 1 / 2
  var inPackages = false;
  var packagesSeen = false;
  var wantCurrent = false;
  var capturing = false;
  var captureFrom = 0;
  var delivered = 0;
  var done = false;

  try {
    while (!done) {
      final n = raf.readIntoSync(buf);
      if (n <= 0) break;
      if (capturing) captureFrom = 0;
      for (var i = 0; i < n; i++) {
        final b = buf[i];
        if (inStr) {
          if (esc) {
            esc = false;
            if (collecting) keyBytes.addByte(b);
          } else if (b == backslash) {
            esc = true;
            if (collecting) keyBytes.addByte(b);
          } else if (b == quote) {
            inStr = false;
            if (collecting) {
              collecting = false;
              lastStr = utf8.decode(keyBytes.takeBytes(), allowMalformed: true);
              if (inPackages && depth == 2) wantCurrent = want(lastStr);
            }
          } else if (collecting) {
            keyBytes.addByte(b);
          }
          continue;
        }
        if (b == quote) {
          inStr = true;
          // only the keys at depth 1 (to find "packages") and depth 2 (inside it) are needed
          collecting = (depth == 1 && !inPackages) || (inPackages && depth == 2);
          if (collecting) keyBytes.clear();
        } else if (b == open) {
          depth++;
          if (depth == 2 && lastStr == 'packages' && !inPackages && !packagesSeen) {
            inPackages = true;
            packagesSeen = true;
          } else if (inPackages && depth == 3 && wantCurrent) {
            capturing = true;
            captureFrom = i;
            cap.clear();
          }
        } else if (b == close) {
          if (inPackages && depth == 3 && capturing) {
            cap.add(Uint8List.sublistView(buf, captureFrom, i + 1));
            capturing = false;
            wantCurrent = false;
            final bytes = cap.takeBytes();
            try {
              onPackage(lastStr, decoder.decode(bytes));
              delivered++;
            } catch (_) {
              // one broken record must not stop the catalogue
            }
            onTick?.call();
          } else if (inPackages && depth == 2) {
            done = true; // "packages" closed: nothing after it is needed
            break;
          }
          depth--;
        } else if (b == 0x5B) {
          depth++; // [  (arrays count as nesting so braces inside them never confuse the depth)
        } else if (b == 0x5D) {
          depth--;
        }
      }
      if (capturing && !done) {
        cap.add(Uint8List.sublistView(buf, captureFrom, n));
        captureFrom = 0;
      }
    }
  } finally {
    raf.closeSync();
  }
  if (!packagesSeen) throw const FormatException('Unexpected app index format');
  return delivered;
}
