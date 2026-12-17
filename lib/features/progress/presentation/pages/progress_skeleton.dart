part of 'progress_page.dart';

// Loading skeletons for Progress, shaped like the sections they stand in
// for so the page doesn't jump when the data lands.

class _TitleBone extends StatelessWidget {
  final double width;
  const _TitleBone({this.width = 130});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2, top: 3, bottom: 15),
    child: AppSkeleton(
      width: width,
      height: 20,
      borderRadius: AppRadius.smRadius,
    ),
  );
}

/// One row of a list card: optional dot, a label, a value on the right.
class _RowBone extends StatelessWidget {
  final bool dot;
  final double label;
  const _RowBone({this.dot = false, this.label = 120});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: Row(
      children: [
        if (dot) ...[
          const AppSkeleton.circle(size: 10),
          const SizedBox(width: 18),
        ],
        AppSkeleton(width: label, height: 14),
        const Spacer(),
        const AppSkeleton(width: 64, height: 12),
      ],
    ),
  );
}

Widget _listCardBone(int rows, {bool dot = false}) => AppSkeletonCard(
  padding: const EdgeInsets.symmetric(horizontal: 18),
  child: Column(
    children: [
      for (var i = 0; i < rows; i++)
        _RowBone(dot: dot, label: const [120.0, 150.0, 96.0, 132.0][i % 4]),
    ],
  ),
);

/// This week: count and time, then seven bars over the day labels.
class _WeekSkeleton extends StatelessWidget {
  const _WeekSkeleton();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _TitleBone(width: 110),
      AppSkeletonCard(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
        child: Column(
          children: [
            const Row(
              children: [
                AppSkeleton(width: 110, height: 22),
                Spacer(),
                AppSkeleton(width: 90, height: 12),
              ],
            ),
            const SizedBox(height: 26),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (final h in const [
                  10.0,
                  34.0,
                  62.0,
                  10.0,
                  22.0,
                  10.0,
                  10.0,
                ])
                  Column(
                    children: [
                      AppSkeleton(
                        width: 22,
                        height: h,
                        borderRadius: AppRadius.smRadius,
                      ),
                      const SizedBox(height: 12),
                      const AppSkeleton(width: 18, height: 10),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}

/// Practice while the history loads: the week, focus areas, recent.
class _PracticeSkeleton extends StatelessWidget {
  const _PracticeSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading practice',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _WeekSkeleton(),
        const SizedBox(height: 26),
        const _TitleBone(width: 140),
        _listCardBone(3, dot: true),
        const SizedBox(height: 26),
        const _TitleBone(width: 80),
        _listCardBone(3),
      ],
    ),
  );
}

/// Development while the questionnaires load: latest questionnaire card,
/// then where the child is now.
class _DevelopmentSkeleton extends StatelessWidget {
  const _DevelopmentSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading development',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _TitleBone(width: 150),
        const AppSkeletonCard(
          padding: EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeleton(width: 120, height: 12),
              SizedBox(height: 10),
              AppSkeleton(width: 200, height: 22),
              SizedBox(height: 14),
              AppSkeletonLines(lines: 3, height: 12),
            ],
          ),
        ),
        const SizedBox(height: 26),
        const _TitleBone(width: 170),
        _listCardBone(4),
      ],
    ),
  );
}
