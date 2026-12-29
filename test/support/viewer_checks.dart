import 'package:alexandria_ui/core/theme/playback_colors.dart';
import 'package:alexandria_ui/features/shell/presentation/dialog_page.dart';
import 'package:alexandria_ui/features/viewers/presentation/viewer_failure_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'contrast.dart';
import 'dialog_page_checks.dart';

/// What the viewers and the editor are checked for: full-screen dialogs whose
/// content is the file itself.
extension ViewerChecks on WidgetTester {
  /// Expects [screen] to be a full-screen `DialogPage` with Material's
  /// toolbar height and no inset, whose bar carries [title] and the close
  /// button with [closeTooltip] (Decision 21).
  void expectACompactViewerBar(
    Type screen, {
    required String title,
    required String closeTooltip,
  }) {
    expectAFullScreenDialogPage(screen, closeTooltip: closeTooltip);
    final page = widget<DialogPage>(inPage(screen, find.byType(DialogPage)));
    expect(page.compactBar, isTrue, reason: 'the file is the content');
    expect(page.inset, isFalse, reason: 'the file fills the page');

    final bar = inPage(screen, find.byType(AppBar));
    expect(getSize(bar).height, kToolbarHeight);
    expect(
      find.descendant(of: bar, matching: find.text(title)),
      findsOneWidget,
    );
  }

  /// The colour the nearest painted surface around [inside] fills with (a
  /// `Material`, or the `ColoredBox` a coloured `Container` builds): a bar's
  /// or a strip's.
  Color surfaceAround(Finder inside) {
    Color? found;
    element(inside).visitAncestorElements((ancestor) {
      final colour = switch (ancestor.widget) {
        Material(:final color) => color,
        ColoredBox(:final color) => color,
        _ => null,
      };
      if (colour != null && colour.a > 0) found = colour;
      return found == null;
    });
    return found!;
  }

  /// The colour [screen]'s page is drawn on: the ground of its outermost
  /// `Scaffold`.
  Color groundOf(Type screen) => widget<Scaffold>(
    inPage(screen, find.byType(Scaffold)).first,
  ).backgroundColor!;

  /// The colour the words of the `Text` [text] are drawn in.
  Color wordsColourOf(Finder text) => widget<RichText>(
    find.descendant(of: text, matching: find.byType(RichText)).first,
  ).text.style!.color!;

  /// Measures [screen]'s `ViewerFailureView` against the surround it is
  /// drawn on: its message at 4.5:1, its icon and its re-scan button's
  /// label, glyph and edge at 3:1 (Decision 6). Returns every measure,
  /// failing or not, so a failure says what was measured.
  Map<String, double> measureTheFailureViewOnTheSurround(
    Type screen, {
    required String message,
    required String rescan,
  }) {
    final surround = Theme.of(
      element(find.byType(screen)),
    ).extension<PlaybackColors>()!.surround;

    final view = inPage(screen, find.byType(ViewerFailureView));
    expect(view, findsOneWidget);
    Finder inView(Finder finder) => find.descendant(of: view, matching: finder);

    final button = inView(find.byType(OutlinedButton));
    final edge =
        (widget<Material>(
                  find
                      .descendant(of: button, matching: find.byType(Material))
                      .first,
                ).shape!
                as OutlinedBorder)
            .side
            .color;
    final icons = widgetList<Icon>(inView(find.byType(Icon))).toList();

    return {
      'message': contrastRatio(
        wordsColourOf(inView(find.text(message))),
        surround,
      ),
      // The state's icon, above the words: the first.
      'icon': contrastRatio(
        wordsColourOf(find.byWidget(icons.first)),
        surround,
      ),
      'button label': contrastRatio(
        wordsColourOf(inView(find.text(rescan))),
        surround,
      ),
      'button glyph': contrastRatio(
        wordsColourOf(find.byWidget(icons.last)),
        surround,
      ),
      'button edge': contrastRatio(edge, surround),
    };
  }
}

/// Expects every measure of [measured] to reach AA: 4.5:1 for the message,
/// 3:1 for the rest.
void expectAAOnTheSurround(Map<String, double> measured) {
  final failing = [
    for (final MapEntry(key: what, value: ratio) in measured.entries)
      if (ratio < (what == 'message' ? 4.5 : 3)) what,
  ];
  expect(
    failing,
    isEmpty,
    reason: [
      for (final MapEntry(key: what, value: ratio) in measured.entries)
        '$what: ${ratio.toStringAsFixed(2)}:1',
    ].join(', '),
  );
}
