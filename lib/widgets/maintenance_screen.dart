import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/providers.dart';
import '../data/models/app_config_models.dart';
import '../theme/palette.dart';

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Wed 25 Nov, 6:30 PM" in the phone's own time zone (the admin sets the time as an exact
/// moment, so everyone sees it in their local time).
String maintenanceWhen(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}, $h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "2h 05m", "12m 30s", "45s".
String maintenanceLeft(Duration d) {
  if (d.isNegative) return '0s';
  final days = d.inDays;
  final h = d.inHours % 24;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  if (days > 0) return '${days}d ${h}h';
  if (d.inHours > 0) return '${d.inHours}h ${m.toString().padLeft(2, '0')}m';
  if (d.inMinutes > 0) return '${m}m ${s.toString().padLeft(2, '0')}s';
  return '${s}s';
}

/// Full-page maintenance notice, shown to everyone (admins too) while the admin has maintenance
/// switched on. Shows the admin's title and message and, when an end time is set, the time the
/// store is expected back with a live countdown.
class MaintenanceScreen extends StatefulWidget {
  final MaintenanceConfig cfg;
  const MaintenanceScreen({super.key, required this.cfg});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.cfg.endAt > 0 && widget.cfg.showCountdown) {
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cfg;
    final end = c.end;
    final left = end?.difference(DateTime.now());
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark ? const Color(0xFF0E141B) : const Color(0xFFE8F4FC),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Pal.accent.withOpacity(.14),
                  ),
                  child: Icon(Icons.construction_rounded, size: 54, color: Pal.accent),
                ),
                const SizedBox(height: 22),
                Text(
                  c.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Pal.ink),
                ),
                const SizedBox(height: 10),
                Text(
                  c.message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Pal.sub, fontSize: 15, height: 1.45),
                ),
                if (end != null) ...[
                  const SizedBox(height: 26),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(
                      color: Pal.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Pal.line),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Expected back',
                            style: TextStyle(color: Pal.sub, fontSize: 12, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(maintenanceWhen(end),
                            style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w800)),
                        if (c.showCountdown && left != null) ...[
                          const SizedBox(height: 6),
                          Text('in ${maintenanceLeft(left)}',
                              style: TextStyle(
                                  color: Pal.accent,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [FontFeature.tabularFigures()])),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                Text(
                  'This page opens the store again by itself.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Pal.mute, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Slim strip at the top of Home before a scheduled maintenance: "Maintenance starts in 25 min
/// (6:30 PM). Finish your downloads." Appears [MaintenanceConfig.warnMinutes] before the start.
class MaintenanceHeadsUp extends ConsumerStatefulWidget {
  const MaintenanceHeadsUp({super.key});

  @override
  ConsumerState<MaintenanceHeadsUp> createState() => _MaintenanceHeadsUpState();
}

class _MaintenanceHeadsUpState extends ConsumerState<MaintenanceHeadsUp> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(maintenanceProvider).valueOrNull;
    final now = DateTime.now();
    if (cfg == null || !cfg.headsUpAt(now)) return const SizedBox.shrink();
    final start = cfg.start!;
    final mins = (start.difference(now).inSeconds / 60).ceil().clamp(1, 24 * 60);
    final amber = const Color(0xFFE08A00);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: amber.withOpacity(.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: amber.withOpacity(.45), width: .9),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded, color: amber, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Maintenance starts in $mins min (${maintenanceWhen(start)}). The store will be closed for a while, so finish what you are doing.',
                    style: TextStyle(color: Pal.ink, fontSize: 12.5, height: 1.35, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
