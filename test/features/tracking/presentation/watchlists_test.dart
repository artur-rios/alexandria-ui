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
import 'package:alexandria_ui/features/tracking/domain/watchlist.dart';
import 'package:alexandria_ui/features/tracking/domain/watchlist_gateway.dart';
import 'package:alexandria_ui/features/tracking/presentation/watchlists_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_watchlist_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';

/// Managing watchlists (UC-29, FR-TR-01 … FR-TR-04).
void main() {
  const videoUuid = 'v1a2b3c4-5d6e-4f70-8912-a3b4c5d6e7f8';

  const evenings = Watchlist(uuid: 'wl-1', name: 'Evenings');

  final video = aFile(
    uuid: videoUuid,
    name: 'Stalker.mkv',
    type: FileType.video,
  );

  /// Opens a library folder holding the video, and the watchlists screen.
  Future<({ProviderContainer container, FakeWatchlistGateway gateway})>
  openWatchlists(
    WidgetTester tester, {
    List<Watchlist> watchlists = const [evenings],
    WatchlistBrowse? browse,
    List<WatchlistWrite> writeOutcomes = const [],
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    bool openScreen = true,
    Size size = const Size(1440, 1000),
  }) async {
    final catalog = FakeCatalogGateway(
      listings: {
        FileType.video: loadedDetails([video]),
      },
    );
    catalog.details[videoUuid] = FileDetailsOutcome.read(
      details: FileDetails(file: video, metadata: const {}),
    );

    final gateway = FakeWatchlistGateway(watchlists: watchlists)
      ..browseOutcome = browse
      ..writeOutcomes.addAll(writeOutcomes);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        watchlistGatewayProvider.overrideWithValue(gateway),
      ],
    );

    await tester.openFolderHolding(FileType.video);

    if (openScreen) {
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      await tester.openLibraryTool(l10n.watchlistsOpen);
    }

    return (container: container, gateway: gateway);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  Future<void> typeName(WidgetTester tester, String name) async {
    await tester.enterText(
      find.ancestor(
        of: find.text(messages(tester).watchlistNameLabel),
        matching: find.byType(TextField),
      ),
      name,
    );
    await tester.pump();
  }

  group('the main flow', () {
    // Step 1.
    // The videos area that used to offer them is gone with the type pages;
    // the Library menu offers them from wherever the owner is.
    testWidgets(
      'GivenALibrary_WhenTheLibraryMenuOpens_ThenWatchlistsAreReachable',
      (tester) async {
        await openWatchlists(tester, openScreen: false);

        await tester.tap(find.byType(LibraryMenu));
        await tester.pumpAndSettle();

        expect(find.text(messages(tester).watchlistsOpen), findsOneWidget);
      },
    );

    testWidgets('GivenWatchlists_WhenTheScreenOpens_ThenTheyAreListed', (
      tester,
    ) async {
      await openWatchlists(tester);

      expect(find.text('Evenings'), findsOneWidget);
    });

    testWidgets('GivenNoWatchlists_WhenTheScreenOpens_ThenItSaysSo', (
      tester,
    ) async {
      await openWatchlists(tester, watchlists: const []);

      expect(find.text(messages(tester).watchlistsNone), findsOneWidget);
    });

    // Step 2.
    testWidgets('GivenAName_WhenACreateIsAsked_ThenItGoesToTheCore', (
      tester,
    ) async {
      final opened = await openWatchlists(tester, watchlists: const []);

      await typeName(tester, 'Weekends');
      await tester.tap(find.text(messages(tester).watchlistCreate));
      await tester.pumpAndSettle();

      expect(opened.gateway.created, ['Weekends']);
      expect(find.text('Weekends'), findsOneWidget);
    });

    // Steps 3 and 4, from the video's detail view.
    testWidgets('GivenAVideo_WhenItIsAddedToAWatchlist_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openWatchlists(tester, openScreen: false);

      await openDetailsOf(tester, 'Stalker.mkv');
      await tester.pumpAndSettle();
      await tester.tap(find.text(messages(tester).watchlistAddTo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evenings').last);
      await tester.pumpAndSettle();

      expect(opened.gateway.added, [(watchlist: 'wl-1', video: videoUuid)]);
    });

    // AF-02 needs nothing of its own: the action is offered for a video and
    // for nothing else.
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
            watchlistGatewayProvider.overrideWithValue(FakeWatchlistGateway()),
          ],
        );
        final element = tester.element(find.byType(ShellScreen));
        unawaited(
          FileDetailsView.show(element, element as WidgetRef, image.uuid),
        );
        await tester.pumpAndSettle();

        expect(find.text(messages(tester).watchlistAddTo), findsNothing);
      },
    );

    // Step 5.
    testWidgets('GivenATrackedVideo_WhenItIsRemoved_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openWatchlists(
        tester,
        watchlists: const [
          Watchlist(
            uuid: 'wl-1',
            name: 'Evenings',
            items: [
              WatchProgress(
                watchlistUuid: 'wl-1',
                videoUuid: videoUuid,
                state: WatchState.pending,
              ),
            ],
          ),
        ],
      );

      await tester.tap(find.text('Evenings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.remove_circle_outline));
      await tester.pumpAndSettle();

      expect(opened.gateway.removed, [(watchlist: 'wl-1', video: videoUuid)]);
    });

    // Step 6: the confirmation says the videos are kept.
    testWidgets('GivenAWatchlist_WhenItIsDeleted_ThenTheOwnerIsAskedFirst', (
      tester,
    ) async {
      final opened = await openWatchlists(tester);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmationDialog), findsOneWidget);
      expect(
        find.text(messages(tester).watchlistDeleteMessage('Evenings')),
        findsOneWidget,
      );
      expect(opened.gateway.deleted, isEmpty);
    });

    testWidgets(
      'GivenAWatchlist_WhenItsDeleteIsAsked_ThenTheConfirmationIsDestructive',
      (tester) async {
        // Decision 19: deleting a watchlist loses it.
        await openWatchlists(tester);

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
      final opened = await openWatchlists(tester);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(opened.gateway.deleted, ['wl-1']);
      expect(find.text('Evenings'), findsNothing);
    });
  });

  // AF-01: the name is blank after trimming.
  group('a name the screen refuses', () {
    testWidgets('GivenABlankName_WhenCreateIsAsked_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final opened = await openWatchlists(tester, watchlists: const []);

      await typeName(tester, '   ');
      await tester.tap(find.text(messages(tester).watchlistCreate));
      await tester.pumpAndSettle();

      expect(opened.gateway.created, isEmpty);
      expect(find.text(messages(tester).watchlistNameEmpty), findsOneWidget);
    });

    testWidgets('GivenAMarkedName_WhenItIsTypedAgain_ThenTheMarkIsDropped', (
      tester,
    ) async {
      await openWatchlists(tester, watchlists: const []);

      await typeName(tester, '');
      await tester.tap(find.text(messages(tester).watchlistCreate));
      await tester.pumpAndSettle();
      await typeName(tester, 'Weekends');

      expect(find.text(messages(tester).watchlistNameEmpty), findsNothing);
    });
  });

  // AF-03: the video is already in that watchlist.
  group('a video already tracked', () {
    const alreadyTracking = Watchlist(
      uuid: 'wl-1',
      name: 'Evenings',
      items: [
        WatchProgress(
          watchlistUuid: 'wl-1',
          videoUuid: videoUuid,
          state: WatchState.watching,
        ),
      ],
    );

    testWidgets('GivenItIsAlreadyTracked_WhenAddedAgain_ThenNothingIsSent', (
      tester,
    ) async {
      final opened = await openWatchlists(
        tester,
        watchlists: const [alreadyTracking],
        openScreen: false,
      );

      await openDetailsOf(tester, 'Stalker.mkv');
      await tester.tap(find.text(messages(tester).watchlistAddTo));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(messages(tester).watchlistAlreadyIn('Evenings')),
      );
      await tester.pumpAndSettle();

      expect(opened.gateway.added, isEmpty);
    });

    // The menu says so rather than dropping the entry, which would leave the
    // owner wondering where the watchlist went.
    testWidgets('GivenItIsAlreadyTracked_WhenTheMenuOpens_ThenItSaysSo', (
      tester,
    ) async {
      await openWatchlists(
        tester,
        watchlists: const [alreadyTracking],
        openScreen: false,
      );

      await openDetailsOf(tester, 'Stalker.mkv');
      await tester.tap(find.text(messages(tester).watchlistAddTo));
      await tester.pumpAndSettle();

      expect(
        find.text(messages(tester).watchlistAlreadyIn('Evenings')),
        findsOneWidget,
      );
    });
  });

  // AF-04: the core reports the watchlist or video as not found.
  group('a watchlist the core no longer has', () {
    testWidgets('GivenTheWatchlistIsGone_WhenItIsDeleted_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openWatchlists(
        tester,
        writeOutcomes: const [
          WatchlistWrite.failed(
            failure: Failure.notFound(
              family: CoreStatusFamily.watchlist,
              code: WATCHLIST_ERR_NOT_FOUND,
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

      expect(find.text(messages(tester).watchlistNotFound), findsOneWidget);
    });
  });

  // AF-05: the owner cancels a deletion.
  group('a deletion the owner changes their mind about', () {
    testWidgets('GivenTheConfirmation_WhenItIsCancelled_ThenNothingChanges', (
      tester,
    ) async {
      final opened = await openWatchlists(tester);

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
      expect(find.text('Evenings'), findsOneWidget);
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheScreenOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openWatchlists(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(WatchlistsScreen))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheScreenOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openWatchlists(tester, locale: locale, watchlists: const []);

          await typeName(tester, '  ');
          await tester.tap(find.text(messages(tester).watchlistCreate));
          await tester.pumpAndSettle();

          expect(
            find.textContaining(
              RegExp('watch(list|State)[A-Z]'),
              findRichText: true,
            ),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    /// Watchlists named from short to long.
    List<Watchlist> mixed(int count) => [
      for (var i = 0; i < count; i++)
        Watchlist(
          uuid: 'wl-$i',
          name: i.isEven
              ? 'Evenings ${i.toString().padLeft(2, '0')}'
              : 'A watchlist whose name is long enough to be cut at the end '
                    'of its row, number ${i.toString().padLeft(2, '0')}',
        ),
    ];

    Finder inScreen(Finder finder) =>
        find.descendant(of: find.byType(WatchlistsScreen), matching: finder);

    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('GivenTextAt${scale}x_WhenWatchlistsAreOpen'
          '_ThenCreateIsCentredOnTheNameField', (tester) async {
        scaleTheText(tester, scale);
        await openWatchlists(tester, size: Breakpoint.minimumWindowSize);

        tester.expectTheButtonCentredOnTheField(
          WatchlistsScreen,
          inScreen(
            find.widgetWithText(FilledButton, messages(tester).watchlistCreate),
          ),
        );
      });
    }

    testWidgets(
      'GivenWatchlists_WhenOpened_ThenItIsAFullScreenDialogShowingADialogPageWithItsCloseButton',
      (tester) async {
        await openWatchlists(tester);

        tester.expectAFullScreenDialogPage(
          WatchlistsScreen,
          closeTooltip: messages(tester).preferencesClose,
        );
      },
    );

    for (final escape in [true, false]) {
      testWidgets(
        'GivenWatchlists_WhenLeftBy${escape ? 'Escape' : 'ItsCloseButton'}'
        '_ThenItClosesAsBefore',
        (tester) async {
          await openWatchlists(tester);

          await tester.expectLeftBy(
            WatchlistsScreen,
            escape: escape,
            closeTooltip: messages(tester).preferencesClose,
          );
          expect(find.byType(ShellScreen), findsOneWidget);
        },
      );
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('GivenWatchlistsWithLongAndShortNames_WhenListedClosed'
          '_ThenEveryRowHasOneHeight (text at ${scale}x)', (tester) async {
        scaleTheText(tester, scale);
        await openWatchlists(
          tester,
          watchlists: mixed(2),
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

    testWidgets('GivenNoWatchlists_WhenDrawn_ThenItIsTheOneSentenceEmptyView', (
      tester,
    ) async {
      await openWatchlists(tester, watchlists: const []);

      tester.expectTheOneSentenceEmptyView(
        WatchlistsScreen,
        messages(tester).watchlistsNone,
      );
    });

    testWidgets(
      'GivenWatchlistsScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveTheBodysEdge',
      (tester) async {
        final watchlists = mixed(20);
        await openWatchlists(
          tester,
          watchlists: watchlists,
          size: Breakpoint.minimumWindowSize,
        );

        await tester.expectTheLastRowEnds24PixelsAboveTheBody(
          WatchlistsScreen,
          find
              .ancestor(
                of: inScreen(find.text(watchlists.last.name)),
                matching: find.byType(Card),
              )
              .first,
        );
      },
    );

    testWidgets('GivenTwoWatchlists_WhenListed_ThenTheirCardsAre8PixelsApart', (
      tester,
    ) async {
      await openWatchlists(tester, watchlists: mixed(2));

      tester.expectTheCardsApart(inScreen(find.byType(Card)));
    });

    testWidgets('GivenANotice_WhenDrawn_ThenItIsAnIconBesideItsWords', (
      tester,
    ) async {
      await openWatchlists(
        tester,
        writeOutcomes: const [
          WatchlistWrite.failed(
            failure: Failure.notFound(
              family: CoreStatusFamily.watchlist,
              code: WATCHLIST_ERR_NOT_FOUND,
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
        WatchlistsScreen,
        messages(tester).watchlistNotFound,
      );
      expect(
        inScreen(
          find.widgetWithText(TextButton, messages(tester).editorDismiss),
        ),
        findsOneWidget,
      );
    });

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, watchlists) in [
        ('Listed', mixed(20)),
        ('None', const <Watchlist>[]),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenWatchlistsAre${state}_ThenNothingOverflows', (tester) async {
          scaleTheText(tester, scale);
          await openWatchlists(
            tester,
            watchlists: watchlists,
            size: Breakpoint.minimumWindowSize,
          );

          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
