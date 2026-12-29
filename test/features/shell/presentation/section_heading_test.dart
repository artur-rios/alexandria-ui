import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/shell/presentation/section_heading.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A section's heading: the title style, in the text colour (Decision 17).
void main() {
  for (final (name, theme) in [
    ('Light', AppTheme.light),
    ('Dark', AppTheme.dark),
  ]) {
    testWidgets('GivenA${name}Theme_WhenASectionHeadingIsDrawn'
        '_ThenItIsTheTitleStyleInTheTextColourNotTheAccent', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(body: SectionHeading('Statistics')),
        ),
      );

      final colours = theme.extension<BifrostColors>()!;
      final style = tester.widget<Text>(find.text('Statistics')).style!;
      expect(style.fontSize, theme.textTheme.titleMedium!.fontSize);
      expect(style.fontWeight, theme.textTheme.titleMedium!.fontWeight);
      expect(style.color, colours.text);
      expect(style.color, isNot(colours.accent));
    });
  }
}
