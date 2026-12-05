// FT-068: the 13-style V2 type scale (Frontend Spec v3 §4), and the pre-V2
// names pointing at it so older screens pick it up unedited.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/core/theme/app_typography.dart';

void main() {
  test('13 styles: font, weight, size and line height match the spec', () {
    final scale = <String, (TextStyle, String, FontWeight, double, double)>{
      'display':   (AppTypography.typeDisplay,   'Manrope', FontWeight.w800, 30,   36),
      'title':     (AppTypography.typeTitle,     'Manrope', FontWeight.w800, 29,   36),
      'feature':   (AppTypography.typeFeature,   'Manrope', FontWeight.w800, 25,   30),
      'section':   (AppTypography.typeSection,   'Manrope', FontWeight.w700, 19,   24),
      'cardTitle': (AppTypography.typeCardTitle, 'Manrope', FontWeight.w800, 17.5, 22),
      'button':    (AppTypography.typeButton,    'Inter',   FontWeight.w600, 17,   22),
      'answer':    (AppTypography.typeAnswer,    'Inter',   FontWeight.w600, 17,   22),
      'bodyLarge': (AppTypography.typeBodyLarge, 'Inter',   FontWeight.w400, 16,   24),
      'body':      (AppTypography.typeBody,      'Inter',   FontWeight.w400, 15.5, 23),
      'label':     (AppTypography.typeLabel,     'Inter',   FontWeight.w500, 14,   20),
      'caption':   (AppTypography.typeCaption,   'Inter',   FontWeight.w500, 13,   18),
      'micro':     (AppTypography.typeMicro,     'Inter',   FontWeight.w600, 12.5, 16),
      'overline':  (AppTypography.typeOverline,  'Inter',   FontWeight.w600, 12,   16),
    };
    expect(scale, hasLength(13));
    scale.forEach((name, spec) {
      final (style, family, weight, size, line) = spec;
      expect(style.fontFamily, family, reason: name);
      expect(style.fontWeight, weight, reason: name);
      expect(style.fontSize, size, reason: name);
      expect(style.height! * style.fontSize!, closeTo(line, 0.001), reason: name);
    });
  });

  test('nothing is smaller than the 12 px overline', () {
    for (final s in [
      AppTypography.typeMicro,
      AppTypography.typeOverline,
      AppTypography.typeCaption,
    ]) {
      expect(s.fontSize, greaterThanOrEqualTo(12));
    }
  });

  test('pre-V2 names resolve to V2 styles', () {
    expect(AppTypography.h1, same(AppTypography.typeTitle));
    expect(AppTypography.h3, same(AppTypography.typeSection));
    expect(AppTypography.body, same(AppTypography.typeBody));
    expect(AppTypography.button, same(AppTypography.typeButton));
  });
}
