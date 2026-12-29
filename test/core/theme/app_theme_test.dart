import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/core/theme/playback_colors.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The two themes are Bifrost's, in Alexandria's own accent, with the
/// players' surround beside them (Decisions 14 and 22).
void main() {
  /// The family the theme's text asks for: Geist, from the package that
  /// bundles it.
  const geist = 'packages/${BifrostFonts.package}/${BifrostFonts.sans}';

  test(
    'GivenTheLightTheme_WhenItsSchemeIsRead_ThenThePrimaryIsAlexandriasTerracotta',
    () {
      expect(AppTheme.light.brightness, Brightness.light);
      expect(
        AppTheme.light.colorScheme.primary,
        BifrostAccents.alexandria.light,
      );
    },
  );

  test(
    'GivenTheDarkTheme_WhenItsSchemeIsRead_ThenThePrimaryIsAlexandriasTerracotta',
    () {
      expect(AppTheme.dark.brightness, Brightness.dark);
      expect(AppTheme.dark.colorScheme.primary, BifrostAccents.alexandria.dark);
    },
  );

  test('GivenEitherTheme_WhenItsTextIsRead_ThenTheFamilyIsGeist', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final text = theme.textTheme;
      final styles = <String, TextStyle?>{
        'displayLarge': text.displayLarge,
        'headlineSmall': text.headlineSmall,
        'titleLarge': text.titleLarge,
        'titleMedium': text.titleMedium,
        'titleSmall': text.titleSmall,
        'bodyLarge': text.bodyLarge,
        'bodyMedium': text.bodyMedium,
        'bodySmall': text.bodySmall,
        'labelLarge': text.labelLarge,
        'labelSmall': text.labelSmall,
      };
      for (final MapEntry(key: name, value: style) in styles.entries) {
        expect(
          style?.fontFamily,
          geist,
          reason: '${theme.brightness.name} $name',
        );
      }
    }
  });

  test(
    'GivenEitherTheme_WhenItsExtensionsAreRead_ThenBifrostsColoursAndThePlaybackColoursAreBothThere',
    () {
      for (final (theme, bifrost) in [
        (
          AppTheme.light,
          BifrostTheme.light(
            accent: BifrostAccents.alexandria,
            touchTargets: false,
          ),
        ),
        (
          AppTheme.dark,
          BifrostTheme.dark(
            accent: BifrostAccents.alexandria,
            touchTargets: false,
          ),
        ),
      ]) {
        final name = theme.brightness.name;
        expect(
          theme.extension<BifrostColors>(),
          bifrost.extension<BifrostColors>(),
          reason: '$name: the colours Bifrost builds, unchanged',
        );
        expect(
          theme.extension<PlaybackColors>(),
          PlaybackColors.standard,
          reason: name,
        );
      }
    },
  );

  test(
    'GivenEitherTheme_WhenBifrostsOwnExtensionsArePutBack_ThenItIsBifrostsTheme',
    () {
      // The one change made to a theme Bifrost built is the players' colours
      // beside its own (Decision 22): with them taken out again, nothing
      // else may differ.
      for (final (theme, bifrost) in [
        (
          AppTheme.light,
          BifrostTheme.light(
            accent: BifrostAccents.alexandria,
            touchTargets: false,
          ),
        ),
        (
          AppTheme.dark,
          BifrostTheme.dark(
            accent: BifrostAccents.alexandria,
            touchTargets: false,
          ),
        ),
      ]) {
        expect(
          theme.copyWith(extensions: bifrost.extensions.values),
          bifrost,
          reason: theme.brightness.name,
        );
      }
    },
  );

  test('GivenEitherTheme_WhenReadTwice_ThenItIsTheSameInstance', () {
    // An equal theme that is another instance makes MaterialApp animate
    // between the two and rebuild everything that depends on it.
    expect(identical(AppTheme.light, AppTheme.light), isTrue);
    expect(identical(AppTheme.dark, AppTheme.dark), isTrue);
  });

  testWidgets(
    'GivenTheTestPlatform_WhenAFilledButtonIsDrawn_ThenItIsThePointerHeight',
    (tester) async {
      // A widget test runs as Android, where Bifrost would size a control for
      // touch; the application ships for Linux and Windows, which a pointer
      // drives.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
              child: FilledButton(onPressed: () {}, child: const Text('Go')),
            ),
          ),
        ),
      );

      final drawn = find.descendant(
        of: find.byType(FilledButton),
        matching: find.byType(Material),
      );
      expect(tester.getSize(drawn.first).height, BifrostSizes.control);
    },
  );
}
