import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/playback_colors.dart';

// The looks a button takes where it is used rather than from the theme, each
// decided here once: the destructive look (Decision 19) and the outlined
// button on the viewers' black surround (Decision 6). With the purge
// section's own destructive look, these are the application's only
// `styleFrom`s, each a named exception in `one_rule_test.dart`. A button
// that takes one keeps its type: only its colours change.

/// Which of Material's buttons a look is built for: each draws its colours
/// in its own places.
enum ButtonKind {
  /// A `FilledButton`: its fill and its label.
  filled,

  /// An `OutlinedButton`: its label and glyph.
  outlined,

  /// A `TextButton`: its label and glyph.
  text,
}

/// The look of a button of [kind] that deletes, removes, discards or stops
/// something (Decision 19): Bifrost's `error` where the theme puts the
/// accent, and `onError` on that fill.
///
/// Only on the one button of a choice that loses something. Where two
/// buttons side by side each lose something (the editor's Reload and
/// Overwrite), neither takes it: the banner above them is the warning.
/// Disabled, a button keeps the theme's disabled colours. Every pair this
/// composes is in `contrast_test.dart`.
ButtonStyle destructiveButtonStyle(BuildContext context, ButtonKind kind) {
  final colours = BifrostColors.of(context);

  return switch (kind) {
    ButtonKind.filled => FilledButton.styleFrom(
      backgroundColor: colours.error,
      foregroundColor: colours.onError,
    ),
    ButtonKind.outlined => OutlinedButton.styleFrom(
      foregroundColor: colours.error,
    ),
    ButtonKind.text => TextButton.styleFrom(foregroundColor: colours.error),
  };
}

/// The look of an outlined button drawn on the viewers' and the video
/// player's black surround, and of nothing else: its label, glyph and edge
/// are the surround's own `onSurround` (`PlaybackColors`).
///
/// The fourth named exception to the one rule (`one_rule_test.dart`). The
/// surround is the application's own artwork, black in both themes, and no
/// surface of Bifrost's: there the theme's label (the text colour) is
/// near-black on black in the light theme (Decision 6). Its edge is
/// `onSurround` in every state; it is meant for a button that is never
/// disabled (the failure views' Rescan, the video's Start over).
ButtonStyle surroundOutlinedButtonStyle(BuildContext context) {
  final foreground = context.playbackColors.onSurround;

  return OutlinedButton.styleFrom(
    foregroundColor: foreground,
    side: BorderSide(color: foreground),
  );
}
