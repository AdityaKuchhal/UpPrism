import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upprism/core/theme/app_colors.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('Sprout keeps the drawn values', () {
    final l = AppColors.of(ThemeFamily.sprout, isDark: false);
    expect(l.raisedTop, const Color(0xFF298375));
    expect(l.raisedBottom, const Color(0xFF1F6C61));
    expect(l.panelColors, const [Color(0xFFE5F4F0), Color(0xFFD9EFE8)]);
    expect(l.cardBorder, const Color(0xFFE1EEEA));
    expect(l.divider, const Color(0xFFE8F0EE));
    expect(l.fieldBorder, const Color(0xFFD1E4DE));
    expect(l.textBody, const Color(0xFF3E5656));
    expect(l.monogramFill, const Color(0xFFD3ECE4));
    final d = AppColors.of(ThemeFamily.sprout, isDark: true);
    expect(d.panelColors, const [Color(0xFF162829), Color(0xFF1B3031)]);
    expect(d.textBody, const Color(0xFFC9D6D4));
    expect(d.raisedTop, d.primaryStrong);
  });

  for (final f in ThemeFamily.values) {
    for (final dark in [false, true]) {
      test('${f.name} ${dark ? 'dark' : 'light'} labels and text pass AA', () {
        final s = AppColors.of(f, isDark: dark);
        expect(_contrast(s.onPrimary, s.raisedTop), greaterThanOrEqualTo(4.5));
        expect(
          _contrast(s.onPrimary, s.raisedBottom),
          greaterThanOrEqualTo(4.5),
        );
        expect(_contrast(s.textBody, s.surface), greaterThanOrEqualTo(4.5));
      });
    }
  }
}
