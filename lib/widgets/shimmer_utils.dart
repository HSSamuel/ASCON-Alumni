import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

/// Wraps an entire skeleton screen in ONE shared Shimmer AnimationController
class _ShimmerScope extends StatelessWidget {
  final Widget child;
  const _ShimmerScope({required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final highlightColor = isDark ? Colors.grey[700]! : Colors.grey[100]!;

    return Shimmer.fromColors(
      enabled: !MediaQuery.disableAnimationsOf(context),
      baseColor: baseColor,
      highlightColor: highlightColor,
      period: const Duration(seconds: 2),
      child: child,
    );
  }
}

class ShimmerHelper extends StatelessWidget {
  final double width;
  final double height;
  final ShapeBorder shapeBorder;

  const ShimmerHelper.rectangular({
    super.key,
    this.width = double.infinity,
    required this.height,
  }) : shapeBorder = const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        );

  const ShimmerHelper.circular({
    super.key,
    this.width = 64,
    this.height = 64,
    this.shapeBorder = const CircleBorder(),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.grey[800]! : Colors.grey[300]!;

    return Container(
      width: width,
      height: height,
      decoration: ShapeDecoration(
        color: baseColor,
        shape: shapeBorder,
      ),
    );
  }
}

// ==========================================
// 1. DASHBOARD SKELETON
// ==========================================
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShimmerScope(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Welcome Composer Card
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ShimmerHelper.rectangular(height: 175),
          ),
          const SizedBox(height: 12),
          // Community Chapter Card
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ShimmerHelper.rectangular(height: 62),
          ),
          const SizedBox(height: 16),
          // Horizontal Alumni List
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ShimmerHelper.rectangular(width: 120, height: 20),
                ShimmerHelper.rectangular(width: 30, height: 20),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // ✅ FIXED: Replaced ListView with SingleChildScrollView + Row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: List.generate(5, (index) => const Padding(
                padding: EdgeInsets.only(right: 20),
                child: Column(
                  children: [
                    ShimmerHelper.circular(width: 56, height: 56),
                    SizedBox(height: 8),
                    ShimmerHelper.rectangular(width: 40, height: 10),
                  ],
                ),
              )),
            ),
          ),
          const SizedBox(height: 25),
          // Events List
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: ShimmerHelper.rectangular(width: 180, height: 24),
          ),
          // ✅ FIXED: Replaced ListView with Column
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: List.generate(
                2,
                (index) => const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: ShimmerHelper.rectangular(height: 95),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ==========================================
// 2. FEED / UPDATES SKELETON
// ==========================================
class FeedSkeleton extends StatelessWidget {
  const FeedSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShimmerScope(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          children: List.generate(
            2,
            (_) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        ShimmerHelper.circular(width: 48, height: 48),
                        SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ShimmerHelper.rectangular(width: 140, height: 14),
                            SizedBox(height: 6),
                            ShimmerHelper.rectangular(width: 80, height: 12),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const ShimmerHelper.rectangular(height: 14),
                        const SizedBox(height: 6),
                        const ShimmerHelper.rectangular(height: 14),
                        const SizedBox(height: 6),
                        ShimmerHelper.rectangular(
                          width: MediaQuery.of(context).size.width * 0.6,
                          height: 14,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const ShimmerHelper.rectangular(height: 220),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ShimmerHelper.rectangular(width: 60, height: 20),
                        ShimmerHelper.rectangular(width: 60, height: 20),
                        ShimmerHelper.rectangular(width: 60, height: 20),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Divider(height: 1, color: Theme.of(context).dividerColor),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ==========================================
// 3. EVENT LIST SKELETON (Editorial Magazine Layout)
// ==========================================
class EventListSkeleton extends StatelessWidget {
  const EventListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShimmerScope(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double horizontalPad = constraints.maxWidth > 1180
              ? ((constraints.maxWidth - 1180) / 2) + 16
              : 16;
          final bool isWide = constraints.maxWidth >= 880;
          final int gridCols =
              constraints.maxWidth >= 1120 ? 3 : (isWide ? 2 : 1);

          return SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(horizontalPad, 14, horizontalPad, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Category Filter Pills
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  child: Row(
                    children: List.generate(
                      6,
                      (_) => const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: ShimmerHelper.rectangular(width: 86, height: 32),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // 2. Spotlight Header + Hero Card
                const ShimmerHelper.rectangular(width: 112, height: 20),
                const SizedBox(height: 10),
                ShimmerHelper.rectangular(
                  width: double.infinity,
                  height: isWide ? 290 : 254,
                ),
                const SizedBox(height: 10),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ShimmerHelper.rectangular(width: 20, height: 6),
                    SizedBox(width: 6),
                    ShimmerHelper.rectangular(width: 6, height: 6),
                    SizedBox(width: 6),
                    ShimmerHelper.rectangular(width: 6, height: 6),
                  ],
                ),
                const SizedBox(height: 20),

                // 3. Section Header
                const ShimmerHelper.rectangular(width: 160, height: 20),
                const SizedBox(height: 12),

                // 4. Magazine Cards (Grid on Wide, Stacked on Mobile)
                if (gridCols > 1)
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: gridCols * 2,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: gridCols,
                      mainAxisExtent: 360,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                    ),
                    itemBuilder: (_, __) => _buildMagazineCardSkeleton(),
                  )
                else
                  Column(
                    children: List.generate(
                      3,
                      (_) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _buildMagazineCardSkeleton(),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMagazineCardSkeleton() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.16)),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 16:9 Flyer Cover Placeholder
          ShimmerHelper.rectangular(width: double.infinity, height: 156),
          Padding(
            padding: EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Category + Countdown Chips
                Row(
                  children: [
                    ShimmerHelper.rectangular(width: 64, height: 18),
                    SizedBox(width: 8),
                    ShimmerHelper.rectangular(width: 72, height: 18),
                  ],
                ),
                SizedBox(height: 10),
                // Title
                ShimmerHelper.rectangular(width: double.infinity, height: 16),
                SizedBox(height: 6),
                ShimmerHelper.rectangular(width: 190, height: 16),
                SizedBox(height: 10),
                // Time & Location
                ShimmerHelper.rectangular(width: 160, height: 12),
                SizedBox(height: 12),
                // Attendee Avatar Stack + Summary
                Row(
                  children: [
                    ShimmerHelper.circular(width: 22, height: 22),
                    SizedBox(width: 4),
                    ShimmerHelper.circular(width: 22, height: 22),
                    SizedBox(width: 8),
                    ShimmerHelper.rectangular(width: 120, height: 12),
                  ],
                ),
                SizedBox(height: 14),
                // Footer Action Bar (Attend / Calendar / Share)
                Row(
                  children: [
                    ShimmerHelper.rectangular(width: 78, height: 28),
                    SizedBox(width: 10),
                    ShimmerHelper.rectangular(width: 72, height: 22),
                    SizedBox(width: 10),
                    ShimmerHelper.rectangular(width: 56, height: 22),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// 4. DIRECTORY SKELETON
// ==========================================
class DirectorySkeleton extends StatelessWidget {
  const DirectorySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShimmerScope(
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 8,
        itemBuilder: (_, __) => const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: Row(
            children: [
              ShimmerHelper.circular(width: 60, height: 60),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerHelper.rectangular(width: 140, height: 16),
                    SizedBox(height: 8),
                    ShimmerHelper.rectangular(width: 100, height: 12),
                    SizedBox(height: 8),
                    ShimmerHelper.rectangular(width: 80, height: 10),
                  ],
                ),
              ),
              SizedBox(width: 12),
              ShimmerHelper.rectangular(width: 40, height: 40),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// 5. PROFILE SKELETON
// ==========================================
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const _ShimmerScope(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            SizedBox(height: 20),
            Center(child: ShimmerHelper.circular(width: 100, height: 100)),
            SizedBox(height: 16),
            ShimmerHelper.rectangular(width: 150, height: 20),
            SizedBox(height: 8),
            ShimmerHelper.rectangular(width: 200, height: 14),
            SizedBox(height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ShimmerHelper.rectangular(width: 60, height: 40),
                ShimmerHelper.rectangular(width: 60, height: 40),
                ShimmerHelper.rectangular(width: 60, height: 40),
              ],
            ),
            SizedBox(height: 30),
            Align(
                alignment: Alignment.centerLeft,
                child: ShimmerHelper.rectangular(width: 100, height: 18)),
            SizedBox(height: 10),
            ShimmerHelper.rectangular(height: 100),
            SizedBox(height: 20),
            Align(
                alignment: Alignment.centerLeft,
                child: ShimmerHelper.rectangular(width: 100, height: 18)),
            SizedBox(height: 10),
            ShimmerHelper.rectangular(height: 150),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 6. CHAT LIST SKELETON
// ==========================================
class ChatListSkeleton extends StatelessWidget {
  const ChatListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return _ShimmerScope(
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: 8,
        separatorBuilder: (_, __) => const SizedBox(height: 20),
        itemBuilder: (_, __) => const Row(
          children: [
            ShimmerHelper.circular(width: 56, height: 56),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerHelper.rectangular(width: 120, height: 16),
                  SizedBox(height: 8),
                  ShimmerHelper.rectangular(width: 200, height: 12),
                ],
              ),
            ),
            SizedBox(width: 10),
            ShimmerHelper.rectangular(width: 40, height: 12),
          ],
        ),
      ),
    );
  }
}