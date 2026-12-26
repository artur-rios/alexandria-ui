import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'playback_colors.dart';

/// The light and dark themes: Bifrost's, in Alexandria's own accent (IR-10,
/// FR-UX-04, FR-UX-07).
///
/// Every screen reads its colours from `Theme.of(context).colorScheme` or
/// `BifrostColors.of(context)`, its spacing and radii from Bifrost's tokens,
/// and the guard tests in `test/core/theme/` keep colour literals and local
/// restyling out of the application (BR-18).
///
/// Controls are sized for a pointer, never for touch: the application ships
/// for Linux and Windows only, and Bifrost would size them for touch under a
/// widget test, whose platform is Android.
abstract final class AppTheme {
  /// The light theme.
  static ThemeData get light => _withPlayback(
    BifrostTheme.light(accent: BifrostAccents.alexandria, touchTargets: false),
  );

  /// The dark theme.
  static ThemeData get dark => _withPlayback(
    BifrostTheme.dark(accent: BifrostAccents.alexandria, touchTargets: false),
  );

  /// Each of Bifrost's themes with the players' colours added, by the theme
  /// they were added to.
  ///
  /// Bifrost returns one instance for the same arguments (and platform), so
  /// keeping the result by that instance returns one instance too: a theme
  /// read twice is the same theme, and `MaterialApp` never animates between
  /// two equal ones.
  static final Map<ThemeData, ThemeData> _themes = Map.identity();

  /// [bifrost] with the players' surround beside its own extension: black in
  /// both brightnesses, which is not something Bifrost's colours answer
  /// (UC-19, BR-18). The one change made to a theme Bifrost built.
  static ThemeData _withPlayback(ThemeData bifrost) => _themes.putIfAbsent(
    bifrost,
    () => bifrost.copyWith(
      extensions: [...bifrost.extensions.values, PlaybackColors.standard],
    ),
  );
}
