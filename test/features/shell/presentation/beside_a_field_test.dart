import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/shell/presentation/beside_a_field.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/dialog_page_checks.dart';

/// A button beside a one-line field stands centre to centre with the field's
/// box, at every text size, and stays there when an error line shows under
/// the box.
void main() {
  /// A field and a button in a row, as the list pages lay them out.
  Widget row({String? error}) => MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(BifrostSpace.s40),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                decoration: InputDecoration(
                  labelText: 'Name',
                  errorText: error,
                ),
              ),
            ),
            const SizedBox(width: BifrostSpace.s16),
            BesideAField(
              child: FilledButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.add),
                label: const Text('Create'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Rect drawn(WidgetTester tester) => tester.getRect(
    find
        .descendant(
          of: find.byType(FilledButton),
          matching: find.byType(Material),
        )
        .first,
  );

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('GivenTextAt${scale}x_WhenAButtonIsBesideAField'
        '_ThenItIsCentredOnTheFieldsBox', (tester) async {
      scaleTheText(tester, scale);
      await tester.pumpWidget(row());

      final box = tester.getRect(find.byType(TextField));
      expect(
        (drawn(tester).center.dy - box.center.dy).abs(),
        lessThanOrEqualTo(1),
        reason: 'button ${drawn(tester)}, field $box',
      );
    });

    testWidgets('GivenTextAt${scale}x_WhenTheFieldShowsAnError'
        '_ThenTheButtonStaysCentredOnItsBox', (tester) async {
      scaleTheText(tester, scale);
      await tester.pumpWidget(row());
      final box = tester.getRect(find.byType(TextField));

      await tester.pumpWidget(row(error: 'A name is needed'));

      expect(
        tester.getRect(find.byType(TextField)).height,
        greaterThan(box.height),
        reason: 'the error line is under the box',
      );
      expect(
        (drawn(tester).center.dy - box.center.dy).abs(),
        lessThanOrEqualTo(1),
        reason: 'button ${drawn(tester)}, field box $box',
      );
    });
  }

  testWidgets('GivenAButtonBesideAField_WhenItsTapBoxIsTallerThanTheField'
      '_ThenItIsStillPressed', (tester) async {
    var pressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(child: TextField()),
              BesideAField(
                child: FilledButton(
                  onPressed: () => pressed++,
                  child: const Text('Create'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Create'));

    expect(pressed, 1);
  });
}
