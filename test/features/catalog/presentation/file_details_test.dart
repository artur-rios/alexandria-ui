import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
import 'package:alexandria_ui/features/lifecycle/presentation/purge_on_disk_section.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/confirmation_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/dialog_ways_out.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_lifecycle_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';

/// One file's details (UC-13, FR-CT-05).
void main() {
  const uuid = '6a1f8c30-5b2e-4d71-9f03-1c2b3a4d5e6f';

  /// Opens a library folder holding the file, and taps it.
  Future<ProviderContainer> openDetails(
    WidgetTester tester, {
    FileDetailsOutcome? outcome,
    Locale? locale,
    bool tapRow = true,
    FakeLifecycleGateway? lifecycle,
    ThemeMode themeMode = ThemeMode.light,
    Size surfaceSize = const Size(1280, 800),
  }) async {
    // Filed under video: this suite is about the details dialog in general,
    // reached the way every type reaches it — through a library folder.
    // Typed explicitly so the fixture matches the folder it sits in.
    final gateway = FakeCatalogGateway(
      listings: {
        FileType.video: loadedDetails([
          aFile(uuid: uuid, name: 'Deep Blue Sea.mkv', type: FileType.video),
        ]),
      },
    );
    if (outcome != null) gateway.details[uuid] = outcome;

    final container = await tester.pumpShell(
      themeMode: themeMode,
      locale: locale,
      surfaceSize: surfaceSize,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(gateway),
        if (lifecycle != null)
          lifecycleGatewayProvider.overrideWithValue(lifecycle),
      ],
    );

    await tester.openFolderHolding(FileType.video);

    if (tapRow) {
      await openDetailsOf(tester, 'Deep Blue Sea.mkv');
      await tester.pumpAndSettle();
    }

    return container;
  }

  /// Opens the details for a fixture file carrying [name], [sizeBytes] and
  /// [mtime], for the tests about the file's own facts rather than about the
  /// flow.
  Future<void> openDetailsFor(
    WidgetTester tester, {
    required String name,
    int? sizeBytes,
    DateTime? mtime,
  }) => openDetails(
    tester,
    outcome: FileDetailsOutcome.read(
      details: FileDetails(
        file: aFile(
          uuid: uuid,
          type: FileType.video,
          name: name,
          sizeBytes: sizeBytes,
          mtime: mtime,
        ),
      ),
    ),
  );

  /// The localizations the dialog itself reads from.
  AppLocalizations localizations(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  group('the main flow', () {
    testWidgets('GivenAListing_WhenARowIsTapped_ThenTheDetailsOpen', (
      tester,
    ) async {
      await openDetails(tester);

      expect(find.byType(FileDetailsView), findsOneWidget);
    });

    testWidgets('GivenTheDetails_WhenTheyOpen_ThenTheCoreIsAskedByUuid', (
      tester,
    ) async {
      final container = await openDetails(tester);

      // Asked afresh rather than shown from the listing's copy: the record the
      // owner clicked is not necessarily what the core holds now.
      expect(container.read(openFileProvider), uuid);
    });

    testWidgets('GivenTheDetails_WhenTheyOpen_ThenPathStateAndMetadataShow', (
      tester,
    ) async {
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(
              uuid: uuid,
              name: 'Deep Blue Sea.mkv',
              type: FileType.video,
            ),
            metadata: const {'resolution': '1920x1080'},
          ),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.detailsPath), findsOneWidget);
      expect(find.text(l10n.detailsState), findsOneWidget);
      expect(find.text('1920x1080'), findsOneWidget);
      expect(find.text(l10n.detailsStateActive), findsOneWidget);
    });

    testWidgets('GivenExtractedValues_WhenTheyExist_ThenTheyAreShown', (
      tester,
    ) async {
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(uuid: uuid, type: FileType.video),
            durationSeconds: 545,
          ),
        ),
      );

      // 9 minutes 5 seconds, read the same way in both languages.
      expect(find.text('09:05'), findsOneWidget);
    });

    testWidgets('GivenNoMetadata_WhenTheDetailsOpen_ThenItSaysSo', (
      tester,
    ) async {
      // Text and HTML files have none, and a file whose metadata has not been
      // written has none either.
      await openDetails(tester);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.detailsMetadataNone), findsOneWidget);
    });
  });

  group('no viewer is registered (AF-04)', () {
    testWidgets('GivenNoViewer_WhenTheDetailsOpen_ThenTheDetailsStillShow', (
      tester,
    ) async {
      // Video is played rather than viewed, so it has no viewer registered.
      // The details are presented and the limitation is stated rather than an
      // action offered that would do nothing.
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(uuid: uuid, type: FileType.video),
          ),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.detailsNoViewer), findsOneWidget);
      expect(find.text(l10n.detailsPath), findsOneWidget);
    });
  });

  group('the record is deleted (AF-02)', () {
    testWidgets('GivenADeletedRecord_WhenTheDetailsOpen_ThenItShowsAsDeleted', (
      tester,
    ) async {
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(uuid: uuid, type: FileType.video),
            isDeleted: true,
          ),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.detailsStateDeleted), findsOneWidget);
      expect(find.text(l10n.detailsDeletedHint), findsOneWidget);
    });

    testWidgets('GivenADeletedRecord_WhenTheDetailsOpen_ThenRestoreIsOffered', (
      tester,
    ) async {
      // AF-02: "offers restore (UC-34) instead of editing" — the offer is the
      // action, not a sentence about one.
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(uuid: uuid, type: FileType.video),
            isDeleted: true,
          ),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.restoreRecord), findsOneWidget);
    });

    testWidgets(
      'GivenADeletedRecord_WhenRestoreIsTaken_ThenTheCoreRestoresIt',
      (tester) async {
        final lifecycle = FakeLifecycleGateway();
        await openDetails(
          tester,
          outcome: FileDetailsOutcome.read(
            details: FileDetails(
              file: aFile(uuid: uuid, type: FileType.video),
              isDeleted: true,
            ),
          ),
          lifecycle: lifecycle,
        );

        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        await tester.tap(find.text(l10n.restoreRecord));
        await tester.pumpAndSettle();

        expect(lifecycle.restored, [uuid]);
      },
    );

    testWidgets(
      'GivenADeletedRecord_WhenTheDetailsOpen_ThenEditingIsNotOffered',
      (tester) async {
        // AF-02 again: restore is offered *instead of* editing.
        await openDetails(
          tester,
          outcome: FileDetailsOutcome.read(
            details: FileDetails(
              file: aFile(uuid: uuid, type: FileType.video),
              isDeleted: true,
            ),
          ),
        );

        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        expect(find.text(l10n.renameOpen), findsNothing);
        expect(find.text(l10n.detailsEditMetadata), findsNothing);
      },
    );
  });

  group('how the actions are laid out', () {
    testWidgets('GivenSeveralActions_WhenTheDetailsOpen_ThenTheyShareRows', (
      tester,
    ) async {
      // They were one full-width button per row inside a 520-wide dialog, so
      // a video's actions ran well past the bottom of it and the owner
      // scrolled a column of buttons to reach Play.
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(uuid: uuid, type: FileType.video),
          ),
        ),
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      final play = tester.getCenter(find.text(l10n.videoPlay));
      final metadata = tester.getCenter(find.text(l10n.detailsEditMetadata));

      // Side by side on the first row of the group rather than one per row.
      expect(play.dy, equals(metadata.dy));
      expect(metadata.dx, greaterThan(play.dx));
    });

    testWidgets('GivenAnyFile_WhenTheDetailsOpen_ThenPurgeStaysBelowTheRest', (
      tester,
    ) async {
      // FR-LC-06: never a default action, never one interaction from a row.
      // Grouping the ordinary actions must not pull it up among them.
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(uuid: uuid, type: FileType.video),
          ),
        ),
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      final rename = tester.getCenter(find.text(l10n.renameOpen));
      final purge = tester.getCenter(find.text(l10n.purgeOnDiskTitle));

      expect(purge.dy, greaterThan(rename.dy));
    });
  });

  group('the actions a missing file cannot support (AF-03)', () {
    /// The details of a missing video, which is the type with the most
    /// file-reading actions on it.
    Future<void> openMissingVideo(WidgetTester tester) => openDetails(
      tester,
      outcome: FileDetailsOutcome.read(
        details: FileDetails(
          file: aFile(
            uuid: uuid,
            type: FileType.video,
            missingAt: DateTime.utc(2026, 8, 19),
          ),
        ),
      ),
    );

    /// Whether the button labelled [label] is enabled.
    ///
    /// A predicate rather than `find.byType`, because the `.icon` constructors
    /// build private subclasses and `byType` matches the exact runtime type.
    bool isEnabled(WidgetTester tester, String label) {
      final button =
          tester
                  .widgetList<Widget>(
                    find.ancestor(
                      of: find.text(label),
                      matching: find.byWidgetPredicate(
                        (w) => w is ButtonStyleButton,
                      ),
                    ),
                  )
                  .first
              as ButtonStyleButton;

      return button.onPressed != null;
    }

    testWidgets('GivenAMissingVideo_WhenTheDetailsOpen_ThenPlayIsDisabled', (
      tester,
    ) async {
      // AF-03: "disables the actions that need the file". Playing needs it.
      await openMissingVideo(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      expect(isEnabled(tester, l10n.videoPlay), isFalse);
    });

    testWidgets('GivenAMissingFile_WhenTheDetailsOpen_ThenRenameIsDisabled', (
      tester,
    ) async {
      // UC-17 renames the file on disk, so it needs the file.
      await openMissingVideo(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      expect(isEnabled(tester, l10n.renameOpen), isFalse);
    });

    testWidgets('GivenAPresentFile_WhenTheDetailsOpen_ThenRenameIsEnabled', (
      tester,
    ) async {
      // The other half of the rule: nothing is disabled for a file that is
      // where the catalog says it is.
      await openDetails(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      expect(isEnabled(tester, l10n.renameOpen), isTrue);
    });
  });

  group('the file is missing on disk (AF-03)', () {
    testWidgets('GivenAMissingFile_WhenTheDetailsOpen_ThenARescanIsOffered', (
      tester,
    ) async {
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(
              uuid: uuid,
              type: FileType.video,
              missingAt: DateTime.utc(2026, 8, 19),
            ),
          ),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.detailsStateMissing), findsOneWidget);
      // The re-scan is UC-07's refresh, which does exist.
      expect(find.text(l10n.detailsRescan), findsOneWidget);
    });

    testWidgets('GivenADeletedRecord_WhenItIsAlsoMissing_ThenDeletedWins', (
      tester,
    ) async {
      // Both are true of a record deleted after its file vanished; the owner
      // needs the one that explains why it is not in the library.
      await openDetails(
        tester,
        outcome: FileDetailsOutcome.read(
          details: FileDetails(
            file: aFile(
              uuid: uuid,
              type: FileType.video,
              missingAt: DateTime.utc(2026, 8, 19),
            ),
            isDeleted: true,
          ),
        ),
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.detailsStateDeleted), findsOneWidget);
      expect(find.text(l10n.detailsRescan), findsNothing);
    });
  });

  group('the core cannot answer', () {
    testWidgets('GivenTheCoreFails_WhenTheDetailsOpen_ThenAMessageAndRetry', (
      tester,
    ) async {
      // AF-01 arrives as this failure; the message and retry are the shell's.
      await openDetails(
        tester,
        outcome: const FileDetailsOutcome.failed(
          failure: Failure.notFound(family: CoreStatusFamily.file, code: 4),
        ),
      );

      expect(find.byType(ShellFailureView), findsOneWidget);
    });
  });

  for (final (name, locale) in [
    ('English', const Locale('en')),
    ('Portuguese', const Locale('pt', 'BR')),
  ]) {
    testWidgets('Given${name}_WhenTheDetailsOpen_ThenTheyAreLocalized', (
      tester,
    ) async {
      await openDetails(tester, locale: locale);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      for (final label in [
        l10n.detailsTitle,
        l10n.detailsPath,
        l10n.detailsState,
      ]) {
        expect(label, isNot(startsWith('details')));
        expect(find.text(label), findsWidgets);
      }
    });
  }
  group('the file itself (FR-CT-05)', () {
    testWidgets(
      'GivenAFile_WhenItsDetailsOpen_ThenItsNameSizeAndFormatAreShown',
      (tester) async {
        // The name on disk, under a label saying that is what it is.
        await openDetailsFor(
          tester,
          name: 'DISKNAME-01.mkv',
          sizeBytes: 4922880,
        );
        final l10n = localizations(tester);

        expect(find.text(l10n.detailsFileName), findsOneWidget);
        // Once, under its label — not also as an unlabelled heading above
        // it, which the labelled row made a duplicate of.
        expect(find.text('DISKNAME-01.mkv'), findsOneWidget);
        expect(find.text('4.7 MB'), findsOneWidget);
        expect(find.text('MKV'), findsOneWidget);
      },
    );

    testWidgets(
      'GivenAFileWithNoRecordedSize_WhenItsDetailsOpen_ThenNoSizeRowIsShown',
      (tester) async {
        // A core that answered without a size has not told us the file is
        // empty, and a row reading "0 B" would say it had.
        await openDetailsFor(tester, name: 'DISKNAME-01.mkv', sizeBytes: null);
        final l10n = localizations(tester);

        expect(find.text(l10n.detailsFileSize), findsNothing);
      },
    );

    testWidgets(
      'GivenAFileWithNoRecordedModificationTime_WhenItsDetailsOpen_ThenNoModifiedRowIsShown',
      (tester) async {
        // The same rule as the size row: a core that answered without an
        // mtime has not told us when the file changed, and showing an epoch
        // date would say it had.
        await openDetailsFor(tester, name: 'DISKNAME-01.mkv', mtime: null);
        final l10n = localizations(tester);

        expect(find.text(l10n.detailsFileModified), findsNothing);
      },
    );
  });

  // Testing Specification 7.1: both themes are test surface, not review
  // surface. A screen that only reads correctly in one is a failing screen.
  group('both themes', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${mode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheScreenOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openDetails(tester, themeMode: mode);

          expect(
            Theme.of(
              tester.element(find.byType(FileDetailsView).first),
            ).brightness,
            mode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }
  });

  /// The details' dialog: the `AlertDialog` they are drawn in.
  Finder theDialog() => find.descendant(
    of: find.byType(FileDetailsView),
    matching: find.byType(AlertDialog),
  );

  /// The dialog's own surface, as wide and as tall as it is drawn.
  Finder surfaceOf(Finder dialog) =>
      find.descendant(of: dialog, matching: find.byType(Material)).first;

  /// A file whose details hold a deleted, a missing and a present state.
  FileDetailsOutcome aFileThatIs({
    bool deleted = false,
    bool missing = false,
  }) => FileDetailsOutcome.read(
    details: FileDetails(
      file: aFile(
        uuid: uuid,
        name: 'Deep Blue Sea.mkv',
        type: FileType.video,
        missingAt: missing ? DateTime.utc(2026, 8, 19) : null,
      ),
      isDeleted: deleted,
    ),
  );

  group("drawn as Bifrost's dialog", () {
    testWidgets('GivenTheFileDetailsAt1280_WhenOpened'
        '_ThenItIsAnAlertDialog560WideWithTodaysTitle', (tester) async {
      await openDetails(tester);

      expect(theDialog(), findsOneWidget);
      expect(
        (tester.widget<AlertDialog>(theDialog()).title! as Text).data,
        localizations(tester).detailsTitle,
      );
      expect(
        tester.getSize(surfaceOf(theDialog())).width,
        BifrostSizes.dialogMax,
      );
    });

    // The plan's global constraint: the minimum window, text at 1.5× and 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
          '_WhenTheFileDetailsAreOpen_ThenItScrollsAndNothingOverflows', (
        tester,
      ) async {
        scaleTheText(tester, scale);
        await openDetails(tester, surfaceSize: const Size(1024, 640));

        expect(tester.takeException(), isNull);
        final window = Offset.zero & const Size(1024, 640);
        final surface = tester.getRect(surfaceOf(theDialog()));
        expect(window.contains(surface.topLeft), isTrue);
        expect(
          window.contains(surface.bottomRight - const Offset(1, 1)),
          isTrue,
        );
        // The last part, folded away under everything else, is reached by
        // scrolling the dialog's content.
        final purge = find.byType(PurgeOnDiskSection);
        final scrollable = find.ancestor(
          of: purge,
          matching: find.byType(Scrollable),
        );
        expect(scrollable, findsWidgets);
        expect(
          tester
              .state<ScrollableState>(scrollable.first)
              .position
              .maxScrollExtent,
          greaterThan(0),
        );
        await tester.ensureVisible(purge);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(purge).bottom, lessThanOrEqualTo(surface.bottom));
      });
    }

    testWidgets('GivenAMissingFile_WhenItsDetailsAreDrawn'
        '_ThenTheStateIsAFailuresLine', (tester) async {
      // A file that cannot be reached: its state is a failure's line, its
      // icon beside its words, so the colour does not carry it alone.
      await openDetails(tester, outcome: aFileThatIs(missing: true));

      tester.expectAFailuresLine(
        FileDetailsView,
        localizations(tester).detailsStateMissing,
      );
    });

    for (final (given, missing) in [
      ('ADeleted', false),
      ('ADeletedAndMissing', true),
    ]) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        final name = mode == ThemeMode.light ? 'Light' : 'Dark';
        testWidgets('Given${given}File_WhenItsDetailsAreDrawn'
            '_ThenTheStateIsADeleteIconBesideWordsInTheTextColour ($name)', (
          tester,
        ) async {
          // A record the owner deleted is a state, not a failure: an icon
          // beside its words, neither in the error colour.
          await openDetails(
            tester,
            themeMode: mode,
            outcome: aFileThatIs(deleted: true, missing: missing),
          );
          final context = tester.element(find.byType(FileDetailsView));

          tester.expectALine(
            FileDetailsView,
            localizations(tester).detailsStateDeleted,
            icon: Icons.delete_outline,
            iconColour: Theme.of(context).colorScheme.onSurfaceVariant,
            wordsColour: BifrostColors.of(context).text,
          );
        });
      }
    }

    testWidgets('GivenAFileThatCanBeReached_WhenItsDetailsAreDrawn'
        '_ThenTheStateIsPlainWords', (tester) async {
      await openDetails(tester, outcome: aFileThatIs());

      expect(
        find.descendant(
          of: find.byType(FileDetailsView),
          matching: find.widgetWithText(
            IconBesideText,
            localizations(tester).detailsStateActive,
          ),
        ),
        findsNothing,
      );
      expect(
        find.text(localizations(tester).detailsStateActive),
        findsOneWidget,
      );
    });

    testWidgets(
      'GivenFactsWithLongValues_WhenDrawn_ThenTheLabelColumnIs140AndValuesWrap',
      (tester) async {
        final long = '${'A very long name of a file on disk ' * 4}.mkv';
        await openDetailsFor(tester, name: long, sizeBytes: 4922880);
        final l10n = localizations(tester);

        expect(tester.takeException(), isNull);
        final label = tester.getRect(find.text(l10n.detailsFileName));
        final value = tester.getRect(find.text(long));
        expect(value.left - label.left, 140);
        expect(value.top, label.top);
        // On several lines, within the dialog.
        final size = tester.getRect(find.text('4.7 MB'));
        expect(value.height, greaterThan(size.height * 1.5));
        expect(
          value.right,
          lessThanOrEqualTo(tester.getRect(surfaceOf(theDialog())).right),
        );
      },
    );

    // Review Focus 4: the details and a question over them follow the
    // application's choice, not the system's.
    for (final (chosen, system) in [
      (ThemeMode.dark, Brightness.light),
      (ThemeMode.light, Brightness.dark),
    ]) {
      final name = chosen == ThemeMode.dark ? 'Dark' : 'Light';
      final other = system == Brightness.dark ? 'Dark' : 'Light';
      testWidgets('Given${name}ChosenOnA${other}System'
          '_WhenAConfirmationAndTheFileDetailsAreOpen_ThenBothAre$name', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = system;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final expected = chosen == ThemeMode.dark
            ? Brightness.dark
            : Brightness.light;
        await openDetails(tester, themeMode: chosen);

        await tester.tap(find.text(localizations(tester).deleteFile).last);
        await tester.pumpAndSettle();
        expect(find.byType(ConfirmationDialog), findsOneWidget);

        for (final dialog in [
          theDialog(),
          find.descendant(
            of: find.byType(ConfirmationDialog),
            matching: find.byType(AlertDialog),
          ),
        ]) {
          expect(Theme.of(tester.element(dialog)).brightness, expected);
          final colour = tester.widget<Material>(surfaceOf(dialog)).color!;
          expect(ThemeData.estimateBrightnessForColor(colour), expected);
        }
      });
    }
  });

  // Review Focus 5: every way out of the details is what it was.
  group('the ways out', () {
    for (final way in WayOut.values) {
      testWidgets('GivenTheFileDetails_WhenLeftByThe${way.label}'
          '_ThenTheyClose', (tester) async {
        final container = await openDetails(tester);

        await leaveBy(tester, way);

        expect(find.byType(FileDetailsView), findsNothing);
        // The file is let go of, as when the dialog is closed.
        expect(container.read(openFileProvider), isNull);
      });
    }

    testWidgets('GivenTheFileDetails_WhenCloseIsPressed_ThenTheyClose', (
      tester,
    ) async {
      final container = await openDetails(tester);

      await tester.tap(
        find.descendant(
          of: theDialog(),
          matching: find.widgetWithText(
            TextButton,
            localizations(tester).preferencesClose,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FileDetailsView), findsNothing);
      expect(container.read(openFileProvider), isNull);
    });

    testWidgets('GivenTheFileDetails_WhenOpened'
        '_ThenTheFocusIsOnTheDialogAndOnNoControlInIt', (tester) async {
      await openDetails(tester);

      final focused = FocusManager.instance.primaryFocus!;
      expect(focused, isA<FocusScopeNode>());
      expect(
        find.descendant(
          of: find.byElementPredicate((element) => element == focused.context),
          matching: find.byType(FileDetailsView),
        ),
        findsOneWidget,
        reason: "the dialog's own scope has the focus",
      );
    });
  });
}
