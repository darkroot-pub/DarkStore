import 'package:flutter/material.dart';
import 'developer_name_text.dart';
import '../data/models/app_model.dart';
import '../theme/app_theme.dart';
import 'app_icon.dart';
import 'lock_badge.dart';
import '../theme/palette.dart';

class AppCard extends StatelessWidget {
  final AppModel app;
  final VoidCallback? onTap;

  const AppCard({super.key, required this.app, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              app.isFdroid
                  ? AppIcon(url: app.logo, size: 56, radius: 12)
                  : LockOverlay(
                      appId: app.id,
                      child: AppIcon(url: app.logo, size: 56, radius: 12)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Pal.ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    DeveloperNameText(
                      app,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Pal.sub,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (app.rating > 0) ...[
                          const Icon(Icons.star_rounded,
                              size: 14, color: AppColors.star),
                          const SizedBox(width: 2),
                          Text(
                            app.rating.toStringAsFixed(1),
                            style: TextStyle(
                              color: Pal.sub,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (app.size.isNotEmpty)
                          Text(
                            app.sizeLabel,
                            style: TextStyle(
                              color: Pal.mute,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Pal.mute),
            ],
          ),
        ),
      ),
    );
  }
}

class AppGridCard extends StatelessWidget {
  final AppModel app;
  final VoidCallback? onTap;

  const AppGridCard({super.key, required this.app, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: LockOverlay(appId: app.id, child: AppIcon(url: app.logo, size: 64, radius: 14))),
              const SizedBox(height: 10),
              Text(
                app.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Pal.ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  if (app.rating > 0) ...[
                    const Icon(Icons.star_rounded,
                        size: 12, color: AppColors.star),
                    const SizedBox(width: 2),
                    Text(
                      app.rating.toStringAsFixed(1),
                      style: TextStyle(
                        color: Pal.sub,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
