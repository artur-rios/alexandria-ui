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
    where: "the players' and viewers' words and controls on the black surround",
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
        "the editor's conflict banner, the comic viewer's notice",
    foreground: (theme) => theme.colorScheme.onErrorContainer,
    background: (theme) => theme.colorScheme.errorContainer,
    minimum: _text,
  ),
  (
    name: 'onSecondaryContainer on secondaryContainer',
    where:
        "the left menu's selected entry, the editor's banner, the page "
        "viewer's notice, a library's run status",
    foreground: (theme) => theme.colorScheme.onSecondaryContainer,
    background: (theme) => theme.colorScheme.secondaryContainer,
    minimum: _text,
  ),
  (
    name: 'accent on background',
    where: "the search's highlighted term",
    foreground: (theme) => theme.colorScheme.primary,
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
  ('background', 'the page', (theme) => _bifrost(theme).background),
  ('surface', 'a dialog or menu in dark', (theme) => _bifrost(theme).surface),
  ('container', 'a fill on a card', (theme) => _bifrost(theme).container),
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
}
