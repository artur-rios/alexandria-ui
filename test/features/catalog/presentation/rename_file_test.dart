import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/failures/failure_messages.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_name.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/presentation/rename_file_dialog.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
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
import '../../../support/fake_library_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';

/// Renaming a file (UC-17, FR-ME-04, FR-ME-05).
void main() {
  const uuid = '6a1f8c30-5b2e-4d71-9f03-1c2b3a4d5e6f';

  FileDetails aNote({bool isDeleted = false}) => FileDetails(
    file: aFile(uuid: uuid, name: 'Deep Blue Sea.md'),
    isDeleted: isDeleted,
  );

  /// Signs in, opens the notes listing, and opens the rename dialog on the one
  /// file in it.
  Future<(ProviderContainer, FakeCatalogGateway)> openDialog(
    WidgetTester tester, {
    FileDetails? details,
    List<FileRenameOutcome> outcomes = const [],
    HostFileSystem host = HostFileSystem.posix,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size surfaceSize = const Size(1440, 1000),
  }) async {
    final loaded = details ?? aNote();
    final gateway = FakeCatalogGateway(
      listings: {
        FileType.text: CatalogListing.loaded(files: [loaded]),
      },
    );
    gateway.details[loaded.file.uuid] = FileDetailsOutcome.read(
      details: loaded,
    );
    gateway.renameOutcomes.addAll(outcomes);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: surfaceSize,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(gateway),
        hostFileSystemProvider.overrideWithValue(host),
      ],
    );

    // Reached from the folder holding it.
    await tester.pumpAndSettle();
    await tester.openFolderHolding(FileType.text);
    await openDetailsOf(tester, 'Deep Blue Sea.md');
    await tester.pumpAndSettle();

    if (!loaded.isDeleted) {
      // Main flow step 1: renaming is offered from the file's detail view.
      // Scrolled to first: in a small window it is below the details' fold.
      await tester.ensureVisible(find.byIcon(Icons.drive_file_rename_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.drive_file_rename_outline));
      await tester.pumpAndSettle();
    }

    return (container, gateway);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  Future<void> enter(WidgetTester tester, String name) async {
    await tester.enterText(
      find.descendant(
        of: find.byType(RenameFileDialog),
        matching: find.byType(TextField),
      ),
      name,
    );
    await tester.pump();
  }

  Future<void> rename(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(RenameFileDialog),
        matching: find.widgetWithText(
          FilledButton,
          messages(tester).renameSubmit,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('the main flow', () {
    testWidgets('GivenAFile_WhenItsDetailsOpen_ThenRenamingIsOffered', (
      tester,
    ) async {
      await openDialog(tester);

      expect(find.byType(RenameFileDialog), findsOneWidget);
    });

    testWidgets('GivenTheDialogOpens_WhenItIsShown_ThenItHoldsTheCurrentName', (
      tester,
    ) async {
      await openDialog(tester);

      expect(
        find.descendant(
          of: find.byType(RenameFileDialog),
          matching: find.text('Deep Blue Sea.md'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('GivenANewName_WhenItIsSubmitted_ThenItGoesToTheCore', (
      tester,
    ) async {
      final (_, gateway) = await openDialog(tester);

      await enter(tester, 'Deep Blue Sea (1999).md');
      await rename(tester);

      expect(gateway.renames, hasLength(1));
      expect(gateway.renames.single.name, 'Deep Blue Sea (1999).md');
      expect(gateway.renames.single.uuid, uuid);
    });

    testWidgets('GivenTheCoreRenamesIt_WhenItAnswers_ThenTheDialogCloses', (
      tester,
    ) async {
      await openDialog(tester);

      await enter(tester, 'Blue.md');
      await rename(tester);

      expect(find.byType(RenameFileDialog), findsNothing);
    });

    // FR-ME-05: the listing and the detail view read the core again, so the
    // new name shows up without a manual refresh.
    testWidgets('GivenARename_WhenItIsStored_ThenTheListingIsReadAgain', (
      tester,
    ) async {
      final (container, _) = await openDialog(tester);
      final libraries =
          container.read(libraryGatewayProvider) as FakeLibraryGateway;
      final before = libraries.readsMade.length;

      await enter(tester, 'Blue.md');
      await rename(tester);

      expect(libraries.readsMade.length, greaterThan(before));
    });

    // The whitespace is a typing artifact, and on Windows the filesystem would
    // strip it anyway — leaving the catalog and the disk disagreeing.
    testWidgets(
      'GivenSurroundingWhitespace_WhenItIsSubmitted_ThenItIsTrimmed',
      (tester) async {
        final (_, gateway) = await openDialog(tester);

        await enter(tester, '  Blue.md  ');
        await rename(tester);

        expect(gateway.renames.single.name, 'Blue.md');
      },
    );

    testWidgets(
      'GivenADeletedRecord_WhenItsDetailsOpen_ThenRenamingIsNotOffered',
      (tester) async {
        await openDialog(tester, details: aNote(isDeleted: true));

        expect(find.byIcon(Icons.drive_file_rename_outline), findsNothing);
      },
    );
  });

  // AF-01: the name is empty or holds a forbidden character.
  group('a name the dialog refuses', () {
    testWidgets('GivenAnEmptyName_WhenItIsSubmitted_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final (_, gateway) = await openDialog(tester);

      await enter(tester, '');
      await rename(tester);

      expect(gateway.renames, isEmpty);
      expect(find.text(messages(tester).renameErrorEmpty), findsOneWidget);
    });

    testWidgets('GivenASeparator_WhenItIsSubmitted_ThenTheFieldIsMarked', (
      tester,
    ) async {
      final (_, gateway) = await openDialog(tester);

      await enter(tester, 'folder/Blue.md');
      await rename(tester);

      expect(gateway.renames, isEmpty);
      expect(find.text(messages(tester).renameErrorForbidden), findsOneWidget);
    });

    // The rule is the host's, and this one is running as Windows.
    testWidgets('GivenAColonOnWindows_WhenItIsSubmitted_ThenTheFieldIsMarked', (
      tester,
    ) async {
      final (_, gateway) = await openDialog(
        tester,
        host: HostFileSystem.windows,
      );

      await enter(tester, 'Blue: the album.md');
      await rename(tester);

      expect(gateway.renames, isEmpty);
      expect(find.text(messages(tester).renameErrorForbidden), findsOneWidget);
    });

    testWidgets('GivenAColonOnLinux_WhenItIsSubmitted_ThenItIsSent', (
      tester,
    ) async {
      final (_, gateway) = await openDialog(tester);

      await enter(tester, 'Blue: the album.md');
      await rename(tester);

      expect(gateway.renames, hasLength(1));
    });

    testWidgets('GivenAMarkedField_WhenItIsEditedAgain_ThenTheMarkIsDropped', (
      tester,
    ) async {
      await openDialog(tester);

      await enter(tester, '');
      await rename(tester);
      await enter(tester, 'Blue.md');

      expect(find.text(messages(tester).renameErrorEmpty), findsNothing);
    });
  });

  // AF-02: the core reports a disk failure.
  group('a rename the disk refused', () {
    const diskFailure = FileRenameOutcome.failed(
      failure: Failure.disk(family: CoreStatusFamily.file, code: FILE_ERR_DISK),
    );

    testWidgets('GivenADiskFailure_WhenItIsReported_ThenTheDialogStaysOpen', (
      tester,
    ) async {
      await openDialog(tester, outcomes: const [diskFailure]);

      await enter(tester, 'Blue.md');
      await rename(tester);

      expect(find.byType(RenameFileDialog), findsOneWidget);
    });

    testWidgets(
      'GivenADiskFailure_WhenItIsReported_ThenNothingChangedIsStated',
      (tester) async {
        await openDialog(tester, outcomes: const [diskFailure]);

        await enter(tester, 'Blue.md');
        await rename(tester);

        expect(
          find.text(messages(tester).renameNothingChanged),
          findsOneWidget,
        );
      },
    );

    testWidgets('GivenADiskFailure_WhenTheOwnerRetries_ThenItIsSentAgain', (
      tester,
    ) async {
      final (_, gateway) = await openDialog(
        tester,
        outcomes: const [diskFailure],
      );

      await enter(tester, 'Blue.md');
      await rename(tester);
      await rename(tester);

      expect(gateway.renames, hasLength(2));
      expect(find.byType(RenameFileDialog), findsNothing);
    });
  });

  // AF-03: the core reports the file as not found.
  group('a file the core no longer has', () {
    const gone = FileRenameOutcome.failed(
      failure: Failure.notFound(
        family: CoreStatusFamily.file,
        code: FILE_ERR_NOT_FOUND,
      ),
    );

    testWidgets('GivenTheRecordIsGone_WhenItIsRenamed_ThenTheDialogCloses', (
      tester,
    ) async {
      await openDialog(tester, outcomes: const [gone]);

      await enter(tester, 'Blue.md');
      await rename(tester);

      expect(find.byType(RenameFileDialog), findsNothing);
    });

    testWidgets('GivenTheRecordIsGone_WhenItIsRenamed_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openDialog(tester, outcomes: const [gone]);

      await enter(tester, 'Blue.md');
      await rename(tester);

      expect(find.text(messages(tester).detailsNotFound), findsOneWidget);
    });

    /// The notice that says the file is not there.
    Finder theNotice() => find.ancestor(
      of: find.text(lookupAppLocalizations(const Locale('en')).detailsNotFound),
      matching: find.byType(AlertDialog),
    );

    testWidgets('GivenAFileThatIsNotFound_WhenTold'
        '_ThenTheNoticeIsAnAlertDialogWithNoTitleAndItsCloseButton', (
      tester,
    ) async {
      await openDialog(tester, outcomes: const [gone]);

      await enter(tester, 'Blue.md');
      await rename(tester);

      expect(theNotice(), findsOneWidget);
      // Decision 20: no title, which Bifrost's layout would require; drawn
      // by the theme, inside Bifrost's route.
      expect(tester.widget<AlertDialog>(theNotice()).title, isNull);
      expect(
        find.ancestor(
          of: theNotice(),
          matching: find.byType(BifrostWindowClassScope),
        ),
        findsOneWidget,
      );
      final close = find.descendant(
        of: theNotice(),
        matching: find.widgetWithText(
          FilledButton,
          messages(tester).preferencesClose,
        ),
      );
      expect(close, findsOneWidget);
      expect(
        buttonHasTheFocus(
          tester,
          find.descendant(
            of: close,
            matching: find.text(messages(tester).preferencesClose),
          ),
        ),
        isTrue,
      );
    });

    // Review Focus 5: every way out of the notice is what it was.
    for (final way in [...WayOut.values, null]) {
      final by = way?.label ?? 'CloseButton';
      testWidgets('GivenTheNoticeThatAFileIsNotFound_WhenLeftBy$by'
          '_ThenItCloses', (tester) async {
        await openDialog(tester, outcomes: const [gone]);
        await enter(tester, 'Blue.md');
        await rename(tester);
        expect(theNotice(), findsOneWidget);

        if (way == null) {
          await tester.tap(
            find.descendant(
              of: theNotice(),
              matching: find.text(messages(tester).preferencesClose),
            ),
          );
          await tester.pumpAndSettle();
        } else {
          await leaveBy(tester, way);
        }

        expect(theNotice(), findsNothing);
      });
    }
  });

  // AF-04: the new name equals the current one.
  group('a name that did not change', () {
    testWidgets('GivenTheSameName_WhenItIsSubmitted_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final (_, gateway) = await openDialog(tester);

      await rename(tester);

      expect(gateway.renames, isEmpty);
    });

    testWidgets('GivenTheSameName_WhenItIsSubmitted_ThenTheDialogCloses', (
      tester,
    ) async {
      await openDialog(tester);

      await rename(tester);

      expect(find.byType(RenameFileDialog), findsNothing);
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheDialogOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openDialog(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(RenameFileDialog))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheDialogOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openDialog(
            tester,
            locale: locale,
            outcomes: const [
              FileRenameOutcome.failed(
                failure: Failure.disk(
                  family: CoreStatusFamily.file,
                  code: FILE_ERR_DISK,
                ),
              ),
            ],
          );

          await enter(tester, 'Blue.md');
          await rename(tester);

          expect(
            find.textContaining('rename', findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });

  /// The form's dialog: the `AlertDialog` it is drawn in.
  Finder theDialog() => find.descendant(
    of: find.byType(RenameFileDialog),
    matching: find.byType(AlertDialog),
  );

  /// The dialog's own surface, as wide and as tall as it is drawn.
  Finder surface() =>
      find.descendant(of: theDialog(), matching: find.byType(Material)).first;

  group("drawn as Bifrost's dialog", () {
    const diskFailure = FileRenameOutcome.failed(
      failure: Failure.disk(family: CoreStatusFamily.file, code: FILE_ERR_DISK),
    );

    testWidgets('GivenRenameFileDialogAt1280_WhenOpened'
        '_ThenItIsAnAlertDialog560WideWithTodaysTitle', (tester) async {
      await openDialog(tester, surfaceSize: const Size(1280, 800));

      expect(theDialog(), findsOneWidget);
      expect(
        (tester.widget<AlertDialog>(theDialog()).title! as Text).data,
        messages(tester).renameTitle,
      );
      expect(tester.getSize(surface()).width, BifrostSizes.dialogMax);
    });

    // The plan's global constraint: the minimum window, text at 1.5× and 2×,
    // with the most the form can show.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
          '_WhenRenameFileDialogIsOpen_ThenItScrollsAndNothingOverflows', (
        tester,
      ) async {
        scaleTheText(tester, scale);
        await openDialog(
          tester,
          surfaceSize: const Size(1024, 640),
          outcomes: const [diskFailure],
        );
        await enter(tester, 'Blue.md');
        await rename(tester);

        expect(tester.takeException(), isNull);
        final dialog = tester.getRect(surface());
        expect(dialog.top, greaterThanOrEqualTo(0));
        expect(dialog.bottom, lessThanOrEqualTo(640));
        final lastPart = find.text(messages(tester).renameNothingChanged);
        final scrollable = find.ancestor(
          of: lastPart,
          matching: find.byType(Scrollable),
        );
        expect(scrollable, findsWidgets);

        await tester.ensureVisible(lastPart);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(lastPart).bottom,
          lessThanOrEqualTo(tester.getRect(surface()).bottom),
        );
      });
    }

    testWidgets('GivenADiskFailure_WhenItIsReported'
        '_ThenItIsAnErrorIconBesideItsWords', (tester) async {
      await openDialog(tester, outcomes: const [diskFailure]);

      await enter(tester, 'Blue.md');
      await rename(tester);

      tester.expectAFailuresLine(
        RenameFileDialog,
        const Failure.disk(
          family: CoreStatusFamily.file,
          code: FILE_ERR_DISK,
        ).localizedMessage(messages(tester)),
      );
      // What did not change stays the muted small words under it.
      expect(
        find.descendant(
          of: find.byType(RenameFileDialog),
          matching: find.widgetWithText(
            IconBesideText,
            messages(tester).renameNothingChanged,
          ),
        ),
        findsNothing,
      );
    });
  });

  // Review Focus 5: every way out of the form is what it was, and the
  // keyboard starts in its first field.
  group('the ways out', () {
    testWidgets(
      'GivenRenameFileDialog_WhenOpened_ThenItsFirstFieldHasTheFocus',
      (tester) async {
        await openDialog(tester, surfaceSize: const Size(1440, 1000));

        expect(
          fieldHasTheFocus(
            tester,
            find.descendant(
              of: find.byType(RenameFileDialog),
              matching: find.byType(TextField),
            ),
          ),
          isTrue,
        );
      },
    );

    for (final way in [...WayOut.values, null]) {
      final by = way?.label ?? 'Cancel';
      testWidgets('GivenRenameFileDialog_WhenLeftBy$by'
          '_ThenItClosesAndNothingIsWritten', (tester) async {
        final (_, gateway) = await openDialog(
          tester,
          surfaceSize: const Size(1440, 1000),
        );

        if (way == null) {
          await tester.tap(
            find.descendant(
              of: find.byType(RenameFileDialog),
              matching: find.widgetWithText(
                TextButton,
                messages(tester).cancel,
              ),
            ),
          );
          await tester.pumpAndSettle();
        } else {
          await leaveBy(tester, way);
        }

        expect(find.byType(RenameFileDialog), findsNothing);
        expect(gateway.renames, isEmpty);
        // Back on the file's details, which stay open.
        expect(find.byType(FileDetailsView), findsOneWidget);
      });
    }
  });
}
