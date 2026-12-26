import 'dart:async';

import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/form_dialog_content.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The content of a form dialog (Decision 20).
void main() {
  /// Opens Bifrost's dialog holding [child] in a [FormDialogContent], in a
  /// window of [size].
  Future<void> open(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1280, 800),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => unawaited(
              showBifrostDialogRoute<void>(
                context: context,
                builder: (context) => BifrostDialogLayout(
                  title: 'A form',
                  content: FormDialogContent(child: child),
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  /// The dialog's own surface.
  Finder surface() => find
      .descendant(of: find.byType(AlertDialog), matching: find.byType(Material))
      .first;

  testWidgets(
    'GivenAShortContent_WhenItIsAFormDialogs_ThenTheDialogIs560Wide',
    (tester) async {
      await open(tester, const Text('One line.'));

      expect(tester.getSize(surface()).width, BifrostSizes.dialogMax);
    },
  );

  testWidgets('GivenAStateViewCentredInItsRoom_WhenItIsAFormDialogs'
      '_ThenItIsDrawnAndTheDialogIs560Wide', (tester) async {
    // The failure every operation shows reads its room as it is laid out,
    // which Material's AlertDialog cannot measure beforehand.
    await open(tester, ShellFailureView(onRetry: () {}));

    expect(tester.takeException(), isNull);
    expect(find.byType(ShellFailureView), findsOneWidget);
    expect(tester.getSize(surface()).width, BifrostSizes.dialogMax);
  });

  testWidgets('GivenAContentTallerThanTheWindow_WhenItIsAFormDialogs'
      '_ThenItKeepsItsHeightAndScrollsInTheDialog', (tester) async {
    await open(
      tester,
      const SizedBox(height: 2000, child: Placeholder()),
      size: const Size(1024, 640),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Placeholder)).height, 2000);
    expect(tester.getSize(surface()).height, lessThanOrEqualTo(640));
    final scrollable = find.ancestor(
      of: find.byType(Placeholder),
      matching: find.byType(Scrollable),
    );
    expect(
      tester.state<ScrollableState>(scrollable.first).position.maxScrollExtent,
      greaterThan(0),
    );
  });
}
