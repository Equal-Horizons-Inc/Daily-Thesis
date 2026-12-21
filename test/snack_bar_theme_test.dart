import 'package:daily_thesis/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('uses the shared floating alert style in $brightness', () {
      final palette = brightness == Brightness.dark
          ? AppPalette.dark
          : AppPalette.light;
      final theme = buildAppTheme(palette, brightness).snackBarTheme;
      expect(theme.behavior, SnackBarBehavior.floating);
      expect(theme.backgroundColor, palette.surface);
      expect(theme.contentTextStyle?.color, palette.textPrimary);
      expect(theme.shape, isA<RoundedRectangleBorder>());
      expect(theme.actionTextColor, palette.link);
    });
  }
}
