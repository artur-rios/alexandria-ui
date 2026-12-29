import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Bifrost's one rule (`docs/adopting.md` in Bifrost): the application changes
/// its look through the theme and the shared widgets, never by restyling a
/// Material widget where it is used. Spacing and radii come from Bifrost's
/// tokens, not from a scale of the application's own.
///
/// Four exceptions are named, each in one place: Decision 22's three, the
/// theme adding the players' colours beside Bifrost's own, the menu bar lying
/// flat in the page's bar, and a button that destroys something taking the
/// error colours; and a fourth, the outlined button drawn on the viewers'
/// black surround taking the surround's `onSurround` (Decision 6). The last
/// two are the only `styleFrom`s, both built in one file listed below.
///
/// What this guard does not catch is the same rule: restyling at the use site
/// through `InputDecoration(border:)`, `VisualDensity` or an inline
/// `TextStyle(color:)` (the text editor's source pane is the named case).
void main() {
  /// Every `styleFrom(` the application is allowed, and why. Bifrost's theme
  /// has no destructive style yet, so a button that deletes, removes,
  /// discards or stops something takes `error` and `onError` itself
  /// (Decision 19), from the one place that builds that look; and the
  /// outlined button drawn on the viewers' black surround, which is the
  /// application's own artwork and not a Bifrost surface (Decision 6), takes
  /// the surround's `onSurround` from that same place, and no other button
  /// does.
  const styleFromAllowed = <String, String>{
    'lib/features/shell/presentation/button_looks.dart':
        "two looks: the destructive one of every caller (the editor's "
        "Discard, the confirmation's confirm button, the purge on disk, "
        "the video form's Mark as a movie), "
        "and the outlined button on the viewers' and the video player's "
        "black surround (the failure views' Rescan, the video's Start "
        "over), in the surround's onSurround",
  };

  /// What no file may write, and why.
  ///
  /// Nothing in `lib/` had to be exempted from these when they were widened
  /// to every way of restyling a subtree: the application's own theme is
  /// `BifrostTheme.light(` and `.dark(` (a named constructor, not a
  /// `…Theme(` widget), and its one `copyWith` is on Bifrost's theme by name,
  /// which the confined pattern below allows in `app_theme.dart` alone.
  final forbidden = <String, RegExp>{
    'a ButtonStyle built by hand': RegExp(r'\bButtonStyle\s*\('),
    // `Theme` cannot be built without `data`, wherever it is passed.
    'a theme overridden for a subtree': RegExp(r'\bTheme\s*\('),
    // FilledButtonTheme, ListTileTheme, IconButtonTheme, IconTheme and the
    // rest of their kind, built or merged.
    'a component theme overridden for a subtree': RegExp(
      r'\b[A-Z]\w*Theme\s*(?:\.\s*merge\s*)?\(',
    ),
    // ThemeData and every component's …ThemeData, built or derived.
    'a ThemeData built by hand': RegExp(r'\b\w*ThemeData\s*(?:\.\s*\w+\s*)?\('),
    'the ambient theme changed and passed on': RegExp(
      r'(?:\bTheme\s*\.\s*of\s*\([^)]*\)|\btheme)\s*\.\s*copyWith\s*\(',
    ),
    "the old spacing scale (Bifrost's BifrostSpace replaces it)": RegExp(
      r'\bAppSpacing\b',
    ),
    "the old radii (Bifrost's BifrostRadius replaces them)": RegExp(
      r'\bAppRadius\b',
    ),
  };

  /// What one named file may write, and only it.
  final confined = <String, (RegExp, Set<String>)>{
    'extensions added to a theme': (
      RegExp(r'\.copyWith\s*\(\s*extensions\s*:'),
      {'lib/core/theme/app_theme.dart'},
    ),
    'a MenuStyle built by hand': (
      RegExp(r'\bMenuStyle\s*\('),
      {'lib/features/shell/presentation/shell_menu_bar.dart'},
    ),
    'a button styled by hand': (
      RegExp(r'\bstyleFrom\s*\('),
      styleFromAllowed.keys.toSet(),
    ),
  };

  const generatedSuffixes = <String>[
    '.freezed.dart',
    '.g.dart',
    'alexandria_bindings.dart',
  ];

  /// The application's own sources, each with its comments taken out, by its
  /// path from the repository's root.
  Map<String, String> sources() => {
    for (final entity in Directory('lib').listSync(recursive: true))
      if (entity is File && entity.path.endsWith('.dart'))
        if (entity.path.replaceAll(r'\', '/') case final path
            when !generatedSuffixes.any(path.endsWith) &&
                !path.contains('/l10n/generated/'))
          path: entity
              .readAsLinesSync()
              .where((line) => !line.trimLeft().startsWith('//'))
              .join('\n'),
  };

  test(
    'GivenEachWayOfRestylingASubtree_WhenItIsWritten_ThenAForbiddenPatternCatchesIt',
    () {
      // What the scan below is for: a pattern that misses one of these lets
      // it into `lib/` unnoticed.
      const samples = <String>[
        'ButtonStyle(backgroundColor: x)',
        'Theme(data: theme, child: x)',
        'Theme(key: k, data: theme, child: x)',
        'Theme(\n  key: k,\n  data: theme,\n  child: x,\n)',
        'FilledButtonTheme(data: d, child: x)',
        'ListTileTheme(dense: true, child: x)',
        'IconButtonTheme(data: d, child: x)',
        'IconTheme(data: d, child: x)',
        'ListTileTheme.merge(dense: true, child: x)',
        'ThemeData(useMaterial3: true)',
        'ThemeData.light()',
        'ThemeData.dark()',
        'ThemeData.from(colorScheme: s)',
        'FilledButtonThemeData(style: s)',
        'Theme.of(context).copyWith(dividerColor: c)',
        'theme.copyWith(dividerColor: c)',
      ];

      final missed = [
        for (final sample in samples)
          if (!forbidden.values.any((pattern) => pattern.hasMatch(sample)))
            sample,
      ];
      expect(missed, isEmpty, reason: 'no pattern catches these');
    },
  );

  test(
    'GivenTheSourceTree_WhenItIsScanned_ThenOnlyTheNamedExceptionsStyleByHand',
    () {
      final offenders = <String>[];
      for (final MapEntry(key: path, value: source) in sources().entries) {
        for (final MapEntry(key: what, value: pattern) in forbidden.entries) {
          if (pattern.hasMatch(source)) offenders.add('$path: $what');
        }
        for (final MapEntry(key: what, value: (pattern, allowed))
            in confined.entries) {
          if (pattern.hasMatch(source) && !allowed.contains(path)) {
            offenders.add('$path: $what');
          }
        }
      }

      expect(
        offenders,
        isEmpty,
        reason:
            'The look comes from the theme and the tokens. Fix it in '
            'Bifrost, or name the exception here with its reason:\n'
            '${offenders.join('\n')}',
      );
    },
  );

  test(
    'GivenTheNamedExceptions_WhenTheSourceTreeIsScanned_ThenEachIsStillThere',
    () {
      // The complement: an exception whose file no longer writes it is an
      // allowance nobody needs, which the next change could use unnoticed.
      final all = sources();
      for (final MapEntry(key: what, value: (pattern, allowed))
          in confined.entries) {
        for (final path in allowed) {
          expect(
            pattern.hasMatch(all[path] ?? ''),
            isTrue,
            reason: '$path is allowed $what and no longer writes it',
          );
        }
      }
    },
  );
}
