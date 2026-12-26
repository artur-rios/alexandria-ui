import 'dart:async';

import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/preferences_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/section_heading.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/updates/application/update_state.dart';
import 'package:alexandria_ui/features/updates/domain/release_info.dart';
import 'package:alexandria_ui/features/updates/presentation/update_dialog.dart';
import 'package:alexandria_ui/features/updates/domain/update_ports.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:alexandria_ui/features/updates/domain/install_kind.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:alexandria_ui/core/settings/settings_store.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/dialog_ways_out.dart';
import '../../../support/shell_harness.dart';
import '../../../support/fake_updates.dart';
import '../../../support/in_memory_settings_store.dart';

/// The preferences dialog (UC-39, FR-UX-04, FR-UX-05, FR-UX-11, FR-UX-12).
void main() {
  /// Opens preferences from the shell's Settings menu.
  Future<void> openFromShell(
    WidgetTester tester, {
    ThemeMode? themeMode,
    SettingsStore? settings,
    Size? surfaceSize,
  }) async {
    await tester.pumpShell(
      themeMode: themeMode ?? ThemeMode.light,
      settings: settings,
      surfaceSize: surfaceSize ?? const Size(1280, 800),
    );
    await tester.openSettingsMenuEntry(
      AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      ).preferencesLabel,
    );
  }

  group('reachability (main flow step 1)', () {
    testWidgets('GivenTheShell_WhenItIsShown_ThenPreferencesCanBeOpened', (
      tester,
    ) async {
      await openFromShell(tester);

      expect(find.byType(PreferencesDialog), findsOneWidget);
    });

    testWidgets('GivenTheShell_WhenPreferencesOpen_ThenEveryChoiceIsOffered', (
      tester,
    ) async {
      await openFromShell(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(PreferencesDialog)),
      );

      expect(find.text(l10n.preferencesThemeLabel), findsOneWidget);
      expect(find.text(l10n.preferencesLanguageLabel), findsOneWidget);
      expect(find.text(l10n.startupRecheckLabel), findsOneWidget);
    });
  });

  group('choosing a theme', () {
    testWidgets(
      'GivenTheLightTheme_WhenDarkIsChosen_ThenItAppliesWithoutRestarting',
      (tester) async {
        await openFromShell(tester);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );

        await tester.tap(find.text(l10n.preferencesThemeDark));
        await tester.pumpAndSettle();

        expect(
          Theme.of(tester.element(find.byType(ShellScreen))).brightness,
          Brightness.dark,
        );
      },
    );

    testWidgets(
      'GivenDarkIsChosen_WhenTheDialogIsClosed_ThenTheShellStaysDark',
      (tester) async {
        await openFromShell(tester);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );

        await tester.tap(find.text(l10n.preferencesThemeDark));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.preferencesClose));
        await tester.pumpAndSettle();

        expect(find.byType(PreferencesDialog), findsNothing);
        expect(
          Theme.of(tester.element(find.byType(ShellScreen))).brightness,
          Brightness.dark,
        );
      },
    );
  });

  group('choosing a language', () {
    testWidgets(
      'GivenEnglish_WhenPortugueseIsChosen_ThenTheInterfaceChangesImmediately',
      (tester) async {
        await openFromShell(tester);
        final english = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );
        // Scoped to the dialog: the panel's own preferences action carries
        // the same word as its visible label now, and an unscoped finder
        // would match both.
        expect(
          find.descendant(
            of: find.byType(PreferencesDialog),
            matching: find.text(english.preferencesTitle),
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Português (Brasil)'));
        await tester.pumpAndSettle();

        final l10n = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );
        expect(l10n.localeName, startsWith('pt'));
        expect(
          find.descendant(
            of: find.byType(PreferencesDialog),
            matching: find.text(l10n.preferencesTitle),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'GivenBothLanguages_WhenTheyAreOffered_ThenEachNamesItselfInItsOwnWords',
      (tester) async {
        // An owner who has landed in the language they cannot read finds their
        // own by the word they recognize.
        await openFromShell(tester);

        expect(find.text('English'), findsOneWidget);
        expect(find.text('Português (Brasil)'), findsOneWidget);
      },
    );
  });

  group('the minimum window (NFR-07)', () {
    testWidgets(
      'GivenTheMinimumWindow_WhenPreferencesOpen_ThenTheLastOptionIsReachable',
      (tester) async {
        // NFR-07: the dialog has to stay usable at the minimum supported
        // window. The start-up re-check switch sits at the bottom of it, so
        // this is the test that would catch the day scrolling stops being
        // enough.
        await openFromShell(tester, surfaceSize: Breakpoint.minimumWindowSize);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );

        final recheck = find.widgetWithText(
          SwitchListTile,
          l10n.startupRecheckLabel,
        );
        await tester.scrollUntilVisible(
          recheck,
          200,
          scrollable: find
              .descendant(
                of: find.byType(PreferencesDialog),
                matching: find.byType(Scrollable),
              )
              .first,
        );

        await tester.tap(recheck);
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(PreferencesDialog)),
        );
        expect(
          container.read(preferencesControllerProvider).rechecksAtStartup,
          isFalse,
        );
      },
    );
  });

  group('a store that cannot be written (AF-02)', () {
    testWidgets(
      'GivenTheStoreRefusesAWrite_WhenAThemeIsChosen_ThenTheOwnerIsTold',
      (tester) async {
        await tester.pumpShellWithFailingSettings();
        await tester.openSettingsMenuEntry(
          AppLocalizations.of(
            tester.element(find.byType(ShellScreen)),
          ).preferencesLabel,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );

        await tester.tap(find.text(l10n.preferencesThemeDark));
        await tester.pumpAndSettle();

        expect(find.text(l10n.preferencesUnsaved), findsOneWidget);
        expect(
          Theme.of(tester.element(find.byType(PreferencesDialog))).brightness,
          Brightness.dark,
          reason: 'AF-02: the choice applies for this run either way',
        );
      },
    );

    testWidgets('GivenAWorkingStore_WhenAThemeIsChosen_ThenNoNoticeIsShown', (
      tester,
    ) async {
      await openFromShell(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(PreferencesDialog)),
      );

      await tester.tap(find.text(l10n.preferencesThemeDark));
      await tester.pumpAndSettle();

      expect(find.text(l10n.preferencesUnsaved), findsNothing);
    });
  });

  group('the rest of the application is undisturbed (AF-04)', () {
    testWidgets(
      'GivenAChosenDestination_WhenTheThemeChanges_ThenTheOwnerStaysThere',
      (tester) async {
        // AF-04 names playback and an index run, neither of which exists yet
        // (UC-19, UC-06). The property they share with what does exist
        // is that a preference change is not a reset, and the shell's
        // destination is the state available to prove it on.
        final container = await tester.pumpShell();
        await tester.openSettingsMenuEntry(
          AppLocalizations.of(
            tester.element(find.byType(ShellScreen)),
          ).preferencesLabel,
        );
        final before = container.read(shellControllerProvider);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );

        await tester.tap(find.text(l10n.preferencesThemeDark));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Português (Brasil)'));
        await tester.pumpAndSettle();

        expect(container.read(shellControllerProvider), before);
      },
    );
  });

  group('keyboard and themes', () {
    testWidgets(
      'GivenTheDialog_WhenItOpens_ThenItsPrimaryActionIsReachableFromTheKeyboard',
      (tester) async {
        await openFromShell(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(find.byType(PreferencesDialog), findsNothing);
      },
    );

    for (final (name, mode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      testWidgets(
        'GivenThe${name}Theme_WhenPreferencesOpen_ThenItRendersInThatBrightness',
        (tester) async {
          await openFromShell(tester, themeMode: mode);

          expect(
            Theme.of(tester.element(find.byType(PreferencesDialog))).brightness,
            mode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final (name, locale) in [
      ('English', const Locale('en')),
      ('Portuguese', const Locale('pt', 'BR')),
    ]) {
      testWidgets(
        'Given${name}_WhenPreferencesOpen_ThenNoStringRendersAsItsKey',
        (tester) async {
          await tester.pumpShell(locale: locale);
          await tester.openSettingsMenuEntry(
            AppLocalizations.of(
              tester.element(find.byType(ShellScreen)),
            ).preferencesLabel,
          );
          final l10n = AppLocalizations.of(
            tester.element(find.byType(PreferencesDialog)),
          );

          for (final label in [
            l10n.preferencesTitle,
            l10n.preferencesThemeLabel,
            l10n.preferencesThemeSystem,
            l10n.preferencesThemeLight,
            l10n.preferencesThemeDark,
            l10n.preferencesLanguageLabel,
            l10n.preferencesClose,
          ]) {
            expect(label, isNotEmpty);
            expect(label, isNot(startsWith('preferences')));
            expect(find.text(label), findsWidgets);
          }
        },
      );
    }
  });

  group('the startup re-check (FR-LB-21)', () {
    testWidgets(
      'GivenPreferences_WhenTheyOpen_ThenTheStartupRecheckIsOfferedAndOn',
      (tester) async {
        // On by default: a library that has fallen behind is the normal state
        // after the application has been closed for a while.
        await openFromShell(tester);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );

        expect(find.text(l10n.startupRecheckLabel), findsOneWidget);
        expect(
          tester
              .widget<SwitchListTile>(
                find.widgetWithText(SwitchListTile, l10n.startupRecheckLabel),
              )
              .value,
          isTrue,
        );
      },
    );

    testWidgets(
      'GivenPreferences_WhenTheRecheckIsTurnedOff_ThenItIsAppliedAndStored',
      (tester) async {
        final store = InMemorySettingsStore();
        await openFromShell(tester, settings: store);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(PreferencesDialog)),
        );

        // The group sits below the theme, language and animation groups, so
        // it is off the default surface until scrolled into view. Named
        // rather than found by type, so the test stays about this switch
        // whatever other `SwitchListTile` the dialog gains.
        final recheck = find.widgetWithText(
          SwitchListTile,
          AppLocalizations.of(
            tester.element(find.byType(PreferencesDialog)),
          ).startupRecheckLabel,
        );
        await tester.ensureVisible(recheck);
        await tester.tap(recheck);
        await tester.pumpAndSettle();

        expect(
          container.read(preferencesControllerProvider).rechecksAtStartup,
          isFalse,
        );
        expect(store.rechecksAtStartup, isFalse);
      },
    );

    testWidgets(
      'GivenTheStoreRefusesAWrite_WhenTheRecheckIsTurnedOff_ThenTheOwnerIsTold',
      (tester) async {
        // UC-39 AF-02: the choice applies for the run either way; what
        // the owner must not get is the silent belief that it was remembered.
        await tester.pumpShellWithFailingSettings();
        await tester.openSettingsMenuEntry(
          AppLocalizations.of(
            tester.element(find.byType(ShellScreen)),
          ).preferencesLabel,
        );

        final l10n = AppLocalizations.of(
          tester.element(find.byType(PreferencesDialog)),
        );
        final recheck = find.widgetWithText(
          SwitchListTile,
          l10n.startupRecheckLabel,
        );
        await tester.ensureVisible(recheck);
        await tester.tap(recheck);
        await tester.pumpAndSettle();

        expect(find.text(l10n.preferencesUnsaved), findsOneWidget);
      },
    );
  });

  group('updates (update-check design §5)', () {
    testWidgets('GivenPreferences_WhenTheSwitchIsToggled_ThenSaved', (
      tester,
    ) async {
      final settings = InMemorySettingsStore();
      await openFromShell(tester, settings: settings);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      await tester.tap(find.text(l10n.updatesCheckLabel));
      await tester.pumpAndSettle();

      expect(settings.checksForUpdates, isFalse);
    });

    testWidgets(
      'GivenPreferences_WhenCheckNowFindsNothing_ThenUpToDateIsSaid',
      (tester) async {
        await tester.pumpShell(
          extraOverrides: [
            appVersionProvider.overrideWithValue('1.2.0'),
            releaseSourceProvider.overrideWithValue(
              FakeReleaseSource(aRelease('1.2.0')),
            ),
            installKindProbeProvider.overrideWithValue(FakeInstallKindProbe()),
          ],
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        await tester.openSettingsMenuEntry(l10n.preferencesLabel);

        await tester.tap(find.text(l10n.updatesCheckNow));
        await tester.pumpAndSettle();

        expect(find.text(l10n.updatesUpToDate), findsWidgets);
      },
    );

    testWidgets('GivenFlatpak_WhenPreferencesOpen_ThenNoUpdateRows', (
      tester,
    ) async {
      await tester.pumpShell(
        extraOverrides: [
          installKindProbeProvider.overrideWithValue(
            FakeInstallKindProbe(InstallKind.flatpak),
          ),
        ],
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      await tester.openSettingsMenuEntry(l10n.preferencesLabel);

      expect(find.text(l10n.updatesCheckLabel), findsNothing);
      expect(find.text(l10n.updatesCheckNow), findsNothing);
    });
  });

  testWidgets(
    'GivenThePromptOpenedFromCheckNow_WhenEveryRouteIsClosed_ThenItCanOpenAgain',
    (tester) async {
      // Something closing every route closes Preferences and the prompt over
      // it too. The prompt must not stay "open" after that.
      final container = await tester.pumpShell(
        extraOverrides: [
          appVersionProvider.overrideWithValue('1.1.0'),
          releaseSourceProvider.overrideWithValue(
            FakeReleaseSource(aRelease('1.2.0')),
          ),
          installKindProbeProvider.overrideWithValue(FakeInstallKindProbe()),
        ],
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      await tester.openSettingsMenuEntry(l10n.preferencesLabel);
      await tester.tap(find.text(l10n.updatesCheckNow));
      await tester.pumpAndSettle();
      expect(container.read(updatePromptPresenceProvider), isTrue);

      Navigator.of(
        tester.element(find.byType(ShellScreen)),
      ).popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(container.read(updatePromptPresenceProvider), isFalse);
    },
  );

  group("drawn as Bifrost's dialog", () {
    /// The dialog's `AlertDialog`.
    Finder theDialog() => find.descendant(
      of: find.byType(PreferencesDialog),
      matching: find.byType(AlertDialog),
    );

    /// The dialog's own surface, as wide and as tall as it is drawn.
    Finder surface() =>
        find.descendant(of: theDialog(), matching: find.byType(Material)).first;

    /// [finder], but only inside the dialog.
    Finder inDialog(Finder finder) =>
        find.descendant(of: find.byType(PreferencesDialog), matching: finder);

    AppLocalizations messages(WidgetTester tester) =>
        AppLocalizations.of(tester.element(find.byType(PreferencesDialog)));

    testWidgets('GivenPreferencesAt1280_WhenOpened'
        '_ThenItIsAnAlertDialog560WideWithTodaysTitle', (tester) async {
      await openFromShell(tester);

      expect(theDialog(), findsOneWidget);
      expect(
        (tester.widget<AlertDialog>(theDialog()).title! as Text).data,
        messages(tester).preferencesTitle,
      );
      expect(tester.getSize(surface()).width, BifrostSizes.dialogMax);
    });

    // Decision 7: the three theme choices and the three languages stay the
    // radios they are, with their texts, in either language.
    for (final (name, locale) in [
      ('English', const Locale('en')),
      ('Portuguese', const Locale('pt', 'BR')),
    ]) {
      testWidgets('GivenPreferencesIn${name}_WhenOpened'
          '_ThenTheThemeAndTheLanguageAreStillRadiosWithTheirTexts', (
        tester,
      ) async {
        await tester.pumpShell(locale: locale);
        await tester.openSettingsMenuEntry(
          AppLocalizations.of(
            tester.element(find.byType(ShellScreen)),
          ).preferencesLabel,
        );
        final l10n = messages(tester);

        expect(inDialog(find.byType(RadioGroup<ThemeMode>)), findsOneWidget);
        expect(
          inDialog(find.byType(RadioListTile<ThemeMode>)),
          findsNWidgets(3),
        );
        for (final label in [
          l10n.preferencesThemeSystem,
          l10n.preferencesThemeLight,
          l10n.preferencesThemeDark,
        ]) {
          expect(
            inDialog(find.widgetWithText(RadioListTile<ThemeMode>, label)),
            findsOneWidget,
          );
        }

        expect(inDialog(find.byType(RadioGroup<String>)), findsOneWidget);
        expect(inDialog(find.byType(RadioListTile<String>)), findsNWidgets(3));
        for (final label in [
          l10n.preferencesLanguageSystem,
          // Untranslated on purpose: each language names itself.
          'English',
          'Português (Brasil)',
        ]) {
          expect(
            inDialog(find.widgetWithText(RadioListTile<String>, label)),
            findsOneWidget,
          );
        }
      });
    }

    testWidgets('GivenPreferences_WhenDrawn_ThenEachGroupHasASectionHeading', (
      tester,
    ) async {
      await openFromShell(tester);
      final l10n = messages(tester);

      for (final (heading, firstChoice) in [
        (
          l10n.preferencesThemeLabel,
          find.widgetWithText(
            RadioListTile<ThemeMode>,
            l10n.preferencesThemeSystem,
          ),
        ),
        (
          l10n.preferencesLanguageLabel,
          find.widgetWithText(
            RadioListTile<String>,
            l10n.preferencesLanguageSystem,
          ),
        ),
      ]) {
        final drawn = inDialog(find.widgetWithText(SectionHeading, heading));
        expect(drawn, findsOneWidget, reason: heading);
        expect(
          tester.getRect(drawn).bottom,
          lessThanOrEqualTo(tester.getRect(inDialog(firstChoice)).top),
          reason: '$heading heads its group',
        );
      }
    });

    for (final (name, mode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      testWidgets('GivenAChoiceThatCouldNotBeSaved_WhenTheNoticeIsDrawn'
          '_ThenItIsAWarningIconBesideItsWordsOnItsContainer ($name)', (
        tester,
      ) async {
        await tester.pumpShellWithFailingSettings(themeMode: mode);
        await tester.openSettingsMenuEntry(
          AppLocalizations.of(
            tester.element(find.byType(ShellScreen)),
          ).preferencesLabel,
        );
        final l10n = messages(tester);
        final recheck = find.widgetWithText(
          SwitchListTile,
          l10n.startupRecheckLabel,
        );
        await tester.ensureVisible(recheck);
        await tester.tap(recheck);
        await tester.pumpAndSettle();

        final theme = Theme.of(tester.element(find.byType(PreferencesDialog)));
        tester.expectALine(
          PreferencesDialog,
          l10n.preferencesUnsaved,
          icon: Icons.warning_amber,
          iconColour: BifrostColors.of(
            tester.element(find.byType(PreferencesDialog)),
          ).warning,
          wordsColour: theme.colorScheme.onErrorContainer,
          iconSize: BifrostSpace.s16,
        );
        final box = tester.widget<Container>(
          find
              .ancestor(
                of: inDialog(
                  find.widgetWithText(IconBesideText, l10n.preferencesUnsaved),
                ),
                matching: find.byType(Container),
              )
              .first,
        );
        expect(
          (box.decoration! as BoxDecoration).color,
          theme.colorScheme.errorContainer,
        );
      });
    }

    // The plan's global constraint: the minimum window, text at 1.5× and 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      testWidgets(
        'GivenTheMinimumWindowWithTextAt${given}ItsSize'
        '_WhenPreferencesIsOpen_ThenItScrollsAndItsCloseButtonStaysInTheWindow',
        (tester) async {
          scaleTheText(tester, scale);
          await openFromShell(
            tester,
            surfaceSize: Breakpoint.minimumWindowSize,
          );
          final l10n = messages(tester);
          final window = Offset.zero & Breakpoint.minimumWindowSize;

          expect(tester.takeException(), isNull);
          final dialog = tester.getRect(surface());
          expect(dialog.top, greaterThanOrEqualTo(window.top));
          expect(dialog.bottom, lessThanOrEqualTo(window.bottom));
          final close = inDialog(
            find.widgetWithText(FilledButton, l10n.preferencesClose),
          );
          bool inTheWindow() {
            final rect = tester.getRect(close);
            return rect.top >= window.top &&
                rect.bottom <= window.bottom &&
                rect.left >= window.left &&
                rect.right <= window.right;
          }

          expect(inTheWindow(), isTrue);

          final lastPart = inDialog(
            find.widgetWithText(SwitchListTile, l10n.startupRecheckLabel),
          );
          final scrollable = tester.state<ScrollableState>(
            find
                .ancestor(of: lastPart, matching: find.byType(Scrollable))
                .first,
          );
          expect(scrollable.position.maxScrollExtent, greaterThan(0));
          await tester.ensureVisible(lastPart);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(lastPart).bottom,
            lessThanOrEqualTo(tester.getRect(surface()).bottom),
          );
          expect(inTheWindow(), isTrue, reason: 'Close stays where it was');
        },
      );
    }
  });

  // Review Focus 5: every way out is what it was, and the keyboard starts on
  // Close.
  group('the ways out', () {
    testWidgets('GivenPreferences_WhenOpened_ThenCloseHasTheFocus', (
      tester,
    ) async {
      await openFromShell(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(PreferencesDialog)),
      );

      expect(
        buttonHasTheFocus(
          tester,
          find.descendant(
            of: find.byType(PreferencesDialog),
            matching: find.text(l10n.preferencesClose),
          ),
        ),
        isTrue,
      );
    });

    for (final way in [...WayOut.values, null]) {
      final by = way?.label ?? 'Close';
      testWidgets('GivenPreferences_WhenLeftBy${by}_ThenItCloses', (
        tester,
      ) async {
        await openFromShell(tester);

        if (way == null) {
          await tester.tap(
            find.descendant(
              of: find.byType(PreferencesDialog),
              matching: find.text(
                AppLocalizations.of(
                  tester.element(find.byType(PreferencesDialog)),
                ).preferencesClose,
              ),
            ),
          );
          await tester.pumpAndSettle();
        } else {
          await leaveBy(tester, way);
        }

        expect(find.byType(PreferencesDialog), findsNothing);
        expect(find.byType(ShellScreen), findsOneWidget);
      });
    }
  });

  /// Starts the shell on version 1.2.0 over [source], opens preferences and
  /// starts a check that waits for the gate it returns.
  Future<(ProviderContainer, Completer<void>)> checkFromPreferences(
    WidgetTester tester,
    _GatedReleaseSource source,
  ) async {
    final container = await tester.pumpShell(
      extraOverrides: [
        appVersionProvider.overrideWithValue('1.2.0'),
        releaseSourceProvider.overrideWithValue(source),
        installKindProbeProvider.overrideWithValue(FakeInstallKindProbe()),
      ],
    );
    final l10n = AppLocalizations.of(tester.element(find.byType(ShellScreen)));
    await tester.openSettingsMenuEntry(l10n.preferencesLabel);

    final gate = source.gate = Completer<void>();
    await tester.tap(find.text(l10n.updatesCheckNow));
    await tester.pump();

    return (container, gate);
  }

  // Decision 18: both answers of "Check now" are toasts while preferences is
  // open, through the shell's messenger as the snack bars were: drawn in the
  // shell's scaffold, under the dialog's barrier.
  group('the answers of Check now', () {
    for (final (answer, release, says)
        in <(String, ReleaseInfo?, String Function(AppLocalizations l10n))>[
          ('UpToDate', aRelease('1.2.0'), (l10n) => l10n.updatesUpToDate),
          ('Failed', null, (l10n) => l10n.updatesCheckFailed),
        ]) {
      testWidgets('GivenAnUpdateCheckThatAnswers${answer}_WhenPreferencesIsOpen'
          '_ThenTheAnswerIsAToast', (tester) async {
        final (container, gate) = await checkFromPreferences(
          tester,
          _GatedReleaseSource(release),
        );
        gate.complete();
        await tester.pumpAndSettle();

        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        final words = find.text(says(l10n));
        expect(words, findsWidgets);
        final snackBar = find.ancestor(
          of: words,
          matching: find.byType(SnackBar),
        );
        final toast = tester.widget<SnackBar>(snackBar.first);
        expect(toast.behavior, SnackBarBehavior.floating);
        expect(toast.width, BifrostSizes.dialogMax);
        // Where the snack bar was: in the shell, under the dialog's barrier,
        // not inside the dialog.
        expect(
          find.ancestor(of: snackBar.first, matching: find.byType(ShellScreen)),
          findsOneWidget,
        );
        expect(
          find.ancestor(of: snackBar, matching: find.byType(PreferencesDialog)),
          findsNothing,
        );
        expect(find.byType(PreferencesDialog), findsOneWidget);
        expect(container.read(updateControllerProvider), isA<UpdateIdle>());
      });
    }

    // The application's behaviour today, kept (look only) and named for the
    // owner: an answer that comes once preferences has been closed is not
    // said by preferences. No toast, and the answer is left as it came;
    // an available update is offered by the prompt's host, as after any
    // check, not by preferences.
    for (final (answer, release, left) in <(String, ReleaseInfo?, Matcher)>[
      ('UpToDate', aRelease('1.2.0'), isA<UpdateUpToDate>()),
      ('Failed', null, isA<UpdateCheckFailed>()),
      ('Available', aRelease('1.3.0'), isA<UpdateAvailable>()),
    ]) {
      testWidgets('GivenAnUpdateCheckThatAnswers$answer'
          '_WhenPreferencesWasClosedDuringTheCheck'
          '_ThenPreferencesSaysNothing', (tester) async {
        final (container, gate) = await checkFromPreferences(
          tester,
          _GatedReleaseSource(release),
        );
        await leaveBy(tester, WayOut.escape);
        expect(find.byType(PreferencesDialog), findsNothing);

        gate.complete();
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsNothing);
        expect(container.read(updateControllerProvider), left);
        expect(
          find.byType(UpdateDialog),
          answer == 'Available' ? findsOneWidget : findsNothing,
          reason: "only the prompt's host offers an update here",
        );
      });
    }
  });
}

/// A release source that answers [release] (or fails, when it is null), and
/// waits for [gate] first when one is set: a check in flight.
class _GatedReleaseSource implements ReleaseSource {
  _GatedReleaseSource(this.release);

  final ReleaseInfo? release;

  Completer<void>? gate;

  @override
  Future<ReleaseInfo> latest() async {
    await gate?.future;
    final answer = release;
    if (answer == null) throw const UpdateCheckException('offline');
    return answer;
  }
}
