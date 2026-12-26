import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/shell/presentation/folding_head.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The part of a page above its list, which scrolls by itself, with its bar
/// showing, where it is taller than the room it is given.
void main() {
  /// A head of [height] in [room] px above a list.
  Widget page({required double height, double room = 200}) => MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: room),
            child: FoldingHead(
              child: SizedBox(height: height, child: const Text('The form')),
            ),
          ),
          Expanded(child: ListView(children: const [Text('The list')])),
        ],
      ),
    ),
  );

  ScrollableState headScroll(WidgetTester tester) => tester.state(
    find.descendant(
      of: find.byType(FoldingHead),
      matching: find.byType(Scrollable),
    ),
  );

  testWidgets('GivenAHeadTallerThanItsRoom_WhenDrawn'
      '_ThenItScrollsWithItsBarShowing', (tester) async {
    await tester.pumpWidget(page(height: 500));

    expect(tester.getSize(find.byType(FoldingHead)).height, 200);
    expect(headScroll(tester).position.maxScrollExtent, 300);
    final bar = tester.widget<Scrollbar>(
      find.descendant(
        of: find.byType(FoldingHead),
        matching: find.byType(Scrollbar),
      ),
    );
    expect(bar.thumbVisibility, isTrue);
    expect(
      find.descendant(
        of: find.byType(FoldingHead),
        matching: find.byType(Scrollbar),
      ),
      findsOneWidget,
      reason: "the head's bar is its only one",
    );
  });

  testWidgets('GivenAHeadThatFits_WhenDrawn_ThenItHasNothingToScroll', (
    tester,
  ) async {
    await tester.pumpWidget(page(height: 120));

    expect(tester.getSize(find.byType(FoldingHead)).height, 120);
    expect(headScroll(tester).position.maxScrollExtent, 0);
  });

  testWidgets('GivenAHeadAboveAList_WhenDrawn'
      '_ThenTheHeadIsNeverThePrimaryScroll', (tester) async {
    await tester.pumpWidget(page(height: 500));

    final view = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: find.byType(FoldingHead),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(view.primary, isFalse);
  });
}
