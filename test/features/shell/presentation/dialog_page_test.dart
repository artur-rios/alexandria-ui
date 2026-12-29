import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/core/theme/playback_colors.dart';
import 'package:alexandria_ui/features/shell/presentation/dialog_page.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The page a full-screen dialog shows.
void main() {
  const bodyKey = ValueKey('body');

  /// Shows a `DialogPage` titled [title] in a full-screen dialog's place, in
  /// a window of [size] with text at [scale], and returns how many times its
  /// close button was pressed.
  Future<List<void>> pump(
    WidgetTester tester, {
    ThemeData? theme,
    Size size = const Size(1280, 800),
    double scale = 1,
    bool compactBar = false,
    bool inset = true,
    Color? background,
    bool showsBar = true,
    String title = 'Collections',
    List<Widget>? actions,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (scale != 1) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    final closed = <void>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: Dialog.fullscreen(
          child: DialogPage(
            title: Text(title),
            leading: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Done',
              onPressed: () => closed.add(null),
            ),
            actions: actions,
            compactBar: compactBar,
            inset: inset,
            background: background,
            showsBar: showsBar,
            body: const SizedBox.expand(key: bodyKey),
          ),
        ),
      ),
    );

    return closed;
  }

  Finder bar() => find.byType(AppBar);

  TextStyle titleStyle(WidgetTester tester, String title) => tester
      .widget<RichText>(
        find.descendant(of: find.text(title), matching: find.byType(RichText)),
      )
      .text
      .style!;

  testWidgets(
    'GivenAWindowOf1280By800_WhenDrawn_ThenTheBarIsBifrostsDisplayBarOnThePageInset',
    (tester) async {
      await pump(tester);

      final theme = Theme.of(tester.element(bar()));
      expect(tester.getSize(bar()).height, 96);
      expect(
        titleStyle(tester, 'Collections').fontSize,
        theme.textTheme.displayLarge!.fontSize,
      );
      expect(
        tester.getTopLeft(find.byIcon(Icons.close)).dx,
        BifrostSizes.pageInsetExpanded,
        reason: "the close button's glyph starts on the page inset",
      );
    },
  );

  testWidgets(
    'GivenACompactBar_WhenDrawn_ThenItIsMaterialsToolbarWithTheThemesTitleStyle',
    (tester) async {
      await pump(tester, compactBar: true);

      final theme = Theme.of(tester.element(bar()));
      expect(tester.getSize(bar()).height, kToolbarHeight);
      final style = titleStyle(tester, 'Collections');
      expect(style.fontSize, theme.appBarTheme.titleTextStyle!.fontSize);
      expect(style.fontWeight, theme.appBarTheme.titleTextStyle!.fontWeight);
      expect(
        tester.getTopLeft(find.byIcon(Icons.close)).dx,
        BifrostSizes.pageInsetExpanded,
      );
    },
  );

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets(
      'GivenThe${theme.brightness == Brightness.light ? 'Light' : 'Dark'}Theme'
      '_WhenDrawn_ThenTheGroundIsBifrostsBackground',
      (tester) async {
        await pump(tester, theme: theme);

        final background = theme.extension<BifrostColors>()!.background;
        final scaffold = tester.widget<Scaffold>(
          find.ancestor(
            of: find.byKey(bodyKey),
            matching: find.byType(Scaffold),
          ),
        );
        expect(scaffold.backgroundColor, background);
        expect(
          ThemeData.estimateBrightnessForColor(background),
          theme.brightness,
        );
      },
    );
  }

  // The viewers' black surround is the file's ground, not a Bifrost surface.
  testWidgets(
    'GivenAGroundOfItsOwn_WhenDrawn_ThenThePageIsOnItAndTheBarIsNot',
    (tester) async {
      const surround = PlaybackColors.standard;
      await pump(
        tester,
        compactBar: true,
        inset: false,
        background: surround.surround,
      );

      final scaffold = tester.widget<Scaffold>(
        find.ancestor(of: find.byKey(bodyKey), matching: find.byType(Scaffold)),
      );
      expect(scaffold.backgroundColor, surround.surround);
      final barSurface = tester.widget<Material>(
        find.descendant(of: bar(), matching: find.byType(Material)).first,
      );
      expect(
        barSurface.color,
        AppTheme.light.extension<BifrostColors>()!.background,
        reason: "the bar stays the application's",
      );
    },
  );

  testWidgets(
    'GivenACloseButton_WhenDrawn_ThenItKeepsTheIconAndTooltipItIsGiven',
    (tester) async {
      final closed = await pump(tester);

      final close = find.descendant(
        of: bar(),
        matching: find.widgetWithIcon(IconButton, Icons.close),
      );
      expect(close, findsOneWidget);
      expect(tester.widget<IconButton>(close).tooltip, 'Done');
      await tester.tap(close);
      expect(closed, hasLength(1));
    },
  );

  for (final compactBar in [false, true]) {
    testWidgets('GivenTheMinimumWindowWithTextAtTwiceItsSize'
        '_When${compactBar ? 'TheCompactBar' : 'TheDisplayBar'}IsDrawn'
        '_ThenItDoesNotOverflow', (tester) async {
      const title = 'A screen whose title is long enough to step down';
      await pump(
        tester,
        size: const Size(1024, 640),
        scale: 2,
        compactBar: compactBar,
        title: title,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Again',
            onPressed: () {},
          ),
        ],
      );

      expect(tester.takeException(), isNull);
      final barRect = tester.getRect(bar());
      final titleRect = tester.getRect(find.text(title));
      expect(titleRect.top, greaterThanOrEqualTo(barRect.top));
      expect(titleRect.bottom, lessThanOrEqualTo(barRect.bottom));
      expect(
        titleRect.right,
        lessThanOrEqualTo(tester.getRect(find.byIcon(Icons.refresh)).left),
      );
    });
  }

  for (final size in [const Size(1024, 640), const Size(1440, 900)]) {
    testWidgets(
      'GivenAWindowOf${size.width.round()}_WhenDrawn'
      '_ThenTheBodyIsInsetAtItsSidesSetJustUnderTheBarAndRunsToTheWindowsBottomEdge',
      (tester) async {
        await pump(tester, size: size);

        // The page inset is a horizontal padding: under the bar, which carries
        // the air above the content, the body starts as the shell's page does.
        const inset = BifrostSizes.pageInsetExpanded;
        final body = tester.getRect(find.byKey(bodyKey));
        expect(body.left, inset);
        expect(body.right, size.width - inset);
        expect(body.top, tester.getRect(bar()).bottom + BifrostSpace.s8);
        expect(body.bottom, size.height);
      },
    );
  }

  testWidgets('GivenNoInset_WhenDrawn_ThenTheBodyFillsThePageUnderTheBar', (
    tester,
  ) async {
    await pump(tester, inset: false, compactBar: true);

    final body = tester.getRect(find.byKey(bodyKey));
    expect(body.left, 0);
    expect(body.right, 1280);
    expect(body.top, tester.getRect(bar()).bottom);
    expect(body.bottom, 800);
  });

  // The video player's full screen (FR-PL-02): the bar goes, and the body
  // stays where it was, with whatever it holds.
  testWidgets('GivenAPageWhoseBarIsHidden_WhenDrawn'
      '_ThenTheBodyFillsTheWindowOnItsGroundAndKeepsItsState', (tester) async {
    final surround = PlaybackColors.standard.surround;
    await pump(tester, inset: false, compactBar: true, background: surround);
    final shown = tester.element(find.byKey(bodyKey));

    await pump(
      tester,
      inset: false,
      compactBar: true,
      background: surround,
      showsBar: false,
    );

    expect(bar(), findsNothing);
    expect(
      tester.getRect(find.byKey(bodyKey)),
      Offset.zero & const Size(1280, 800),
    );
    expect(tester.element(find.byKey(bodyKey)), same(shown));
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      surround,
    );

    await pump(tester, inset: false, compactBar: true, background: surround);

    expect(bar(), findsOneWidget);
    expect(tester.element(find.byKey(bodyKey)), same(shown));
  });
}
