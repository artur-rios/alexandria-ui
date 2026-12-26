import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Bifrost's one rule (`docs/adopting.md` in Bifrost): the application changes
/// its look through the theme and the shared widgets, never by restyling a
/// Material widget where it is used. Spacing and radii come from Bifrost's
/// tokens, not from a scale of the application's own.
///
/// Three exceptions are named, each in one place (Decision 22): the theme
/// adds the players' colours beside Bifrost's own, the menu bar lies flat in
/// the page's bar, and a button that destroys something takes the error
/// colours.
void main() {
  /// Every `styleFrom(` the application is allowed, and why. Bifrost's theme
  /// has no destructive style yet, so a button that deletes, removes,
  /// discards or stops something takes `error` and `onError` itself
  /// (Decision 19).
  const styleFromAllowed = <String, String>{
    'lib/features/lifecycle/presentation/purge_on_disk_section.dart':
        'the purge deletes files from the disk: the destructive look',
  };

  /// What no file may write, and why.
  final forbidden = <String, RegExp>{
    'a ButtonStyle built by hand': RegExp(r'\bButtonStyle\s*\('),
    'a theme overridden for a subtree': RegExp(r'\bTheme\s*\(\s*data\s*:'),
    'a ThemeData built by hand': RegExp(r'\bThemeData\s*\('),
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
