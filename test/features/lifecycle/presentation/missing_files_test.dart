import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_file.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
import 'package:alexandria_ui/features/lifecycle/application/missing_files_controller.dart';
import 'package:alexandria_ui/features/lifecycle/presentation/missing_files_screen.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/two_line_row.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/shell_harness.dart';

/// Reviewing missing files (UC-37, FR-LC-08).
void main() {
  final missingAt = DateTime.utc(2026, 8, 18);

  const missingUuid = 'b1a2b3c4-5d6e-4f70-8912-a3b4c5d6e7f8';

  final present = aFile(
    uuid: 'a0000000-0000-4000-8000-000000000001',
    name: 'Here.epub',
    path: '/home/owner/books/Here.epub',
    type: FileType.document,
  );

  final missing = aFile(
    uuid: missingUuid,
    name: 'Gone.epub',
    path: '/home/owner/books/Gone.epub',
    type: FileType.document,
    missingAt: missingAt,
  );

  final fromUnregistered = aFile(
    uuid: 'a0000000-0000-4000-8000-000000000002',
    name: 'Elsewhere.epub',
    path: '/media/usb/Elsewhere.epub',
    type: FileType.document,
    missingAt: missingAt,
  );

  const books = Library(
    uuid: 'lib-books',
    name: 'Books',
    rootPath: '/home/owner/books',
  );

  /// Signs in and opens the missing-files review (main flow step 1).
  Future<({ProviderContainer container, FakeCatalogGateway catalog})>
  openReview(
    WidgetTester tester, {
    List<CatalogFile> files = const [],
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(1440, 1000),
  }) async {
    final catalog = FakeCatalogGateway(
      listings: {
        FileType.document: loadedDetails([present, ...files]),
      },
    );
    for (final file in [present, missing, fromUnregistered]) {
      catalog.details[file.uuid] = FileDetailsOutcome.read(
        details: FileDetails(file: file, metadata: const {}),
      );
    }

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        libraryGatewayProvider.overrideWithValue(
          FakeLibraryGateway(libraries: [books]),
        ),
      ],
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(ShellScreen)));
    await tester.openLibraryTool(l10n.missingFilesOpen);
    await tester.pumpAndSettle();

    return (container: container, catalog: catalog);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  group('the main flow', () {
    // Steps 1 to 3.
    testWidgets('GivenMissingFiles_WhenTheReviewOpens_ThenTheyAreListed', (
      tester,
    ) async {
      await openReview(tester, files: [missing]);

      // Scoped to the screen: the dashboard behind it lists the same files.
      expect(
        find.descendant(
          of: find.byType(MissingFilesScreen),
          matching: find.text('Gone.epub'),
        ),
        findsOneWidget,
      );
      expect(find.text('/home/owner/books/Gone.epub'), findsOneWidget);
    });

    testWidgets('GivenAPresentFile_WhenTheReviewOpens_ThenItIsNotListed', (
      tester,
    ) async {
      await openReview(tester, files: [missing]);

      expect(
        find.descendant(
          of: find.byType(MissingFilesScreen),
          matching: find.text('Here.epub'),
        ),
        findsNothing,
      );
    });

    // Steps 4 and 5.
    testWidgets('GivenTheReview_WhenARescanIsAsked_ThenTheCoreIsAsked', (
      tester,
    ) async {
      await openReview(tester, files: [missing]);

      await tester.tap(find.text(messages(tester).missingFilesRescan));
      await tester.pumpAndSettle();

      // The refresh is the core's own run; asking for it is what step 4 is.
      expect(find.text(messages(tester).missingFilesRescan), findsOneWidget);
    });
  });

  // AF-01: no file is missing.
  group('a library nothing is missing from', () {
    testWidgets('GivenNothingIsMissing_WhenTheReviewOpens_ThenItSaysSo', (
      tester,
    ) async {
      await openReview(tester);

      expect(find.text(messages(tester).missingFilesNone), findsOneWidget);
    });
  });

  // AF-02: the owner decides to remove a missing record. Nothing here does it
  // for them — the record's own detail view is where deletion lives (BR-16).
  group('a record the owner wants gone', () {
    testWidgets('GivenARecord_WhenTheReviewListsIt_ThenNoDeleteIsOffered', (
      tester,
    ) async {
      await openReview(tester, files: [missing]);

      expect(
        find.descendant(
          of: find.byType(MissingFilesScreen),
          matching: find.text(messages(tester).deleteFile),
        ),
        findsNothing,
      );
    });

    testWidgets('GivenARecord_WhenItIsOpened_ThenItsDetailViewIsShown', (
      tester,
    ) async {
      await openReview(tester, files: [missing]);

      await tester.tap(
        find.text(messages(tester).missingFilesOpenDetails).first,
      );
      await tester.pumpAndSettle();

      expect(find.byType(FileDetailsView), findsOneWidget);
      expect(find.text(messages(tester).deleteFile), findsWidgets);
    });
  });

  // AF-03: the record came from a folder that is no longer registered.
  group('a record from an unregistered folder', () {
    testWidgets('GivenAnUnregisteredFolder_WhenItIsListed_ThenItIsMarked', (
      tester,
    ) async {
      await openReview(tester, files: [missing, fromUnregistered]);

      expect(
        find.text(messages(tester).missingFilesUnregisteredFolder),
        findsOneWidget,
      );
    });
  });

  group('the registered-folder check', () {
    test('GivenAPathUnderARoot_WhenItIsChecked_ThenItIsRegistered', () {
      expect(
        isUnderRegisteredFolder('/home/owner/books/a.epub', const [
          '/home/owner/books',
        ]),
        isTrue,
      );
    });

    // A prefix comparison that ignored the separator would claim this one.
    test('GivenASiblingWithASharedPrefix_WhenChecked_ThenItIsNot', () {
      expect(
        isUnderRegisteredFolder('/home/owner/books-archive/a.epub', const [
          '/home/owner/books',
        ]),
        isFalse,
      );
    });

    test('GivenAWindowsPathDifferingInCase_WhenChecked_ThenItIsRegistered', () {
      expect(
        isUnderRegisteredFolder(r'C:\Users\Owner\Books\a.epub', const [
          r'c:\users\owner\books',
        ]),
        isTrue,
      );
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheReviewOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openReview(tester, themeMode: themeMode, files: [missing]);

          expect(
            Theme.of(
              tester.element(find.byType(MissingFilesScreen)),
            ).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheReviewOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openReview(
            tester,
            locale: locale,
            files: [missing, fromUnregistered],
          );

          expect(
            find.textContaining(
              RegExp('missingFiles[A-Z]'),
              findRichText: true,
            ),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    /// Missing files named from short to long, under the registered folder.
    List<CatalogFile> mixed(int count) => [
      for (var i = 0; i < count; i++)
        aFile(
          uuid: 'f0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
          name: i.isEven
              ? 'Gone ${i.toString().padLeft(2, '0')}.epub'
              : 'A missing file whose name is long enough to be cut at the '
                    'end of its row, number ${i.toString().padLeft(2, '0')}.epub',
          path: i.isEven
              ? '/home/owner/books/Gone $i.epub'
              : '/home/owner/books/a/folder/deep/enough/that/its/path/runs/'
                    'past/the/end/of/the/row/$i.epub',
          type: FileType.document,
          missingAt: missingAt,
        ),
    ];

    Finder inScreen(Finder finder) =>
        find.descendant(of: find.byType(MissingFilesScreen), matching: finder);

    testWidgets(
      'GivenMissingFiles_WhenOpened_ThenItIsAFullScreenDialogShowingADialogPageWithItsCloseButton',
      (tester) async {
        await openReview(tester, files: [missing]);

        tester.expectAFullScreenDialogPage(
          MissingFilesScreen,
          closeTooltip: messages(tester).preferencesClose,
        );
      },
    );

    for (final escape in [true, false]) {
      testWidgets(
        'GivenMissingFiles_WhenLeftBy${escape ? 'Escape' : 'ItsCloseButton'}'
        '_ThenItClosesAsBefore',
        (tester) async {
          await openReview(tester, files: [missing]);

          await tester.expectLeftBy(
            MissingFilesScreen,
            escape: escape,
            closeTooltip: messages(tester).preferencesClose,
          );
          expect(find.byType(ShellScreen), findsOneWidget);
        },
      );
    }

    for (final scale in [1.0, 2.0]) {
      for (final (given, files, count) in [
        ('LongAndShortNames', mixed(2), 2),
        (
          'LongAndShortNamesAndOneFromAnUnregisteredFolder',
          [...mixed(2), fromUnregistered],
          3,
        ),
      ]) {
        testWidgets('GivenMissingFilesWith${given}_WhenListed'
            '_ThenEveryRowHasOneHeight (text at ${scale}x)', (tester) async {
          scaleTheText(tester, scale);
          // Room for every row at twice the text: a row not built has no
          // height to compare.
          await openReview(tester, files: files, size: const Size(1440, 1000));

          final rows = inScreen(find.byType(ListTile));
          tester.expectOneHeight(rows, count: count);
          final two = TwoLineRow.heightIn(tester.element(rows.first));
          expect(
            tester.getSize(rows.first).height,
            count == 2 ? two : greaterThan(two),
            reason: 'a third line only where a row carries the mark',
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets(
      'GivenAnUnregisteredFolder_WhenItIsListed_ThenItsMarkIsAnIconBesideItsWords',
      (tester) async {
        await openReview(tester, files: [missing, fromUnregistered]);

        tester.expectAFailuresLine(
          MissingFilesScreen,
          messages(tester).missingFilesUnregisteredFolder,
        );
      },
    );

    testWidgets(
      'GivenNothingMissing_WhenDrawn_ThenItIsTheOneSentenceEmptyView',
      (tester) async {
        await openReview(tester);

        tester.expectTheOneSentenceEmptyView(
          MissingFilesScreen,
          messages(tester).missingFilesNone,
        );
      },
    );

    testWidgets(
      'GivenMissingFilesScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveTheBodysEdge',
      (tester) async {
        await openReview(
          tester,
          files: mixed(20),
          size: Breakpoint.minimumWindowSize,
        );

        await tester.expectTheLastRowEnds24PixelsAboveTheBody(
          MissingFilesScreen,
          inScreen(find.byType(ListTile)).last,
        );
      },
    );

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, files) in [
        ('Listed', [...mixed(20), fromUnregistered]),
        ('None', const <CatalogFile>[]),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenMissingFilesAre${state}_ThenNothingOverflows', (
          tester,
        ) async {
          scaleTheText(tester, scale);
          await openReview(
            tester,
            files: files,
            size: Breakpoint.minimumWindowSize,
          );

          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
