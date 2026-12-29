import 'dart:async';
import 'dart:io';

import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/shell/presentation/section_heading.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/updates/application/update_state.dart';
import 'package:alexandria_ui/features/updates/domain/install_kind.dart';
import 'package:alexandria_ui/features/updates/presentation/update_dialog.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/dialog_ways_out.dart';
import '../../../support/fake_bookmarks.dart';
import '../../../support/fake_updates.dart';
import '../../../support/in_memory_settings_store.dart';
import '../../../support/shell_harness.dart';

/// The update prompt (update-check design §5).
void main() {
  late Directory support;

  setUp(() => support = Directory.systemTemp.createTempSync('alexandria_ud'));
  tearDown(() => support.deleteSync(recursive: true));

  List<Override> updates({
    String latest = '1.2.0',
    InstallKind kind = InstallKind.linuxInstaller,
    FakeDownloader? downloader,
    FakeBrowserLauncher? browser,
    FakeReleaseSource? source,
  }) => [
    appVersionProvider.overrideWithValue('1.1.0'),
    isReleaseBuildProvider.overrideWithValue(true),
    releaseSourceProvider.overrideWithValue(
      source ?? FakeReleaseSource(aRelease(latest)),
    ),
    downloaderProvider.overrideWithValue(downloader ?? FakeDownloader()),
    installKindProbeProvider.overrideWithValue(FakeInstallKindProbe(kind)),
    pendingUpdateStoreProvider.overrideWith(
      (ref) async => pendingStoreIn(support),
    ),
    browserLauncherProvider.overrideWithValue(browser ?? FakeBrowserLauncher()),
  ];

  /// Starts with the check offline, then checks again once [latest] is
  /// out, so each test decides when the offer arrives.
  Future<ProviderContainer> openShellWithOffer(
    WidgetTester tester, {
    String latest = '1.2.0',
    InstallKind kind = InstallKind.linuxInstaller,
    FakeDownloader? downloader,
    FakeBrowserLauncher? browser,
    InMemorySettingsStore? settings,
    ThemeMode themeMode = ThemeMode.light,
    Size surfaceSize = const Size(1280, 800),
  }) async {
    final source = FakeReleaseSource();
    final container = await tester.pumpShell(
      settings: settings,
      themeMode: themeMode,
      surfaceSize: surfaceSize,
      extraOverrides: updates(
        kind: kind,
        downloader: downloader,
        browser: browser,
        source: source,
      ),
    );
    source.release = aRelease(latest);
    await container.read(updateControllerProvider.notifier).checkNow();
    await tester.pumpAndSettle();
    return container;
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(UpdateDialog)));

  testWidgets(
    'GivenAnAvailableRelease_WhenTheShellShows_ThenTheDialogShowsVersionAndNotes',
    (tester) async {
      await openShellWithOffer(tester);

      final l10n = messages(tester);
      expect(find.text(l10n.updateAvailableTitle('1.2.0')), findsOneWidget);
      expect(find.text(l10n.updateYouHave('1.1.0')), findsOneWidget);
      expect(find.textContaining('Something new in 1.2.0'), findsOneWidget);
      expect(find.text(l10n.updateNow), findsOneWidget);
      expect(find.text(l10n.updateLater), findsOneWidget);
      expect(find.text(l10n.updateSkip), findsOneWidget);
    },
  );

  testWidgets(
    'GivenTheShell_WhenTheStartupCheckAnswers_ThenThePromptShowsThere',
    (tester) async {
      await tester.pumpShell(extraOverrides: updates());
      await tester.pumpAndSettle();

      expect(find.byType(ShellScreen), findsOneWidget);
      expect(find.byType(UpdateDialog), findsOneWidget);
    },
  );

  testWidgets(
    'GivenAnotherDialogOpen_WhenTheCheckAnswers_ThenThePromptWaitsUntilItCloses',
    (tester) async {
      // Offline at startup, so nothing is offered until the test asks.
      final source = FakeReleaseSource();
      final container = await tester.pumpShell(
        extraOverrides: updates(source: source),
      );
      await tester.pumpAndSettle();
      final shell = tester.element(find.byType(ShellScreen));
      unawaited(
        showDialog<void>(
          context: shell,
          builder: (context) => const AlertDialog(content: Text('busy')),
        ),
      );
      await tester.pumpAndSettle();

      source.release = aRelease('1.2.0');
      await container.read(updateControllerProvider.notifier).checkNow();
      await tester.pumpAndSettle();

      expect(find.byType(UpdateDialog), findsNothing);

      Navigator.of(tester.element(find.text('busy'))).pop();
      await tester.pumpAndSettle();

      expect(find.byType(UpdateDialog), findsOneWidget);
    },
  );

  testWidgets('GivenLater_WhenTapped_ThenTheDialogClosesAndNothingIsStored', (
    tester,
  ) async {
    final settings = InMemorySettingsStore();
    await openShellWithOffer(tester, settings: settings);

    await tester.tap(find.text(messages(tester).updateLater));
    await tester.pumpAndSettle();

    expect(find.byType(UpdateDialog), findsNothing);
    expect(settings.getString('updates.skippedVersion'), isNull);
  });

  testWidgets('GivenSkip_WhenTapped_ThenTheVersionIsStored', (tester) async {
    final settings = InMemorySettingsStore();
    await openShellWithOffer(tester, settings: settings);

    await tester.tap(find.text(messages(tester).updateSkip));
    await tester.pumpAndSettle();

    expect(find.byType(UpdateDialog), findsNothing);
    expect(settings.getString('updates.skippedVersion'), '1.2.0');
  });

  testWidgets('GivenADownloadThatFails_WhenUpdateNow_ThenTheFailureIsSaid', (
    tester,
  ) async {
    await openShellWithOffer(tester);

    await tester.tap(find.text(messages(tester).updateNow));
    await tester.pumpAndSettle();

    expect(find.text(messages(tester).updateDownloadFailed), findsOneWidget);
    expect(find.text(messages(tester).updateOpenPage), findsOneWidget);
  });

  testWidgets('GivenVerifyFailed_ThenTheSentenceAndTheReleasePage', (
    tester,
  ) async {
    final downloader = FakeDownloader()
      ..contents['https://example.test/alexandria-installer-1.2.0-linux-x64.sh'] =
          'abc'
      ..contents['https://example.test/alexandria-1.2.0-linux-SHA256SUMS'] =
          '${'0' * 64}  alexandria-installer-1.2.0-linux-x64.sh\n';
    final browser = FakeBrowserLauncher();
    await openShellWithOffer(tester, downloader: downloader, browser: browser);

    await tester.tap(find.text(messages(tester).updateNow));
    await tester.pumpAndSettle();

    expect(find.text(messages(tester).updateVerifyFailed), findsOneWidget);
    await tester.tap(find.text(messages(tester).updateOpenPage));
    await tester.pumpAndSettle();
    expect(browser.opened, ['https://example.test/releases/v1.2.0']);
  });

  testWidgets('GivenTheManualKind_ThenOpenReleasePageOnly', (tester) async {
    await openShellWithOffer(tester, kind: InstallKind.manual);

    final l10n = messages(tester);
    expect(find.text(l10n.updateManual), findsOneWidget);
    expect(find.text(l10n.updateOpenPage), findsOneWidget);
    expect(find.text(l10n.updateNow), findsNothing);
  });

  testWidgets('GivenAPreviousFailure_WhenTheAppStarts_ThenTheNotice', (
    tester,
  ) async {
    pendingStoreIn(support).write(from: '1.1.0', to: '1.2.0');

    await tester.pumpShell(extraOverrides: updates());
    await tester.pumpAndSettle();

    expect(
      find.text(messages(tester).updatePreviousFailed('1.2.0')),
      findsOneWidget,
    );
    expect(find.text(messages(tester).updateNow), findsNothing);
  });

  testWidgets('GivenTheDialog_WhenCheckingStates_ThenUpdateStateIsAvailable', (
    tester,
  ) async {
    final container = await openShellWithOffer(tester);

    expect(container.read(updateControllerProvider), isA<UpdateAvailable>());
  });

  testWidgets('GivenAVerifiedDownload_WhenReady_ThenTheAppClosesToInstallIt', (
    tester,
  ) async {
    const abc =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    final downloader = FakeDownloader()
      ..contents['https://example.test/alexandria-installer-1.2.0-linux-x64.sh'] =
          'abc'
      ..contents['https://example.test/alexandria-1.2.0-linux-SHA256SUMS'] =
          '$abc  alexandria-installer-1.2.0-linux-x64.sh\n';
    final installer = FakeUpdateInstaller();
    final exits = <int>[];
    final source = FakeReleaseSource();
    final container = await tester.pumpShell(
      extraOverrides: [
        ...updates(downloader: downloader, source: source),
        updateInstallerProvider.overrideWithValue(installer),
        appExitProvider.overrideWithValue(exits.add),
      ],
    );
    source.release = aRelease('1.2.0');
    await container.read(updateControllerProvider.notifier).checkNow();
    await tester.pumpAndSettle();

    await tester.tap(find.text(messages(tester).updateNow));
    await tester.pumpAndSettle();

    expect(installer.launches, hasLength(1));
    expect(
      File(installer.launches.single.package).existsSync(),
      isTrue,
      reason: 'the installer is started on the package it was given',
    );
    expect(exits, [0]);
  });

  testWidgets('GivenTheInstallerFailsToStart_WhenReady_ThenTheFailureIsSaid', (
    tester,
  ) async {
    const abc =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    final downloader = FakeDownloader()
      ..contents['https://example.test/alexandria-installer-1.2.0-linux-x64.sh'] =
          'abc'
      ..contents['https://example.test/alexandria-1.2.0-linux-SHA256SUMS'] =
          '$abc  alexandria-installer-1.2.0-linux-x64.sh\n';
    final installer = FakeUpdateInstaller()
      ..failWith = const ProcessException('setsid', []);
    final exits = <int>[];
    final source = FakeReleaseSource();
    final container = await tester.pumpShell(
      extraOverrides: [
        ...updates(downloader: downloader, source: source),
        updateInstallerProvider.overrideWithValue(installer),
        appExitProvider.overrideWithValue(exits.add),
      ],
    );
    source.release = aRelease('1.2.0');
    await container.read(updateControllerProvider.notifier).checkNow();
    await tester.pumpAndSettle();

    await tester.tap(find.text(messages(tester).updateNow));
    await tester.pumpAndSettle();

    expect(exits, isEmpty);
    expect(find.text(messages(tester).updateInstallFailed), findsOneWidget);
    expect(find.text(messages(tester).updateOpenPage), findsOneWidget);
  });

  group("drawn as Bifrost's dialog", () {
    const abc =
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    const package =
        'https://example.test/alexandria-installer-1.2.0-linux-x64.sh';
    const sums = 'https://example.test/alexandria-1.2.0-linux-SHA256SUMS';

    /// The prompt's `AlertDialog`, titled or not.
    Finder theDialog() => find.descendant(
      of: find.byType(UpdateDialog),
      matching: find.byType(AlertDialog),
    );

    Finder surface() =>
        find.descendant(of: theDialog(), matching: find.byType(Material)).first;

    Finder inPrompt(Finder finder) =>
        find.descendant(of: find.byType(UpdateDialog), matching: finder);

    /// Expects the prompt in Bifrost's route, as a dialog with [title] (or
    /// none) and a form's width when it has one.
    void expectThePrompt(WidgetTester tester, {String? title}) {
      expect(theDialog(), findsOneWidget);
      expect(
        find.ancestor(
          of: theDialog(),
          matching: find.byType(BifrostWindowClassScope),
        ),
        findsWidgets,
        reason: "opened through Bifrost's route",
      );
      final drawn = tester.widget<AlertDialog>(theDialog()).title;
      if (title == null) {
        expect(drawn, isNull, reason: 'Decision 20: no title');
      } else {
        expect((drawn! as Text).data, title);
        expect(tester.getSize(surface()).width, BifrostSizes.dialogMax);
      }
    }

    testWidgets('GivenAnUpdateOffered_WhenThePromptIsDrawn'
        '_ThenItIsATitledDialogWithItsNotesAndItsThreeActions', (tester) async {
      await openShellWithOffer(tester);
      final l10n = messages(tester);

      expectThePrompt(tester, title: l10n.updateAvailableTitle('1.2.0'));
      expect(
        inPrompt(find.widgetWithText(SectionHeading, l10n.updateWhatsNew)),
        findsOneWidget,
      );
      expect(inPrompt(find.byType(MarkdownBody)), findsOneWidget);
      for (final (type, label) in [
        (TextButton, l10n.updateSkip),
        (TextButton, l10n.updateLater),
        (FilledButton, l10n.updateNow),
      ]) {
        expect(inPrompt(find.widgetWithText(type, label)), findsOneWidget);
      }
      // Review Focus 5: the keyboard starts on Update now, as before.
      expect(
        buttonHasTheFocus(tester, inPrompt(find.text(l10n.updateNow))),
        isTrue,
      );
    });

    testWidgets('GivenAnUpdateOffered_WhenItsNotesAreDrawn'
        '_ThenTheyAreGeistInTheTextColour', (tester) async {
      await openShellWithOffer(tester);

      final paragraph = tester
          .widgetList<RichText>(inPrompt(find.byType(RichText)))
          .firstWhere(
            (text) => text.text.toPlainText().contains('Something new'),
          );
      final style = paragraph.text.style!;
      expect(
        style.fontFamily,
        'packages/${BifrostFonts.package}/${BifrostFonts.sans}',
      );
      expect(
        style.color,
        BifrostColors.of(tester.element(find.byType(UpdateDialog))).text,
      );
    });

    testWidgets('GivenADownload_WhenDrawn'
        '_ThenItsProgressIsTheThemesLineAndCancelKeepsThePlainLook', (
      tester,
    ) async {
      final gate = Completer<void>();
      final downloader = FakeDownloader()
        ..contents[package] = 'abc'
        ..contents[sums] = '$abc  alexandria-installer-1.2.0-linux-x64.sh\n'
        ..gate = gate;
      await openShellWithOffer(tester, downloader: downloader);
      final l10n = messages(tester);

      await tester.tap(find.text(l10n.updateNow));
      await tester.pump();
      await tester.pump();

      expectThePrompt(tester, title: l10n.updateAvailableTitle('1.2.0'));
      final line = tester.widget<LinearProgressIndicator>(
        inPrompt(find.byType(LinearProgressIndicator)),
      );
      expect(line.color, isNull, reason: "the theme's colours");
      expect(line.backgroundColor, isNull);
      expect(line.valueColor, isNull);
      expect(line.minHeight, isNull);
      // A download can be started again: Cancel loses nothing, so it is not
      // destructive (Decision 19).
      final cancel = tester.widget<TextButton>(
        inPrompt(find.widgetWithText(TextButton, l10n.updateCancel)),
      );
      expect(cancel.style, isNull);

      await tester.tap(find.text(l10n.updateCancel));
      await tester.pumpAndSettle();
    });

    // The four failures: each is said as a failure's line in an untitled
    // dialog (Decision 20), with Close and the release page.
    for (final (failure, reach, says)
        in <
          (
            String,
            Future<void> Function(WidgetTester tester),
            String Function(AppLocalizations l10n),
          )
        >[
          (
            'Download',
            (tester) async {
              await openShellWithOffer(tester);
              await tester.tap(find.text(messages(tester).updateNow));
              await tester.pumpAndSettle();
            },
            (l10n) => l10n.updateDownloadFailed,
          ),
          (
            'Verify',
            (tester) async {
              await openShellWithOffer(
                tester,
                downloader: FakeDownloader()
                  ..contents[package] = 'abc'
                  ..contents[sums] =
                      '${'0' * 64}  alexandria-installer-1.2.0-linux-x64.sh\n',
              );
              await tester.tap(find.text(messages(tester).updateNow));
              await tester.pumpAndSettle();
            },
            (l10n) => l10n.updateVerifyFailed,
          ),
          (
            'Install',
            (tester) async {
              final source = FakeReleaseSource();
              final container = await tester.pumpShell(
                extraOverrides: [
                  ...updates(
                    downloader: FakeDownloader()
                      ..contents[package] = 'abc'
                      ..contents[sums] =
                          '$abc  alexandria-installer-1.2.0-linux-x64.sh\n',
                    source: source,
                  ),
                  updateInstallerProvider.overrideWithValue(
                    FakeUpdateInstaller()
                      ..failWith = const ProcessException('setsid', []),
                  ),
                  appExitProvider.overrideWithValue((_) {}),
                ],
              );
              source.release = aRelease('1.2.0');
              await container
                  .read(updateControllerProvider.notifier)
                  .checkNow();
              await tester.pumpAndSettle();
              await tester.tap(find.text(messages(tester).updateNow));
              await tester.pumpAndSettle();
            },
            (l10n) => l10n.updateInstallFailed,
          ),
          (
            'Previous',
            (tester) async {
              pendingStoreIn(support).write(from: '1.1.0', to: '1.2.0');
              await tester.pumpShell(extraOverrides: updates());
              await tester.pumpAndSettle();
            },
            (l10n) => l10n.updatePreviousFailed('1.2.0'),
          ),
        ]) {
      testWidgets('GivenThe${failure}Failure_WhenDrawn'
          '_ThenItIsAnUntitledAlertDialogWithAnErrorIconBesideItsWords', (
        tester,
      ) async {
        await reach(tester);
        final l10n = messages(tester);

        expectThePrompt(tester);
        tester.expectAFailuresLine(UpdateDialog, says(l10n));
        expect(
          inPrompt(find.widgetWithText(TextButton, l10n.updateClose)),
          findsOneWidget,
        );
        expect(
          buttonHasTheFocus(tester, inPrompt(find.text(l10n.updateOpenPage))),
          isTrue,
        );
      });
    }

    testWidgets('GivenAVerifiedDownload_WhenTheAppClosesToInstall'
        '_ThenItIsAnUntitledAlertDialogWithAnInfoIconBesideItsWords', (
      tester,
    ) async {
      final source = FakeReleaseSource();
      final exits = <int>[];
      final container = await tester.pumpShell(
        extraOverrides: [
          ...updates(
            downloader: FakeDownloader()
              ..contents[package] = 'abc'
              ..contents[sums] =
                  '$abc  alexandria-installer-1.2.0-linux-x64.sh\n',
            source: source,
          ),
          updateInstallerProvider.overrideWithValue(FakeUpdateInstaller()),
          appExitProvider.overrideWithValue(exits.add),
        ],
      );
      source.release = aRelease('1.2.0');
      await container.read(updateControllerProvider.notifier).checkNow();
      await tester.pumpAndSettle();
      await tester.tap(find.text(messages(tester).updateNow));
      await tester.pumpAndSettle();
      expect(exits, [0]);

      final colours = BifrostColors.of(
        tester.element(find.byType(UpdateDialog)),
      );
      expectThePrompt(tester);
      // Not a failure: plain information, in the dialog's text colour.
      tester.expectALine(
        UpdateDialog,
        messages(tester).updateInstalling,
        icon: Icons.info_outline,
        iconColour: colours.info,
        wordsColour: colours.text,
      );
    });

    // The plan's global constraint: the minimum window, text at 1.5× and 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
          '_WhenThePromptIsOpen_ThenItsActionsStayInTheWindow', (tester) async {
        scaleTheText(tester, scale);
        await openShellWithOffer(
          tester,
          surfaceSize: Breakpoint.minimumWindowSize,
        );
        final l10n = messages(tester);

        expect(tester.takeException(), isNull);
        final window = Offset.zero & Breakpoint.minimumWindowSize;
        final dialog = tester.getRect(surface());
        expect(dialog.top, greaterThanOrEqualTo(window.top));
        expect(dialog.bottom, lessThanOrEqualTo(window.bottom));
        for (final label in [
          l10n.updateSkip,
          l10n.updateLater,
          l10n.updateNow,
        ]) {
          final rect = tester.getRect(inPrompt(find.text(label)));
          expect(rect.bottom, lessThanOrEqualTo(window.bottom), reason: label);
          expect(rect.right, lessThanOrEqualTo(window.right), reason: label);
        }
      });
    }

    // Review Focus 5: the prompt holds against its barrier and Escape, as
    // before (`barrierDismissible: false`).
    for (final way in WayOut.values) {
      testWidgets('GivenTheUpdatePrompt_WhenItsBarrierIsTappedOrEscapeIsPressed'
          '_ThenItStays (${way.label})', (tester) async {
        final container = await openShellWithOffer(tester);

        await leaveBy(tester, way);

        expect(find.byType(UpdateDialog), findsOneWidget);
        expect(
          container.read(updateControllerProvider),
          isA<UpdateAvailable>(),
        );
      });
    }

    // Review Focus 4: the prompt follows the chosen theme, not the system's.
    for (final (name, system, chosen, theme, drawn) in [
      (
        'DarkChosenOnALightSystem',
        Brightness.light,
        ThemeMode.dark,
        AppTheme.dark,
        'Dark',
      ),
      (
        'LightChosenOnADarkSystem',
        Brightness.dark,
        ThemeMode.light,
        AppTheme.light,
        'Light',
      ),
    ]) {
      testWidgets('Given${name}_WhenThePromptIsShown_ThenItIs$drawn', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = system;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await openShellWithOffer(tester, themeMode: chosen);

        expect(
          Theme.of(tester.element(find.byType(UpdateDialog))).brightness,
          theme.brightness,
        );
        expect(
          tester.widget<Material>(surface()).color,
          theme.dialogTheme.backgroundColor,
        );
      });
    }
  });
}
