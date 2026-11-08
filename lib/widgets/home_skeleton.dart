import 'package:flutter/material.dart';

import 'skeleton.dart';

Widget _rowScroll(List<Widget> kids) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(children: kids),
    );

/// What Home looks like while its data is still loading: the SAME layout as the
/// finished page (header, search, banner, category row, shelves) as quiet blocks
/// that share ONE shimmer clock. When the data arrives the content simply fills
/// the blocks, so nothing jumps (Orion Store does the same).
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonScope(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 56, 16, 0),
        children: [
          Row(children: const [
            Skeleton.circle(40),
            SizedBox(width: 12),
            Skeleton(width: 120, height: 18, radius: 9),
            Spacer(),
            Skeleton.circle(40),
            SizedBox(width: 8),
            Skeleton.circle(40),
          ]),
          const SizedBox(height: 14),
          const Skeleton(height: 48, radius: 24),
          const SizedBox(height: 14),
          const Skeleton(height: 176, radius: 28),
          const SizedBox(height: 22),
          SizedBox(
            height: 86,
            child: _rowScroll([
              for (var i = 0; i < 5; i++)
                const Padding(
                  padding: EdgeInsets.only(right: 14),
                  child: Column(children: [
                    Skeleton.circle(58),
                    SizedBox(height: 8),
                    Skeleton(width: 52, height: 10, radius: 5),
                  ]),
                ),
            ]),
          ),
          for (var s = 0; s < 3; s++) ...[
            const SizedBox(height: 22),
            const Skeleton(width: 170, height: 20, radius: 10),
            const SizedBox(height: 14),
            SizedBox(
              height: 124,
              child: _rowScroll([
                for (var i = 0; i < 5; i++)
                  const Padding(
                    padding: EdgeInsets.only(right: 14),
                    child: Column(children: [
                      Skeleton(width: 84, height: 84, radius: 20),
                      SizedBox(height: 8),
                      Skeleton(width: 70, height: 10, radius: 5),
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

/// Placeholder shelves shown while the real ones are still being built or a
/// catalogue is still loading ("more is coming").
class ShelfSkeleton extends StatelessWidget {
  final int shelves;
  const ShelfSkeleton({super.key, this.shelves = 2});

  @override
  Widget build(BuildContext context) {
    return SkeletonScope(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var s = 0; s < shelves; s++) ...[
            const Skeleton(width: 170, height: 20, radius: 10),
            const SizedBox(height: 14),
            SizedBox(
              height: 124,
              child: _rowScroll([
                for (var i = 0; i < 4; i++)
                  const Padding(
                    padding: EdgeInsets.only(right: 14),
                    child: Column(children: [
                      Skeleton(width: 84, height: 84, radius: 20),
                      SizedBox(height: 8),
                      Skeleton(width: 70, height: 10, radius: 5),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
          ],
        ]),
      ),
    );
  }
}
