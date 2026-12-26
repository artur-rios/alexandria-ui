import 'package:material_ui/material_ui.dart';

// The looks a button takes where it is used rather than from the theme, each
// decided here once: with the purge section's own, the only `styleFrom` of the
// application (Decision 22's named exception, `one_rule_test.dart`). A button
// that takes one keeps its type: only its colours change.

/// An outlined button whose label, glyph and edge are all [foreground].
///
/// For a button drawn on the viewers' black surround (`PlaybackColors`), the
/// application's own artwork and no surface of Bifrost's, where the theme's
/// label (the text colour) is near-black on black in the light theme: pass
/// the surround's `onSurround` (Decision 6). Its edge is [foreground] in
/// every state; it is meant for a button that is never disabled.
ButtonStyle outlinedButtonIn(Color foreground) => OutlinedButton.styleFrom(
  foregroundColor: foreground,
  side: BorderSide(color: foreground),
);
