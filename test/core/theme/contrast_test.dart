import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/core/theme/playback_colors.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contrast.dart';

/// One pair of colours the application composes itself: [foreground] drawn on
/// [background], and the ratio WCAG AA asks of it.
typedef _Pair = ({
  String name,
  String where,
  Color Function(ThemeData theme) foreground,
  Color Function(ThemeData theme) background,
  double minimum,
});

/// AA for text.
const double _text = 4.5;

/// AA for an icon or a control's edge.
const double _icon = 3;

BifrostColors _bifrost(ThemeData theme) => theme.extension<BifrostColors>()!;

PlaybackColors _playback(ThemeData theme) => theme.extension<PlaybackColors>()!;

/// Every pair of colours the application puts together itself rather than
/// takes whole from a Bifrost component, and where it does. A task that
/// composes a new pair adds it here.
final List<_Pair> _pairs = [
  (
    name: 'onSurround on surround',
    where:
        "the players' and viewers' words and controls on the black surround: "
        "the video's resume prompt and failure, and their outlined buttons",
    foreground: (theme) => _playback(theme).onSurround,
    background: (theme) => _playback(theme).surround,
    minimum: _text,
  ),
  for (final (surface, where, colour) in _surfaces) ...[
    (
      name: 'error on $surface',
      where: 'a failure said in a line ($where)',
      foreground: (theme) => _bifrost(theme).error,
      background: colour,
      minimum: _text,
    ),
    (
      name: 'muted on $surface',
      where: 'secondary text: hints, bylines, paths ($where)',
      foreground: (theme) => _bifrost(theme).muted,
      background: colour,
      minimum: _text,
    ),
  ],
  (
    name: 'onErrorContainer on errorContainer',
    where:
        "the video form's marking warning, the preferences' unsaved notice, "
        "the words of the editor's warning and failure banners",
    foreground: (theme) => theme.colorScheme.onErrorContainer,
    background: (theme) => theme.colorScheme.errorContainer,
    minimum: _text,
  ),
  (
    name: 'error on errorContainer',
    where:
        "the editor's Discard on its leaving banner and the fill of the video "
        "form's Mark as a movie on its marking warning (the destructive "
        "look), the icon of the editor's record-gone and disk-failure banners",
    foreground: (theme) => _bifrost(theme).error,
    background: (theme) => theme.colorScheme.errorContainer,
    minimum: _text,
  ),
  (
    name: 'warning on errorContainer',
    where:
        "the icon of the editor's leaving and changed-on-disk banners, of "
        "the video form's marking warning and of the preferences' unsaved "
        'notice',
    foreground: (theme) => _bifrost(theme).warning,
    background: (theme) => theme.colorScheme.errorContainer,
    minimum: _icon,
  ),
  (
    name: 'onSecondaryContainer on secondaryContainer',
    where:
        "the left menu's selected entry, the editor's banner, the viewers' "
        "notice (the page viewer's, the comic viewer's skipped pages), a "
        "library's run status",
    foreground: (theme) => theme.colorScheme.onSecondaryContainer,
    background: (theme) => theme.colorScheme.secondaryContainer,
    minimum: _text,
  ),
  (
    name: 'info on secondaryContainer',
    where:
        "the icon of the editor's nothing-to-save banner and of the page "
        "viewer's sandbox and script notices",
    foreground: (theme) => _bifrost(theme).info,
    background: (theme) => theme.colorScheme.secondaryContainer,
    minimum: _icon,
  ),
  (
    name: 'warning on secondaryContainer',
    where:
        "the icon of the page viewer's malformed-markup and missing-assets "
        "notices and of the comic viewer's skipped pages (ViewerNotice)",
    foreground: (theme) => _bifrost(theme).warning,
    background: (theme) => theme.colorScheme.secondaryContainer,
    minimum: _icon,
  ),
  (
    name: 'accent on errorContainer',
    where:
        "the label of an answer on the editor's warning and failure banners: "
        'Cancel (leaving), Reload (changed on disk), Dismiss (record gone, '
        "a write the disk refused); the video form's decline on its marking "
        'warning',
    foreground: (theme) => _bifrost(theme).accent,
    background: (theme) => theme.colorScheme.errorContainer,
    minimum: _text,
  ),
  (
    name: 'accent fill on errorContainer',
    where:
        "the fill of the editor's filled answers on its warning banners: "
        'Save and close (leaving), Overwrite (changed on disk)',
    foreground: (theme) => _bifrost(theme).accent,
    background: (theme) => theme.colorScheme.errorContainer,
    minimum: _icon,
  ),
  (
    name: 'onAccent on the accent fill',
    where:
        "the label of a filled button on its fill: the editor's Save, Save "
        'and close and Overwrite, and every other filled button',
    foreground: (theme) => _bifrost(theme).onAccent,
    background: (theme) => _bifrost(theme).accent,
    minimum: _text,
  ),
  (
    name: 'accent on secondaryContainer',
    where: "the label of Dismiss on the editor's nothing-to-save banner",
    foreground: (theme) => _bifrost(theme).accent,
    background: (theme) => theme.colorScheme.secondaryContainer,
    minimum: _text,
  ),
  (
    name: 'onError on error',
    where: 'the label of a destructive filled button (button_looks.dart)',
    foreground: (theme) => _bifrost(theme).onError,
    background: (theme) => _bifrost(theme).error,
    minimum: _text,
  ),
  (
    name: 'accent on surround',
    where:
        "the loading indicator on the viewers' and the video player's black "
        "surround, the image viewer's Next button's fill and the video's "
        "Resume fill on it, and the focus ring of the failure views' Rescan "
        "and the video's Start over on it (surroundOutlinedButtonStyle)",
    foreground: (theme) => _bifrost(theme).accent,
    background: (theme) => _playback(theme).surround,
    minimum: _icon,
  ),
  (
    name: 'warning on background',
    where: "the icon of the player bar's skipped-track notice, in the footer",
    foreground: (theme) => _bifrost(theme).warning,
    background: (theme) => _bifrost(theme).background,
    minimum: _icon,
  ),
  (
    name: 'fieldBorder on background',
    where:
        "the unfilled track of the player bar's seek (the theme's slider), "
        'on the footer',
    foreground: (theme) => _bifrost(theme).fieldBorder,
    background: (theme) => _bifrost(theme).background,
    minimum: _icon,
  ),
  (
    name: 'fieldBorder on surface',
    where:
        "the unfilled track of the video's seek (the theme's slider), on its "
        'controls',
    foreground: (theme) => _bifrost(theme).fieldBorder,
    background: (theme) => _bifrost(theme).surface,
    minimum: _icon,
  ),
  (
    name: 'info on the dialog',
    where:
        "the icon of a confirmation's reassuring notice on disk (the file is "
        "not affected, not removed) and of the update prompt's installing "
        'line',
    foreground: (theme) => _bifrost(theme).info,
    background: (theme) => theme.dialogTheme.backgroundColor!,
    minimum: _icon,
  ),
  (
    name: 'error on the dialog',
    where:
        "a failure's line in a dialog: the library name's refusal, the "
        "update prompt's four failures, a form's refusal",
    foreground: (theme) => _bifrost(theme).error,
    background: (theme) => theme.dialogTheme.backgroundColor!,
    minimum: _text,
  ),
  (
    name: 'warning on the dialog',
    where:
        "the icon of a confirmation's warning on disk (this cannot be "
        "undone), and of the purge's answer that no file was on disk",
    foreground: (theme) => _bifrost(theme).warning,
    background: (theme) => theme.dialogTheme.backgroundColor!,
    minimum: _icon,
  ),
  (
    name: 'onSurfaceVariant on the dialog',
    where: "the icon of a deleted record's state in its details",
    foreground: (theme) => theme.colorScheme.onSurfaceVariant,
    background: (theme) => theme.dialogTheme.backgroundColor!,
    minimum: _icon,
  ),
  (
    name: 'accent on background',
    where: "the search's highlighted term",
    foreground: (theme) => _bifrost(theme).accent,
    background: (theme) => _bifrost(theme).background,
    minimum: _text,
  ),
  (
    name: "badge's text colour on the badge",
    where: "the pin on a pinned library's icon in the left menu",
    foreground: (theme) => theme.badgeTheme.textColor!,
    background: (theme) => theme.badgeTheme.backgroundColor!,
    minimum: _icon,
  ),
  (
    name: "rail's selected icon on its indicator",
    where: "the selected entry's icon in the left menu, on its indicator",
    foreground: (theme) => theme.navigationRailTheme.selectedIconTheme!.color!,
    background: (theme) => theme.navigationRailTheme.indicatorColor!,
    minimum: _icon,
  ),
];

