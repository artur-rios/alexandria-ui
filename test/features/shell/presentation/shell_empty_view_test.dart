import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_empty_view.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// An empty state that is one sentence with no title.
void main() {
  const sentence = 'Nothing in this folder.';

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    ThemeData? theme,
    double scale = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: child),
        ),
      ),
    ),
  );

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets(
      'GivenASentenceIn${theme.brightness == Brightness.light ? 'Light' : 'Dark'}'
      '_WhenDrawn_ThenItIsTheBodyStyleInTheTextColourAndNotAHeading',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await pump(
          tester,
          const ShellEmptyView(message: sentence),
          theme: theme,
        );

        final drawn = tester
            .widget<RichText>(
              find.descendant(
                of: find.text(sentence),
                matching: find.byType(RichText),
              ),
            )
            .text
            .style!;
        final body = theme.textTheme.bodyLarge!;
        expect(drawn.fontSize, body.fontSize);
        expect(drawn.fontWeight, body.fontWeight);
        expect(drawn.color, theme.extension<BifrostColors>()!.text);
        expect(
          tester.widget<Text>(find.text(sentence)).textAlign,
          TextAlign.center,
        );
        expect(
          tester.getSemantics(find.text(sentence)),
          isSemantics(label: sentence, isHeader: false),
        );
        expect(
          tester.getSize(find.text(sentence)).width,
          lessThanOrEqualTo(BifrostSizes.formMax),
        );
        semantics.dispose();
      },
    );
  }

  testWidgets(
    'GivenAnIconAndAnAction_WhenDrawn_ThenTheIconTheSentenceAndTheActionAreInThatOrder',
    (tester) async {
      await pump(
        tester,
        ShellEmptyView(
          message: sentence,
          icon: Icons.folder_outlined,
          action: FilledButton(onPressed: () {}, child: const Text('Go')),
        ),
      );
      final colors = AppTheme.light.extension<BifrostColors>()!;

      // The icon as Bifrost's empty state draws its own: muted, in a disc of
      // the container tone.
      final disc = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).shape == BoxShape.circle &&
            (widget.decoration as BoxDecoration).color == colors.container,
      );
      expect(disc, findsOneWidget);
      expect(tester.getSize(disc), const Size.square(BifrostSizes.control));
      expect(
        tester
            .widget<Icon>(
              find.descendant(of: disc, matching: find.byType(Icon)),
            )
            .color,
        colors.muted,
      );

      final icon = tester.getRect(disc);
      final words = tester.getRect(find.text(sentence));
      final action = tester.getRect(find.byType(FilledButton));
      expect(words.top - icon.bottom, BifrostSpace.s12);
      expect(action.top - words.bottom, BifrostSpace.s16);
    },
  );

  testWidgets(
    'GivenTextAtTwiceItsSizeInA200PixelBox_WhenInShellStateScroll_ThenItScrollsAndNothingOverflows',
    (tester) async {
      await pump(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 200,
            child: ShellStateScroll(
              child: ShellEmptyView(
                message:
                    'Nothing under this folder has been indexed yet. Scan '
                    'the library from its menu, and what it holds will '
                    'appear here.',
                icon: Icons.folder_outlined,
                action: FilledButton(onPressed: () {}, child: const Text('Go')),
              ),
            ),
          ),
        ),
        scale: 2,
      );

      expect(tester.takeException(), isNull);
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scroll.position.maxScrollExtent, greaterThan(0));

      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(FilledButton)).bottom,
        lessThanOrEqualTo(200),
        reason: 'the action is reached by scrolling',
      );
    },
  );
}
