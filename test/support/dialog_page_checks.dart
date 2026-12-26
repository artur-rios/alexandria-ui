import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/dialog_page.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_empty_view.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What every list page drawn as a `DialogPage` is checked for: the six
/// screens the Library menu and Manage libraries open as full-screen dialogs.
///
/// [screen] is the screen's own widget type (`CollectionsScreen`, …); every
/// finder is scoped to it, since the shell behind the dialog lists the same
/// names and draws the same icons.
extension DialogPageChecks on WidgetTester {
  /// [finder], but only inside [screen].
  Finder inPage(Type screen, Finder finder) =>
      find.descendant(of: find.byType(screen), matching: finder);

  /// Expects [screen] to be shown in a full-screen dialog over the whole
  /// window, as a `DialogPage` whose bar carries the close button with
  /// [closeTooltip].
  void expectAFullScreenDialogPage(
    Type screen, {
    required String closeTooltip,
  }) {
    final dialog = find.ancestor(
      of: find.byType(screen),
      matching: find.byType(Dialog),
    );
    expect(dialog, findsOneWidget);
    expect(
      getRect(dialog),
      Offset.zero & view.physicalSize / view.devicePixelRatio,
      reason: 'a full-screen dialog covers the window',
    );
    final page = inPage(screen, find.byType(DialogPage));
    expect(page, findsOneWidget);
    final close = find.descendant(
      of: find.descendant(of: page, matching: find.byType(AppBar)),
      matching: find.widgetWithIcon(IconButton, Icons.close),
    );
    expect(close, findsOneWidget);
    expect(widget<IconButton>(close).tooltip, closeTooltip);
  }

  /// Leaves [screen] by Escape, or by its close button with [closeTooltip],
  /// and expects it gone with nothing else open over the shell.
  Future<void> expectLeftBy(
    Type screen, {
    required bool escape,
    required String closeTooltip,
  }) async {
    expect(find.byType(screen), findsOneWidget);
    if (escape) {
      await sendKeyEvent(LogicalKeyboardKey.escape);
    } else {
      await tap(inPage(screen, find.byTooltip(closeTooltip)));
    }
    await pumpAndSettle();

    expect(find.byType(screen), findsNothing);
    expect(find.byType(DialogPage), findsNothing);
  }

  /// Expects every one of [rows] to be one height, at least a row's.
  void expectOneHeight(Finder rows, {required int count}) {
    expect(rows, findsNWidgets(count));
    final heights = {
      for (var i = 0; i < count; i++) getSize(rows.at(i)).height,
    };
    expect(heights, hasLength(1), reason: 'every row is one height');
    expect(heights.single, greaterThanOrEqualTo(BifrostSizes.row));
  }

  /// Expects the list's empty state in [screen] to be the one-sentence
  /// `ShellEmptyView` saying [message], inside `ShellStateScroll`, and not
  /// Bifrost's titled state.
  void expectTheOneSentenceEmptyView(Type screen, String message) {
    final view = inPage(screen, find.byType(ShellEmptyView));
    expect(view, findsOneWidget);
    expect(widget<ShellEmptyView>(view).message, message);
    expect(
      find.ancestor(of: view, matching: find.byType(ShellStateScroll)),
      findsOneWidget,
    );
    expect(inPage(screen, find.byType(BifrostEmptyState)), findsNothing);
  }

  /// Scrolls [screen]'s list to its end and expects [lastRow] to end 24 px
  /// above the bottom edge of the page's body, inside [within] where given
  /// (a dialog that is not the whole window).
  Future<void> expectTheLastRowEnds24PixelsAboveTheBody(
    Type screen,
    Finder lastRow, {
    Finder? within,
  }) async {
    // The page's last vertical scrollable that is not a text's own (a
    // selectable text scrolls inside itself): its list, under any head that
    // scrolls.
    final lists =
        inPage(
          screen,
          find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        ).evaluate().where(
          (scrollable) =>
              scrollable.findAncestorWidgetOfExactType<EditableText>() == null,
        );
    final list = (lists.last as StatefulElement).state as ScrollableState;
    expect(list.position.maxScrollExtent, greaterThan(0));
    list.position.jumpTo(list.position.maxScrollExtent);
    await pumpAndSettle();

    final body = within ?? inPage(screen, find.byType(Scaffold)).first;
    expect(getRect(body).bottom - getRect(lastRow).bottom, BifrostSpace.s24);
  }

  /// Expects [button], beside [screen]'s name field, to stand centre to
  /// centre with the field's box (its outline: the field shows no error
  /// line here), within a pixel. The button's drawn box is its `Material`,
  /// inside the larger box it takes taps in.
  void expectTheButtonCentredOnTheField(Type screen, Finder button) {
    final box = getRect(inPage(screen, find.byType(TextField)).first);
    final drawn = getRect(
      find.descendant(of: button, matching: find.byType(Material)).first,
    );
    expect(
      (drawn.center.dy - box.center.dy).abs(),
      lessThanOrEqualTo(1),
      reason: 'button $drawn, field $box',
    );
  }

  /// Expects the first two of [cards] to stand `BifrostSpace.s8` apart.
  void expectTheCardsApart(Finder cards) {
    expect(cards, findsAtLeastNWidgets(2));
    expect(
      getRect(cards.at(1)).top - getRect(cards.at(0)).bottom,
      BifrostSpace.s8,
    );
  }

  /// Expects [message] in [screen] to be drawn as a failure's line: an
  /// `IconBesideText` with the error icon, in the theme's error colour.
  void expectAFailuresLine(Type screen, String message) {
    final line = inPage(screen, find.widgetWithText(IconBesideText, message));
    expect(line, findsOneWidget);
    final error = BifrostColors.of(element(line)).error;
    final icon = widget<Icon>(
      find.descendant(of: line, matching: find.byType(Icon)),
    );
    expect(icon.icon, Icons.error_outline);
    expect(icon.color, error);
    final words = widget<RichText>(
      find.descendant(of: line, matching: find.byType(RichText)).last,
    );
    expect(words.text.style?.color, error);
  }

  /// Expects [message] in [screen] to be drawn as a line that is not a
  /// failure: an `IconBesideText` with [icon] in [iconColour], beside words
  /// in [wordsColour] (the surface's own text colour), at [iconSize].
  void expectALine(
    Type screen,
    String message, {
    required IconData icon,
    required Color iconColour,
    required Color wordsColour,
    double iconSize = BifrostSpace.s20,
  }) {
    final line = inPage(screen, find.widgetWithText(IconBesideText, message));
    expect(line, findsOneWidget);
    final drawn = widget<Icon>(
      find.descendant(of: line, matching: find.byType(Icon)),
    );
    expect(drawn.icon, icon);
    expect(drawn.color, iconColour);
    expect(drawn.size, iconSize);
    final words = widget<RichText>(
      find.descendant(of: line, matching: find.byType(RichText)).last,
    );
    expect(words.text.style?.color, wordsColour);
  }
}

/// Sets the text to [scale] times its size until the test ends.
void scaleTheText(WidgetTester tester, double scale) {
  if (scale == 1) return;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
