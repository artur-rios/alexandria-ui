import 'dart:ui' show SemanticsFlag;

import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/shell/presentation/brand.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_navigation_panel.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/shell_harness.dart';

/// The brand at the head of the left menu (Decisions 9 and 24).
void main() {
  Finder brand() => find.byType(AlexandriaBrand);

  Finder inBrand(Finder finder) =>
      find.descendant(of: brand(), matching: finder);

  /// The mark's picture, in its square.
  Finder mark() => inBrand(find.byType(Image));

  /// Where the glyph of [icon] is centred, across the menu.
  double iconCentre(WidgetTester tester, IconData icon) => tester
      .getCenter(
        find.descendant(
          of: find.byType(ShellNavigationPanel),
          matching: find.byIcon(icon),
        ),
      )
      .dx;

  const tiers = <String, Size>{
    'Icons': Breakpoint.minimumWindowSize,
    'Labelled': Size(1280, 800),
    'Wide': Size(1700, 1000),
  };

  for (final MapEntry(key: tier, value: size) in tiers.entries) {
    testWidgets(
      'GivenThe${tier}Tier_WhenTheMenuIsDrawn_ThenTheMarksSquareIs32CentredOverTheIcons',
      (tester) async {
        await tester.pumpShell(surfaceSize: size);

        expect(mark(), findsOneWidget);
        expect(tester.widget<Image>(mark()).image, alexandriaMark);
        expect(alexandriaMark, const AssetImage('assets/brand/mark.png'));
        expect(tester.getSize(mark()), const Size.square(32));
        expect(AlexandriaBrand.markSize, 32);
        expect(
          tester.getCenter(mark()).dx,
          closeTo(iconCentre(tester, Icons.home), 0.5),
        );
        expect(
          tester.getRect(brand()).bottom,
          lessThanOrEqualTo(
            tester
                .getRect(
                  find.descendant(
                    of: find.byType(ShellNavigationPanel),
                    matching: find.byIcon(Icons.home),
                  ),
                )
                .top,
          ),
          reason: 'the brand heads the menu',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'GivenThe${tier}Tier_WhenTheBrandIsRead_ThenItsNameIsSaidOnce',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpShell(surfaceSize: size);

        expect(find.bySemanticsLabel('Alexandria'), findsOneWidget);
        expect(tester.widget<Image>(mark()).excludeFromSemantics, isTrue);
        expect(find.semantics.byFlag(SemanticsFlag.isImage), findsNothing);
        expect(
          inBrand(find.byType(Tooltip)),
          findsNothing,
          reason: 'the brand has no tooltip',
        );
        semantics.dispose();
      },
    );
  }

  testWidgets('GivenTheIconsTier_WhenTheBrandIsDrawn_ThenItsNameIsNotShown', (
    tester,
  ) async {
    await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);

    expect(inBrand(find.text('Alexandria')), findsNothing);
    expect(find.byTooltip('Home'), findsOneWidget);
  });

  testWidgets(
    'GivenTheLabelledTier_WhenTheBrandIsDrawn_ThenTheNameIsUnderTheMarkOnOneLine',
    (tester) async {
      await tester.pumpShell(surfaceSize: tiers['Labelled']!);

      final name = inBrand(find.text('Alexandria'));
      expect(name, findsOneWidget);
      expect(
        tester.getRect(name).top,
        greaterThan(tester.getRect(mark()).bottom),
      );
      final text = tester.widget<Text>(name);
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
    },
  );

  testWidgets(
    'GivenTheWideTier_WhenTheBrandIsDrawn_ThenTheNameIsBesideTheMarkInTheTitleStyle',
    (tester) async {
      await tester.pumpShell(surfaceSize: tiers['Wide']!);

      final name = inBrand(find.text('Alexandria'));
      expect(name, findsOneWidget);
      expect(
        tester.getRect(name).left,
        greaterThan(tester.getRect(mark()).right),
      );
      expect(
        tester.getCenter(name).dy,
        closeTo(tester.getCenter(mark()).dy, 0.5),
      );
      final context = tester.element(name);
      final title = Theme.of(context).textTheme.titleMedium!;
      final style = tester.widget<Text>(name).style!;
      expect(style.fontSize, title.fontSize);
      expect(style.fontWeight, title.fontWeight);
      expect(style.color, BifrostColors.of(context).text);
    },
  );
}
