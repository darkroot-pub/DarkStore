import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/services/unlock_service.dart';
import '../data/models/app_ads_config.dart';

/// Small lock / unlocked marker on an app icon. Shows nothing for Ads-OFF apps.
class LockOverlay extends ConsumerWidget {
  final String appId;
  final Widget child;
  const LockOverlay({super.key, required this.appId, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(appAdsProvider).valueOrNull ?? const {};
    // Orion / F-Droid apps follow the admin's per-source switch (the global settings are read only for them).
    final c = sourceOfId(appId).isEmpty
        ? cfg[appId]
        : effectiveAdsConfig(appId, cfg, ref.watch(adsGlobalProvider).valueOrNull ?? const AdsGlobalConfig());
    if (c == null || !c.adsEnabled) return child;
    final unlocked = (ref.watch(userUnlocksProvider).valueOrNull ?? const <String>{}).contains(appId);
    return Stack(clipBehavior: Clip.none, children: [
      child,
      Positioned(
        right: -4,
        bottom: -4,
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: unlocked ? const Color(0xFF16A34A) : const Color(0xFFF59E0B),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Icon(unlocked ? Icons.lock_open_rounded : Icons.lock_rounded, size: 11, color: Colors.white),
        ),
      ),
    ]);
  }
}
