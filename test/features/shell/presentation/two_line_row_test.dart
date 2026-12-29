import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/shell/presentation/two_line_row.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A row that names something, with a small line under it: one height for
/// every row of a list, whatever each says.
void main() {
  const long =
      'A name long enough to be cut at the end of its row, and then some '
      'more words so that no window is wide enough to hold it on one line';

  /// Pumps [rows] as a list 600 px wide, text at [scale].
  Future<void> pump(
    WidgetTester tester,
    List<Widget> rows, {
    double scale = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Center(
              child: SizedBox(width: 600, child: ListView(children: rows)),
            ),
          ),
        ),
      ),
    ),
  );

  TwoLineRow row(String name, {String? line, String? beside}) => TwoLineRow(
    leading: const Icon(Icons.insert_drive_file_outlined),
    name: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
    line: line,
    beside: beside,
    trailing: const Icon(Icons.info_outline),
    onTap: () {},
  );

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
      'GivenRowsWithAndWithoutALineAndLongWords_WhenListedAtText${scale}x'
      '_ThenEveryRowIsTheListsOneHeight',
      (tester) async {
        await pump(tester, [
          row('Short'),
          row('Short', line: 'A line'),
          row(long, line: long),
          row(long, beside: long, line: long),
        ], scale: scale);

        final tiles = find.byType(ListTile);
        expect(tiles, findsNWidgets(4));
        final heights = {
          for (var i = 0; i < 4; i++) tester.getSize(tiles.at(i)).height,
        };
        expect(heights, hasLength(1));
        final height = heights.single;
        final context = tester.element(tiles.first);
        expect(height, TwoLineRow.heightIn(context));
        expect(height, TwoLineRow.heightIn(context, beside: true));
        expect(height, greaterThanOrEqualTo(TwoLineRow.height));
        if (scale > 1) expect(height, greaterThan(TwoLineRow.height));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'GivenTheTheme_WhenTheHeightIsMeasured_ThenItIsANameLineOverASmallLineBetweenTheRowsPadding',
    (tester) async {
      await pump(tester, [row('Short')]);
      final context = tester.element(find.byType(ListTile));
      final tile = ListTileTheme.of(context);
      double line(TextStyle style) => style.fontSize! * style.height!;

      expect(TwoLineRow.height, BifrostSizes.row);
      expect(
        TwoLineRow.heightIn(context),
        [
          TwoLineRow.height,
          line(tile.titleTextStyle!) +
              line(tile.subtitleTextStyle!) +
              2 * BifrostSpace.s8,
        ].reduce((a, b) => a > b ? a : b),
      );
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets('GivenTextAt${scale}x_WhenTheSmallLineIsMeasured'
        '_ThenItIsTheSmallStylesLineAtThatSizeAndARowHoldsIt', (tester) async {
      await pump(tester, [row('Short', line: 'A line')], scale: scale);
      final context = tester.element(find.byType(ListTile));
      final small = ListTileTheme.of(context).subtitleTextStyle!;
      final title = ListTileTheme.of(context).titleTextStyle!;

      expect(
        TwoLineRow.smallLineIn(context),
        scale * small.fontSize! * small.height!,
      );
      // The row is built on it: a name's line over a small line.
      expect(
        TwoLineRow.heightIn(context),
        [
          TwoLineRow.height,
          scale * title.fontSize! * title.height! +
              TwoLineRow.smallLineIn(context) +
              2 * BifrostSpace.s8,
        ].reduce((a, b) => a > b ? a : b),
      );
      // And it is the drawn line's height.
      expect(
        tester.getSize(find.text('A line')).height,
        TwoLineRow.smallLineIn(context),
      );
    });
  }

  testWidgets(
    'GivenALongNameALineAndWordsBeside_WhenDrawn_ThenEachIsOneLineCutWithAnEllipsis',
    (tester) async {
      await pump(tester, [row(long, beside: long, line: long)]);

      final texts = tester.widgetList<Text>(
        find.descendant(of: find.byType(ListTile), matching: find.byType(Text)),
      );
      expect(texts, hasLength(3));
      for (final text in texts) {
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
      }
      final name = tester.getRect(find.text(long).at(0));
      final beside = tester.getRect(find.text(long).at(1));
      final line = tester.getRect(find.text(long).at(2));
      expect(beside.left, greaterThan(name.right), reason: 'beside the name');
      expect(line.top, greaterThanOrEqualTo(name.bottom), reason: 'under it');
    },
  );

  testWidgets(
    'GivenALineAndWordsBeside_WhenDrawn_ThenBothAreTheSmallStyleInTheMutedColour',
    (tester) async {
      await pump(tester, [row('Name', beside: 'Beside', line: 'Under')]);
      final context = tester.element(find.byType(ListTile));
      final muted = BifrostColors.of(context).muted;
      final small = Theme.of(context).textTheme.bodySmall!;

      for (final words in ['Beside', 'Under']) {
        final drawn = tester
            .widget<RichText>(
              find.descendant(
                of: find.text(words),
                matching: find.byType(RichText),
              ),
            )
            .text
            .style!;
        expect(drawn.fontSize, small.fontSize, reason: words);
        expect(drawn.color, muted, reason: words);
      }
    },
  );

  testWidgets('GivenARow_WhenItIsTapped_ThenItsActionRuns', (tester) async {
    var tapped = 0;
    await pump(tester, [
      TwoLineRow(
        leading: const Icon(Icons.bookmark_outline),
        name: const Text('Name'),
        onTap: () => tapped++,
      ),
    ]);

    await tester.tap(find.text('Name'));

    expect(tapped, 1);
  });
}
