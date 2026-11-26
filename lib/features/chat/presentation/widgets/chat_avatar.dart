import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/utils/image_cache.dart';
import '../../../../theme/palette.dart';

/// Round avatar: photo when [url] is a link, otherwise the first letter.
class ChatAvatar extends StatelessWidget {
  final String url;
  final String name;
  final double radius;
  const ChatAvatar({
    super.key,
    required this.url,
    required this.name,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final hasPhoto = url.startsWith('http');
    return CircleAvatar(
      radius: radius,
      backgroundColor: Pal.tint,
      // the letter is always underneath: never an empty circle while the photo
      // loads or when it fails
      foregroundImage: hasPhoto ? CachedNetworkImageProvider(url, cacheManager: imageCacheManager) : null,
      onForegroundImageError: hasPhoto ? (_, __) {} : null,
      child: Text(
        name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?',
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: radius * 0.8,
          color: Pal.accentText,
        ),
      ),
    );
  }
}
