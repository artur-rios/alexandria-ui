import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_file.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/lifecycle/domain/lifecycle_gateway.dart';
import 'package:alexandria_ui/features/lifecycle/presentation/deleted_items_screen.dart';
import 'package:alexandria_ui/features/organization/domain/bookmark.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/two_line_row.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_bookmarks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_lifecycle_gateway.dart';
import '../../../support/shell_harness.dart';

/// Browsing and restoring deleted items (UC-34, FR-LC-03, FR-LC-04).
void main() {
  /// A fixed present, so a retention countdown is a fact and not a race.
  final now = DateTime.utc(2026, 8, 20, 12);

  const bookUuid = 'b1a2b3c4-5d6e-4f70-8912-a3b4c5d6e7f8';

  final recentlyDeleted = aFile(
    uuid: bookUuid,
    name: 'Solaris.epub',
    type: FileType.document,
    deletedAt: now.subtract(const Duration(days: 4)),
  );

  final longDeleted = aFile(
    uuid: 'e1a2b3c4-5d6e-4f70-8912-a3b4c5d6e7f8',
    name: 'Old notes.md',
    type: FileType.text,
    deletedAt: now.subtract(const Duration(days: 31)),
  );

  final deletedBookmark = Bookmark(
    uuid: 'bm-1',
    url: 'https://example.org/notes',
    title: 'Saved article',
    isDeleted: true,
    deletedAt: now.subtract(const Duration(days: 1)),
  );

  /// Signs in and opens the deleted-items view (main flow step 1).
  Future<({ProviderContainer container, FakeLifecycleGateway lifecycle})>
  openDeleted(
    WidgetTester tester, {
    Map<FileType, CatalogListing>? deleted,
    List<Bookmark> bookmarks = const [],
    List<LifecycleWrite> outcomes = const [],
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(1440, 1000),
  }) async {
    // A file in the active catalog, so the dashboard is not the first-run
    // block — which is where the view is reached from.
    final catalog = FakeCatalogGateway(
      listings: {
        FileType.document: loadedDetails([aFile()]),
      },
      deleted:
          deleted ??
          {
            FileType.document: loadedDetails([recentlyDeleted]),
          },
    );

    final bookmarkGateway = FakeBookmarkGateway()
      ..deletedBookmarks.addAll(bookmarks);
    final lifecycle = FakeLifecycleGateway()..outcomes.addAll(outcomes);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        bookmarkGatewayProvider.overrideWithValue(bookmarkGateway),
        lifecycleGatewayProvider.overrideWithValue(lifecycle),
        clockProvider.overrideWithValue(() => now),
      ],
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(ShellScreen)));
    await tester.openLibraryTool(l10n.deletedItemsOpen);
    await tester.pumpAndSettle();

    return (container: container, lifecycle: lifecycle);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  group('the main flow', () {
    // Steps 1 to 3.
    testWidgets('GivenDeletedRecords_WhenTheViewOpens_ThenTheyAreListed', (
      tester,
    ) async {
      await openDeleted(tester, bookmarks: [deletedBookmark]);

      expect(find.text('Solaris.epub'), findsOneWidget);
      expect(find.text('Saved article'), findsOneWidget);
    });

    // Step 3: FR-LC-03's countdown.
    testWidgets('GivenARecentDeletion_WhenItIsListed_ThenTheDaysLeftAreShown', (
      tester,
    ) async {
      await openDeleted(tester);

      expect(
        find.text(messages(tester).retentionRemaining(26)),
        findsOneWidget,
      );
    });

    // Steps 4 to 6.
    testWidgets('GivenARecord_WhenItIsRestored_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openDeleted(tester);

      await tester.tap(find.text(messages(tester).restoreRecord));
      await tester.pumpAndSettle();

      expect(opened.lifecycle.restored, [bookUuid]);
    });

    testWidgets('GivenABookmark_WhenItIsRestored_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openDeleted(
        tester,
        deleted: const {},
        bookmarks: [deletedBookmark],
      );

      await tester.tap(find.text(messages(tester).restoreRecord));
      await tester.pumpAndSettle();

      expect(opened.lifecycle.restored, ['bm-1']);
    });
  });

  // AF-01: nothing is deleted.
  group('a library nothing has been deleted from', () {
    testWidgets('GivenNothingIsDeleted_WhenTheViewOpens_ThenItSaysSo', (
      tester,
    ) async {
      await openDeleted(tester, deleted: const {});

      expect(find.text(messages(tester).deletedItemsNone), findsOneWidget);
    });
  });

  // AF-02: the retention window has elapsed.
  group('a record past its retention window', () {
    testWidgets(
      'GivenTheWindowElapsed_WhenItIsListed_ThenRestoreIsNotOffered',
      (tester) async {
        await openDeleted(
          tester,
          deleted: {
            FileType.text: loadedDetails([longDeleted]),
          },
        );

        expect(find.text('Old notes.md'), findsOneWidget);
        expect(find.text(messages(tester).retentionElapsed), findsOneWidget);
        expect(find.text(messages(tester).restoreRecord), findsNothing);
      },
    );
  });

  // AF-03: the core reports the record as not found.
  group('a record the core no longer has', () {
    testWidgets('GivenItIsGone_WhenItIsRestored_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openDeleted(
        tester,
        outcomes: const [
          LifecycleWrite.failed(
            failure: Failure.notFound(
              family: CoreStatusFamily.file,
              code: FILE_ERR_NOT_FOUND,
            ),
          ),
        ],
      );

      await tester.tap(find.text(messages(tester).restoreRecord));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).restoreNotFound), findsOneWidget);
    });
  });

  // AF-04: the file went missing on disk since the deletion. The core marks
  // it, and restoring shows what the core answers.
  group('a restored file whose bytes are gone', () {
    testWidgets('GivenItIsMissing_WhenItIsRestored_ThenTheListingShowsThat', (
      tester,
    ) async {
      final catalog = FakeCatalogGateway(
        listings: {
          FileType.document: loadedDetails([
            aFile(
              uuid: bookUuid,
              name: 'Solaris.epub',
              type: FileType.document,
              missingAt: now,
            ),
          ]),
        },
        deleted: {
          FileType.document: loadedDetails([recentlyDeleted]),
        },
      );
      final lifecycle = FakeLifecycleGateway();

      await tester.pumpShell(
        surfaceSize: const Size(1440, 1000),
        extraOverrides: <Override>[
          catalogGatewayProvider.overrideWithValue(catalog),
          bookmarkGatewayProvider.overrideWithValue(FakeBookmarkGateway()),
          lifecycleGatewayProvider.overrideWithValue(lifecycle),
          clockProvider.overrideWithValue(() => now),
        ],
      );

      await tester.openLibraryTool(messages(tester).deletedItemsOpen);
      await tester.pumpAndSettle();
      await tester.tap(find.text(messages(tester).restoreRecord));
      await tester.pumpAndSettle();

      // The record came back through the core, and the missing marking is the
      // core's own — nothing here decides it.
      expect(lifecycle.restored, [bookUuid]);
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheViewOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openDeleted(tester, themeMode: themeMode);

          expect(
            Theme.of(
              tester.element(find.byType(DeletedItemsScreen)),
            ).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenARestoreFails_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openDeleted(
            tester,
            locale: locale,
            bookmarks: [deletedBookmark],
            outcomes: const [
              LifecycleWrite.failed(
                failure: Failure.notFound(
                  family: CoreStatusFamily.file,
                  code: FILE_ERR_NOT_FOUND,
                ),
              ),
            ],
          );

          await tester.tap(find.text(messages(tester).restoreRecord).first);
          await tester.pumpAndSettle();

          expect(
            find.textContaining(
              RegExp('(deletedItems|restore|retention)[A-Z]'),
              findRichText: true,
            ),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    /// Deleted files named from short to long, the odd ones past their
    /// retention window.
    List<CatalogFile> mixed(int count) => [
      for (var i = 0; i < count; i++)
        aFile(
          uuid: 'd0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
          name: i.isEven
              ? 'Notes ${i.toString().padLeft(2, '0')}.md'
              : 'A deleted file whose name is long enough to be cut at the end '
                    'of its row, number ${i.toString().padLeft(2, '0')}.md',
          type: FileType.text,
          deletedAt: now.subtract(Duration(days: i.isEven ? 4 : 31)),
        ),
    ];

    Finder inScreen(Finder finder) =>
        find.descendant(of: find.byType(DeletedItemsScreen), matching: finder);

    testWidgets(
      'GivenDeletedItems_WhenOpened_ThenItIsAFullScreenDialogShowingADialogPageWithItsCloseButton',
      (tester) async {
        await openDeleted(tester);

        tester.expectAFullScreenDialogPage(
          DeletedItemsScreen,
          closeTooltip: messages(tester).preferencesClose,
        );
      },
    );

    for (final escape in [true, false]) {
      testWidgets(
        'GivenDeletedItems_WhenLeftBy${escape ? 'Escape' : 'ItsCloseButton'}'
        '_ThenItClosesAsBefore',
        (tester) async {
          await openDeleted(tester);

          await tester.expectLeftBy(
            DeletedItemsScreen,
            escape: escape,
            closeTooltip: messages(tester).preferencesClose,
          );
          expect(find.byType(ShellScreen), findsOneWidget);
        },
      );
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'GivenRecordsWithLongAndShortNamesInAndPastTheirWindow_WhenListed'
        '_ThenEveryRowHasOneHeight (text at ${scale}x)',
        (tester) async {
          scaleTheText(tester, scale);
          await openDeleted(
            tester,
            deleted: {FileType.text: loadedDetails(mixed(2))},
            bookmarks: [deletedBookmark],
            size: Breakpoint.minimumWindowSize,
          );

          final rows = inScreen(find.byType(ListTile));
          tester.expectOneHeight(rows, count: 3);
          expect(
            tester.getSize(rows.first).height,
            TwoLineRow.heightIn(tester.element(rows.first)),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'GivenNothingDeleted_WhenDrawn_ThenItIsTheOneSentenceEmptyView',
      (tester) async {
        await openDeleted(tester, deleted: const {});

        tester.expectTheOneSentenceEmptyView(
          DeletedItemsScreen,
          messages(tester).deletedItemsNone,
        );
      },
    );

    testWidgets(
      'GivenRecordsScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveTheBodysEdge',
      (tester) async {
        await openDeleted(
          tester,
          deleted: {FileType.text: loadedDetails(mixed(20))},
          size: Breakpoint.minimumWindowSize,
        );

        await tester.expectTheLastRowEnds24PixelsAboveTheBody(
          DeletedItemsScreen,
          inScreen(find.byType(ListTile)).last,
        );
      },
    );

    testWidgets('GivenANotice_WhenDrawn_ThenItIsAnIconBesideItsWords', (
      tester,
    ) async {
      await openDeleted(
        tester,
        outcomes: const [
          LifecycleWrite.failed(
            failure: Failure.notFound(
              family: CoreStatusFamily.file,
              code: FILE_ERR_NOT_FOUND,
            ),
          ),
        ],
      );

      await tester.tap(find.text(messages(tester).restoreRecord));
      await tester.pumpAndSettle();

      tester.expectAFailuresLine(
        DeletedItemsScreen,
        messages(tester).restoreNotFound,
      );
      expect(
        inScreen(
          find.widgetWithText(TextButton, messages(tester).editorDismiss),
        ),
        findsOneWidget,
      );
    });

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, files) in [
        ('Listed', mixed(20)),
        ('None', const <CatalogFile>[]),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenDeletedItemsAre${state}_ThenNothingOverflows', (
          tester,
        ) async {
          scaleTheText(tester, scale);
          await openDeleted(
            tester,
            deleted: files.isEmpty
                ? const {}
                : {FileType.text: loadedDetails(files)},
            size: Breakpoint.minimumWindowSize,
          );

          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
