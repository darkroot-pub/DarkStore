import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../theme/palette.dart';

Widget _rowScroll(List<Widget> kids) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(children: kids),
    );

Widget _b(double? w, double h, double r) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(r)),
    );

/// What Home looks like while its data is still loading: the SAME layout as the
/// finished page (header, search, banner, category row, shelves) as quiet blocks
/// under ONE shared shimmer (a shimmer per block meant dozens of animations
/// running at the busiest moment of start-up). When the data arrives the content
/// simply fills the blocks, so nothing jumps (Orion Store does the same).
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: Pal.field,
      highlightColor: Pal.soft,
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 56, 16, 0),
        children: [
          Row(children: [
            _b(40, 40, 20),
            const SizedBox(width: 12),
            _b(120, 18, 9),
            const Spacer(),
            _b(40, 40, 20),
            const SizedBox(width: 8),
            _b(40, 40, 20),
          ]),
          const SizedBox(height: 14),
          _b(null, 48, 24),
          const SizedBox(height: 14),
          _b(null, 176, 28),
          const SizedBox(height: 22),
          SizedBox(
            height: 86,
            child: _rowScroll([
              for (var i = 0; i < 5; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Column(children: [
                    _b(58, 58, 29),
                    const SizedBox(height: 8),
                    _b(52, 10, 5),
                  ]),
                ),
            ]),
          ),
          for (var s = 0; s < 3; s++) ...[
            const SizedBox(height: 22),
            _b(170, 20, 10),
            const SizedBox(height: 14),
            SizedBox(
              height: 124,
              child: _rowScroll([
                for (var i = 0; i < 5; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Column(children: [
                      _b(84, 84, 20),
                      const SizedBox(height: 8),
                      _b(70, 10, 5),
                    ]),
                  ),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

/// Two quiet placeholder shelves shown while the real shelves are still being
/// built (no animation at all: it runs while the phone is busiest).
class ShelfSkeleton extends StatelessWidget {
  const ShelfSkeleton({super.key});

  Widget _box(double? w, double h, double r) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
            color: Pal.field, borderRadius: BorderRadius.circular(r)),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var s = 0; s < 2; s++) ...[
          _box(170, 20, 10),
          const SizedBox(height: 14),
          SizedBox(
            height: 124,
            child: _rowScroll([
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Column(children: [
                    _box(84, 84, 20),
                    const SizedBox(height: 8),
                    _box(70, 10, 5),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 14),
        ],
      ]),
    );
  }
}
