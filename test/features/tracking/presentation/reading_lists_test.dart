import 'dart:async';

import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
import 'package:alexandria_ui/features/shell/presentation/confirmation_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/library_menu.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/two_line_row.dart';
import 'package:alexandria_ui/features/tracking/domain/reading_list.dart';
import 'package:alexandria_ui/features/tracking/domain/reading_list_gateway.dart';
import 'package:alexandria_ui/features/tracking/presentation/reading_lists_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_reading_list_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';

/// Managing reading lists (UC-31, FR-TR-08 … FR-TR-11).
void main() {
  const bookUuid = 'b1a2b3c4-5d6e-4f70-8912-a3b4c5d6e7f8';

  const shelf = ReadingList(uuid: 'rl-1', name: 'Shelf');

  final book = aFile(
    uuid: bookUuid,
    name: 'Solaris.epub',
    type: FileType.document,
  );

  /// Opens a library folder holding the book, and the reading-lists screen.
  Future<({ProviderContainer container, FakeReadingListGateway gateway})>
  openLists(
    WidgetTester tester, {
    List<ReadingList> readingLists = const [shelf],
    ReadingListBrowse? browse,
    List<ReadingListWrite> writeOutcomes = const [],
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    bool openScreen = true,
    Size size = const Size(1440, 1000),
  }) async {
    final catalog = FakeCatalogGateway(
      listings: {
        FileType.document: loadedDetails([book]),
      },
    );
    catalog.details[bookUuid] = FileDetailsOutcome.read(
      details: FileDetails(file: book, metadata: const {}),
    );

    final gateway = FakeReadingListGateway(readingLists: readingLists)
      ..browseOutcome = browse
      ..writeOutcomes.addAll(writeOutcomes);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        readingListGatewayProvider.overrideWithValue(gateway),
      ],
    );

    await tester.openFolderHolding(FileType.document);

    if (openScreen) {
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      await tester.openLibraryTool(l10n.readingListsOpen);
    }

    return (container: container, gateway: gateway);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  Future<void> typeName(WidgetTester tester, String name) async {
    await tester.enterText(
      find.ancestor(
        of: find.text(messages(tester).readingListNameLabel),
        matching: find.byType(TextField),
      ),
      name,
    );
    await tester.pump();
  }

  group('the main flow', () {
    // Step 1.
    // The books and comics areas that used to offer them are gone with the
    // type pages; the Library menu offers them from wherever the owner is.
    testWidgets(
      'GivenALibrary_WhenTheLibraryMenuOpens_ThenReadingListsAreReachable',
      (tester) async {
        await openLists(tester, openScreen: false);

        await tester.tap(find.byType(LibraryMenu));
        await tester.pumpAndSettle();

        expect(find.text(messages(tester).readingListsOpen), findsOneWidget);
      },
    );

    testWidgets('GivenReadingLists_WhenTheScreenOpens_ThenTheyAreListed', (
      tester,
    ) async {
      await openLists(tester);

      expect(find.text('Shelf'), findsOneWidget);
    });

    testWidgets('GivenNoReadingLists_WhenTheScreenOpens_ThenItSaysSo', (
      tester,
    ) async {
      await openLists(tester, readingLists: const []);

      expect(find.text(messages(tester).readingListsNone), findsOneWidget);
    });

    // Step 2.
    testWidgets('GivenAName_WhenACreateIsAsked_ThenItGoesToTheCore', (
      tester,
    ) async {
      final opened = await openLists(tester, readingLists: const []);

      await typeName(tester, 'To read');
      await tester.tap(find.text(messages(tester).readingListCreate));
      await tester.pumpAndSettle();

      expect(opened.gateway.created, ['To read']);
      expect(find.text('To read'), findsOneWidget);
    });

    // Steps 3 and 4, from the item's detail view.
    testWidgets('GivenABook_WhenItIsAddedToAList_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openLists(tester, openScreen: false);

      await openDetailsOf(tester, 'Solaris.epub');
      await tester.pumpAndSettle();
      await tester.tap(find.text(messages(tester).readingListAddTo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shelf').last);
      await tester.pumpAndSettle();

      expect(opened.gateway.added, [(list: 'rl-1', item: bookUuid)]);
    });

    // AF-02: neither a book document nor a comic.
    testWidgets(
      'GivenAnImageFile_WhenItsDetailsOpen_ThenTrackingIsNotOffered',
      (tester) async {
        // The dialog is opened directly, the same way the application's own
        // `FileDetailsView.show` is called.
        final image = aFile(
          uuid: 'cover',
          name: 'cover.png',
          type: FileType.image,
        );
        final catalog = FakeCatalogGateway(
          listings: {
            FileType.image: loadedDetails([image]),
          },
        );
        catalog.details[image.uuid] = FileDetailsOutcome.read(
          details: FileDetails(file: image),
        );

        await tester.pumpShell(
          surfaceSize: const Size(1440, 1000),
          extraOverrides: <Override>[
            catalogGatewayProvider.overrideWithValue(catalog),
            readingListGatewayProvider.overrideWithValue(
              FakeReadingListGateway(),
            ),
          ],
        );
        final element = tester.element(find.byType(ShellScreen));
        unawaited(
          FileDetailsView.show(element, element as WidgetRef, image.uuid),
        );
        await tester.pumpAndSettle();

        expect(find.text(messages(tester).readingListAddTo), findsNothing);
      },
    );

    // Step 5.
    testWidgets('GivenATrackedItem_WhenItIsRemoved_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openLists(
        tester,
        readingLists: const [
          ReadingList(
            uuid: 'rl-1',
            name: 'Shelf',
            items: [
              ReadingProgress(
                readingListUuid: 'rl-1',
                itemUuid: bookUuid,
                targetKind: ReadingTargetKind.document,
                state: ReadingState.pending,
              ),
            ],
          ),
        ],
      );

      await tester.tap(find.text('Shelf'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.remove_circle_outline));
      await tester.pumpAndSettle();

      expect(opened.gateway.removed, [(list: 'rl-1', item: bookUuid)]);
    });

    // Step 6: the confirmation says the books and comics are kept.
    testWidgets('GivenAList_WhenItIsDeleted_ThenTheOwnerIsAskedFirst', (
      tester,
    ) async {
      final opened = await openLists(tester);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmationDialog), findsOneWidget);
      expect(
        find.text(messages(tester).readingListDeleteMessage('Shelf')),
        findsOneWidget,
      );
      expect(opened.gateway.deleted, isEmpty);
    });

    testWidgets(
      'GivenAReadingList_WhenItsDeleteIsAsked_ThenTheConfirmationIsDestructive',
      (tester) async {
        // Decision 19: deleting a reading list loses it.
        await openLists(tester);

        await tester.tap(find.byIcon(Icons.delete_outline));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<ConfirmationDialog>(find.byType(ConfirmationDialog))
              .destructive,
          isTrue,
        );
      },
    );

    testWidgets('GivenTheConfirmation_WhenItIsAccepted_ThenItIsDeleted', (
      tester,
    ) async {
      final opened = await openLists(tester);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(opened.gateway.deleted, ['rl-1']);
      expect(find.text('Shelf'), findsNothing);
    });
  });

  // AF-01: the name is blank after trimming.
  group('a name the screen refuses', () {
    testWidgets('GivenABlankName_WhenCreateIsAsked_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final opened = await openLists(tester, readingLists: const []);

      await typeName(tester, '   ');
      await tester.tap(find.text(messages(tester).readingListCreate));
      await tester.pumpAndSettle();

      expect(opened.gateway.created, isEmpty);
      expect(find.text(messages(tester).readingListNameEmpty), findsOneWidget);
    });
  });

  // AF-03: the item is already in that reading list.
  group('an item already tracked', () {
    const alreadyTracking = ReadingList(
      uuid: 'rl-1',
      name: 'Shelf',
      items: [
        ReadingProgress(
          readingListUuid: 'rl-1',
          itemUuid: bookUuid,
          targetKind: ReadingTargetKind.document,
          state: ReadingState.reading,
        ),
      ],
    );

    testWidgets('GivenItIsAlreadyTracked_WhenAddedAgain_ThenNothingIsSent', (
      tester,
    ) async {
      final opened = await openLists(
        tester,
        readingLists: const [alreadyTracking],
        openScreen: false,
      );

      await openDetailsOf(tester, 'Solaris.epub');
      await tester.tap(find.text(messages(tester).readingListAddTo));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(messages(tester).readingListAlreadyIn('Shelf')),
      );
      await tester.pumpAndSettle();

      expect(opened.gateway.added, isEmpty);
    });
  });

  // AF-04: the core reports the list or item as not found.
  group('a reading list the core no longer has', () {
    testWidgets('GivenTheListIsGone_WhenItIsDeleted_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openLists(
        tester,
        writeOutcomes: const [
          ReadingListWrite.failed(
            failure: Failure.notFound(
              family: CoreStatusFamily.readingList,
              code: READING_LIST_ERR_NOT_FOUND,
            ),
          ),
        ],
      );

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).readingListNotFound), findsOneWidget);
    });
  });

  // AF-05: the owner cancels a deletion.
  group('a deletion the owner changes their mind about', () {
    testWidgets('GivenTheConfirmation_WhenItIsCancelled_ThenNothingChanges', (
      tester,
    ) async {
      final opened = await openLists(tester);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(TextButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(opened.gateway.deleted, isEmpty);
      expect(find.text('Shelf'), findsOneWidget);
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheScreenOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openLists(tester, themeMode: themeMode);

          expect(
            Theme.of(
              tester.element(find.byType(ReadingListsScreen)),
            ).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheScreenOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openLists(tester, locale: locale, readingLists: const []);

          await typeName(tester, '  ');
          await tester.tap(find.text(messages(tester).readingListCreate));
          await tester.pumpAndSettle();

          expect(
            find.textContaining(
              RegExp('read(ing)?(List|State)[A-Z]'),
              findRichText: true,
            ),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    /// Reading lists named from short to long.
    List<ReadingList> mixed(int count) => [
      for (var i = 0; i < count; i++)
        ReadingList(
          uuid: 'rl-$i',
          name: i.isEven
              ? 'Shelf ${i.toString().padLeft(2, '0')}'
              : 'A reading list whose name is long enough to be cut at the end '
                    'of its row, number ${i.toString().padLeft(2, '0')}',
        ),
    ];

    Finder inScreen(Finder finder) =>
        find.descendant(of: find.byType(ReadingListsScreen), matching: finder);

    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('GivenTextAt${scale}x_WhenReadingListsAreOpen'
          '_ThenCreateIsCentredOnTheNameField', (tester) async {
        scaleTheText(tester, scale);
        await openLists(tester, size: Breakpoint.minimumWindowSize);

        tester.expectTheButtonCentredOnTheField(
          ReadingListsScreen,
          inScreen(
            find.widgetWithText(
              FilledButton,
              messages(tester).readingListCreate,
            ),
          ),
        );
      });
    }

    testWidgets(
      'GivenReadingLists_WhenOpened_ThenItIsAFullScreenDialogShowingADialogPageWithItsCloseButton',
      (tester) async {
        await openLists(tester);

        tester.expectAFullScreenDialogPage(
          ReadingListsScreen,
          closeTooltip: messages(tester).preferencesClose,
        );
      },
    );

    for (final escape in [true, false]) {
      testWidgets(
        'GivenReadingLists_WhenLeftBy${escape ? 'Escape' : 'ItsCloseButton'}'
        '_ThenItClosesAsBefore',
        (tester) async {
          await openLists(tester);

          await tester.expectLeftBy(
            ReadingListsScreen,
            escape: escape,
            closeTooltip: messages(tester).preferencesClose,
          );
          expect(find.byType(ShellScreen), findsOneWidget);
        },
      );
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('GivenReadingListsWithLongAndShortNames_WhenListedClosed'
          '_ThenEveryRowHasOneHeight (text at ${scale}x)', (tester) async {
        scaleTheText(tester, scale);
        await openLists(
          tester,
          readingLists: mixed(2),
          size: Breakpoint.minimumWindowSize,
        );

        final cards = inScreen(find.byType(Card));
        tester.expectOneHeight(cards, count: 2);
        expect(
          tester.getSize(cards.first).height,
          TwoLineRow.heightIn(tester.element(cards.first)),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'GivenNoReadingLists_WhenDrawn_ThenItIsTheOneSentenceEmptyView',
      (tester) async {
        await openLists(tester, readingLists: const []);

        tester.expectTheOneSentenceEmptyView(
          ReadingListsScreen,
          messages(tester).readingListsNone,
        );
      },
    );

    testWidgets(
      'GivenReadingListsScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveTheBodysEdge',
      (tester) async {
        final lists = mixed(20);
        await openLists(
          tester,
          readingLists: lists,
          size: Breakpoint.minimumWindowSize,
        );

        await tester.expectTheLastRowEnds24PixelsAboveTheBody(
          ReadingListsScreen,
          find
              .ancestor(
                of: inScreen(find.text(lists.last.name)),
                matching: find.byType(Card),
              )
              .first,
        );
      },
    );

    testWidgets(
      'GivenTwoReadingLists_WhenListed_ThenTheirCardsAre8PixelsApart',
      (tester) async {
        await openLists(tester, readingLists: mixed(2));

        tester.expectTheCardsApart(inScreen(find.byType(Card)));
      },
    );

    testWidgets('GivenANotice_WhenDrawn_ThenItIsAnIconBesideItsWords', (
      tester,
    ) async {
      await openLists(
        tester,
        writeOutcomes: const [
          ReadingListWrite.failed(
            failure: Failure.notFound(
              family: CoreStatusFamily.readingList,
              code: READING_LIST_ERR_NOT_FOUND,
            ),
          ),
        ],
      );

      await tester.tap(inScreen(find.byIcon(Icons.delete_outline)));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();

      tester.expectAFailuresLine(
        ReadingListsScreen,
        messages(tester).readingListNotFound,
      );
      expect(
        inScreen(
          find.widgetWithText(TextButton, messages(tester).editorDismiss),
        ),
        findsOneWidget,
      );
    });

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, lists) in [
        ('Listed', mixed(20)),
        ('None', const <ReadingList>[]),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenReadingListsAre${state}_ThenNothingOverflows', (
          tester,
        ) async {
          scaleTheText(tester, scale);
          await openLists(
            tester,
            readingLists: lists,
            size: Breakpoint.minimumWindowSize,
          );

          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
