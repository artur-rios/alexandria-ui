import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A way out of a dialog that is not one of its buttons.
enum WayOut {
  /// A tap on the barrier around the dialog, near the window's corner.
  barrier('Barrier'),

  /// The Escape key.
  escape('Escape');

  const WayOut(this.label);

  /// How a test's name says it.
  final String label;
}

/// Leaves the topmost dialog by [way], and lets it close.
Future<void> leaveBy(WidgetTester tester, WayOut way) async {
  switch (way) {
    case WayOut.barrier:
      // A corner of the window: outside a centred dialog, on its barrier.
      await tester.tapAt(const Offset(4, 4));
    case WayOut.escape:
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  }
  await tester.pumpAndSettle();
}

/// Whether the keyboard's focus is on the button whose label [label] finds.
bool buttonHasTheFocus(WidgetTester tester, Finder label) =>
    Focus.of(tester.element(label)).hasPrimaryFocus;

/// Whether the keyboard's focus is in the text field [field] finds, or in
/// the first of them.
bool fieldHasTheFocus(WidgetTester tester, Finder field) => tester
    .widget<EditableText>(
      find.descendant(of: field, matching: find.byType(EditableText)).first,
    )
    .focusNode
    .hasFocus;