/// The three surfaces a line of words sits on, and where.
final List<(String, String, Color Function(ThemeData theme))> _surfaces = [
  ('background', 'the page, the footer', (theme) => _bifrost(theme).background),
  (
    'surface',
    'a dialog or menu in dark, the bars under the black surround (the '
        "video's controls, the comic's page bar, the image bar)",
    (theme) => _bifrost(theme).surface,
  ),
  (
    'container',
    "a fill on a card, the player bar's cover placeholder",
    (theme) => _bifrost(theme).container,
  ),
  (
    'card',
    "a card: Home's favourites, the bookmark form",
    (theme) => theme.cardTheme.color!,
  ),
];

/// Every colour pair the application composes reaches WCAG AA in both themes
/// (NFR-08).
void main() {
  test(
    'GivenEitherTheme_WhenThePairsTheAppComposesAreMeasured_ThenEachReachesAA',
    () {
      final failing = <String>[];
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        for (final pair in _pairs) {
          final ratio = contrastRatio(
            pair.foreground(theme),
            pair.background(theme),
          );
          if (ratio < pair.minimum) {
            failing.add(
              '${theme.brightness.name}: ${pair.name} is '
              '${ratio.toStringAsFixed(2)}:1, under ${pair.minimum}:1 '
              '(${pair.where})',
            );
          }
        }
      }

      expect(failing, isEmpty, reason: failing.join('\n'));
    },
  );

  // The pairs above compose Bifrost's accent and onAccent for the buttons'
  // colours; the buttons themselves resolve theirs from the theme (a filled
  // button from the colour scheme's primary and onPrimary, a text button
  // from Bifrost's text button theme). Pinned here once, by drawing them, so
  // that the list cannot drift from the widgets.
  testWidgets('GivenEitherTheme_WhenAFilledAndATextButtonAreDrawn'
      '_ThenTheyResolveTheColoursThePairsCompose', (tester) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final c = _bifrost(theme);
      expect(theme.colorScheme.primary, c.accent, reason: 'primary');
      expect(theme.colorScheme.onPrimary, c.onAccent, reason: 'onPrimary');

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                FilledButton(onPressed: () {}, child: const Text('Fill')),
                TextButton(onPressed: () {}, child: const Text('Text')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Color? fillOf(Type button) => tester
          .widget<Material>(
            find
                .descendant(
                  of: find.byType(button),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color;
      Color? labelOf(Type button) => tester
          .widget<RichText>(
            find.descendant(
              of: find.byType(button),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style
          ?.color;

      final brightness = theme.brightness.name;
      expect(fillOf(FilledButton), c.accent, reason: '$brightness fill');
      expect(
        labelOf(FilledButton),
        c.onAccent,
        reason: '$brightness filled label',
      );
      expect(labelOf(TextButton), c.accent, reason: '$brightness text');
    }
  });
}
