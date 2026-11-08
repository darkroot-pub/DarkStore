/// Extract YouTube ID from common URL shapes.
String? youtubeIdFromUrl(String url) {
  if (url.isEmpty) return null;
  final uri = Uri.tryParse(url.trim());
  if (uri != null) {
    // youtu.be/ID
    if (uri.host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
      final id = uri.pathSegments.first;
      if (id.length == 11) return id;
    }
    // youtube.com/watch?v=ID
    final v = uri.queryParameters['v'];
    if (v != null && v.length == 11) return v;
    // /embed/ID /shorts/ID /live/ID /v/ID
    final segs = uri.pathSegments;
    for (var i = 0; i < segs.length - 1; i++) {
      if (['embed', 'shorts', 'live', 'v'].contains(segs[i]) &&
          segs[i + 1].length >= 11) {
        return segs[i + 1].substring(0, 11);
      }
    }
  }
  final patterns = [
    RegExp(r'youtu\.be/([a-zA-Z0-9_-]{11})'),
    RegExp(r'[?&]v=([a-zA-Z0-9_-]{11})'),
    RegExp(r'youtube\.com/embed/([a-zA-Z0-9_-]{11})'),
    RegExp(r'youtube\.com/shorts/([a-zA-Z0-9_-]{11})'),
    RegExp(r'youtube\.com/live/([a-zA-Z0-9_-]{11})'),
    RegExp(r'youtube\.com/v/([a-zA-Z0-9_-]{11})'),
  ];
  for (final p in patterns) {
    final m = p.firstMatch(url);
    if (m != null) return m.group(1);
  }
  return null;
}

bool isDirectVideoUrl(String url) {
  final lower = url.toLowerCase();
  return lower.endsWith('.mp4') ||
      lower.endsWith('.webm') ||
      lower.contains('.mp4?') ||
      lower.contains('.webm?');
}

String youtubeWatchUrl(String id) => 'https://www.youtube.com/watch?v=$id';
String youtubeThumb(String id) =>
    'https://img.youtube.com/vi/$id/hqdefault.jpg';
