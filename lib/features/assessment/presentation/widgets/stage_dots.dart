import 'package:flutter/material.dart';

/// Three dots, [filled] of them solid: the stage indicator on results and
/// domain detail. Never a percentage or a gauge.
class StageDots extends StatelessWidget {
  final int filled;
  final Color color;

  const StageDots({super.key, required this.filled, required this.color});

  /// Emerging 1, Building 2, Consistent 3.
  static int forLevel(String level) => switch (level) {
    'Consistent' => 3,
    'Building' => 2,
    _ => 1,
  };

  /// Not yet 0, Sometimes 2, Consistently 3, as in the deck.
  static int forAnswer(int score) => switch (score) {
    2 => 3,
    1 => 2,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        Container(
          width: 8,
          height: 8,
          margin: EdgeInsets.only(left: i == 0 ? 0 : 3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < filled ? color : null,
            border: i < filled ? null : Border.all(color: color, width: 1.1),
          ),
        ),
    ],
  );
}
