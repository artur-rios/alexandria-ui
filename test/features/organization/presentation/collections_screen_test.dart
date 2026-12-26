import 'dart:io';

import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/libraries/presentation/libraries_view.dart';
import 'package:alexandria_ui/features/organization/domain/collection.dart';
import 'package:alexandria_ui/features/organization/domain/collection_gateway.dart';
import 'package:alexandria_ui/features/organization/presentation/collections_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/confirmation_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/dialog_page.dart';
import 'package:alexandria_ui/features/shell/presentation/library_menu.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/two_line_row.dart';
import 'package:alexandria_ui/features/updates/domain/install_kind.dart';
import 'package:alexandria_ui/features/updates/presentation/update_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_bookmarks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_collection_gateway.dart';
import '../../../support/fake_updates.dart';
import '../../../support/shell_harness.dart';

/// Managing collections (UC-26, FR-OG-01 … FR-OG-03, FR-OG-06).
void main() {
  const films = Collection(
    uuid: 'c-1',
    name: 'Films',
    kind: CollectionKind.file,
    itemCount: 3,
  );

  const reading = Collection(
    uuid: 'c-2',
    name: 'Reading',
    kind: CollectionKind.bookmark,
  );

  /// Signs in and opens the collections screen (main flow step 1).
  Future<({ProviderContainer container, FakeCollectionGateway gateway})>
  openCollections(
    WidgetTester tester, {
    List<Collection> collections = const [films],
    CollectionBrowse? browse,
    List<CollectionWrite> writeOutcomes = const [],
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    bool openScreen = true,
    Size size = const Size(1440, 1000),
    List<Override> extraOverrides = const [],
  }) async {
    final gateway = FakeCollectionGateway(collections: collections)
      ..browseOutcome = browse
      ..writeOutcomes.addAll(writeOutcomes);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        ...extraOverrides,
        collectionGatewayProvider.overrideWithValue(gateway),
        // A file in the catalog, so the dashboard is not the first-run block
        // — which is where the screen is reached from.
        catalogGatewayProvider.overrideWithValue(
          FakeCatalogGateway(
            listings: {
              FileType.document: loadedDetails([aFile()]),
            },
          ),
        ),
      ],
    );

    if (openScreen) {
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      await tester.openLibraryTool(l10n.collectionsOpen);
      await tester.pumpAndSettle();
    }

    return (container: container, gateway: gateway);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  /// The screen's own name field.
  ///
  /// Scoped: the shell behind the dialog has a search field of its own, and it
  /// comes first in the tree.
  Finder nameField() => find.descendant(
    of: find.byType(CollectionsScreen),
    matching: find.byType(TextField),
  );

  /// [finder], but only inside the screen.
  ///
  /// The dashboard behind the dialog carries a delete icon of its own — the
  /// deleted-items entry — so an unscoped icon finder matches twice.
  Finder inScreen(Finder finder) =>
      find.descendant(of: find.byType(CollectionsScreen), matching: finder);

  Future<void> typeName(WidgetTester tester, String name) async {
    await tester.enterText(nameField(), name);
    await tester.pump();
  }

  group('the main flow', () {
    // Step 1. Reached from the menu bar's Library menu, so it is available
    // from every area rather than from the dashboard alone.
    testWidgets(
      'GivenTheShell_WhenTheToolsAreOpened_ThenCollectionsAreReachable',
      (tester) async {
        await openCollections(tester, openScreen: false);

        await tester.tap(find.byType(LibraryMenu));
        await tester.pumpAndSettle();

        expect(find.text(messages(tester).collectionsOpen), findsOneWidget);
      },
    );

    testWidgets('GivenCollections_WhenTheScreenOpens_ThenTheyAreListed', (
      tester,
    ) async {
      await openCollections(tester, collections: const [films, reading]);

      expect(find.text('Films'), findsOneWidget);
      expect(find.text('Reading'), findsOneWidget);
    });

    // FR-OG-06: the count is the core's, shown beside each collection.
    testWidgets('GivenACollectionWithItems_WhenListed_ThenTheCountIsShown', (
      tester,
    ) async {
      await openCollections(tester);

      expect(
        find.text(messages(tester).collectionItemCount(3)),
        findsOneWidget,
      );
    });

    testWidgets('GivenNoCollections_WhenTheScreenOpens_ThenItSaysSo', (
      tester,
    ) async {
      await openCollections(tester, collections: const []);

      expect(find.text(messages(tester).collectionsNone), findsOneWidget);
    });

    // Steps 2 to 4: a name and a kind.
    testWidgets('GivenANameAndAKind_WhenCreateIsAsked_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openCollections(tester, collections: const []);

      await typeName(tester, 'Sci-fi');
      // Scoped: the navigation panel behind the dialog has a Bookmarks
      // destination with the same label.
      await tester.tap(
        inScreen(find.text(messages(tester).collectionKindBookmark)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(messages(tester).collectionCreate));
      await tester.pumpAndSettle();

      expect(opened.gateway.created, [
        (name: 'Sci-fi', kind: CollectionKind.bookmark),
      ]);
    });

    testWidgets('GivenNoKindChosen_WhenCreateIsAsked_ThenItIsAFileCollection', (
      tester,
    ) async {
      final opened = await openCollections(tester, collections: const []);

      await typeName(tester, 'Sci-fi');
      await tester.tap(find.text(messages(tester).collectionCreate));
      await tester.pumpAndSettle();

      expect(opened.gateway.created.single.kind, CollectionKind.file);
    });

    // Step 5.
    testWidgets('GivenACollection_WhenItIsRenamed_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openCollections(tester);

      await tester.tap(inScreen(find.byIcon(Icons.edit_outlined)));
      await tester.pumpAndSettle();
      await typeName(tester, 'Cinema');
      await tester.tap(find.text(messages(tester).collectionRenameSave));
      await tester.pumpAndSettle();

      expect(opened.gateway.renamed, [(uuid: 'c-1', name: 'Cinema')]);
    });

    testWidgets('GivenARenameIsOpen_WhenTheFieldIsSeeded_ThenItHoldsTheName', (
      tester,
    ) async {
      await openCollections(tester);

      await tester.tap(inScreen(find.byIcon(Icons.edit_outlined)));
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(nameField()).controller?.text, 'Films');
    });

    // Step 6: the confirmation says the items are kept.
    testWidgets('GivenACollection_WhenItIsDeleted_ThenTheOwnerIsAskedFirst', (
      tester,
    ) async {
      final opened = await openCollections(tester);

      await tester.tap(inScreen(find.byIcon(Icons.delete_outline)));
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmationDialog), findsOneWidget);
      expect(
        find.text(messages(tester).collectionDeleteMessage('Films')),
        findsOneWidget,
      );
      expect(opened.gateway.deleted, isEmpty);
    });

    testWidgets(
      'GivenACollection_WhenItsDeleteIsAsked_ThenTheConfirmationIsDestructive',
      (tester) async {
        // Decision 19: deleting a collection loses it.
        await openCollections(tester);

        await tester.tap(inScreen(find.byIcon(Icons.delete_outline)));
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
      final opened = await openCollections(tester);

      await tester.tap(inScreen(find.byIcon(Icons.delete_outline)));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(opened.gateway.deleted, ['c-1']);
      expect(find.text('Films'), findsNothing);
    });
  });

  // AF-01: the name is blank after trimming.
  group('a name the screen refuses', () {
    testWidgets('GivenABlankName_WhenCreateIsAsked_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final opened = await openCollections(tester, collections: const []);

      await typeName(tester, '   ');
      await tester.tap(find.text(messages(tester).collectionCreate));
      await tester.pumpAndSettle();

      expect(opened.gateway.created, isEmpty);
      expect(find.text(messages(tester).collectionNameEmpty), findsOneWidget);
    });

    testWidgets('GivenABlankRename_WhenSaveIsAsked_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final opened = await openCollections(tester);

      await tester.tap(inScreen(find.byIcon(Icons.edit_outlined)));
      await tester.pumpAndSettle();
      await typeName(tester, '  ');
      await tester.tap(find.text(messages(tester).collectionRenameSave));
      await tester.pumpAndSettle();

      expect(opened.gateway.renamed, isEmpty);
      expect(find.text(messages(tester).collectionNameEmpty), findsOneWidget);
    });
  });

  // AF-02: the core rejects the name, and the form stays open.
  group('a name the core refuses', () {
    testWidgets('GivenTheCoreRefuses_WhenItAnswers_ThenTheFormStaysOpen', (
      tester,
    ) async {
      await openCollections(
        tester,
        collections: const [],
        writeOutcomes: const [
          CollectionWrite.failed(
            failure: Failure.invalidInput(
              family: CoreStatusFamily.collection,
              code: COLLECTION_ERR_INVALID_INPUT,
            ),
          ),
        ],
      );

      await typeName(tester, 'Sci-fi');
      await tester.tap(find.text(messages(tester).collectionCreate));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).failureInvalidInput), findsOneWidget);
      expect(find.text(messages(tester).collectionCreate), findsOneWidget);
    });
  });

  // AF-03: the owner cancels a deletion.
  group('a deletion the owner changes their mind about', () {
    testWidgets('GivenTheConfirmation_WhenItIsCancelled_ThenNothingChanges', (
      tester,
    ) async {
      final opened = await openCollections(tester);

      await tester.tap(inScreen(find.byIcon(Icons.delete_outline)));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(TextButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(opened.gateway.deleted, isEmpty);
      expect(find.text('Films'), findsOneWidget);
    });
  });

  // AF-04: the core reports the collection as not found.
  group('a collection the core no longer has', () {
    testWidgets('GivenItIsGone_WhenItIsDeleted_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openCollections(
        tester,
        writeOutcomes: const [
          CollectionWrite.failed(
            failure: Failure.notFound(
              family: CoreStatusFamily.collection,
              code: COLLECTION_ERR_NOT_FOUND,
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

      expect(find.text(messages(tester).collectionNotFound), findsOneWidget);
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheScreenOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openCollections(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(CollectionsScreen))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheScreenOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openCollections(
            tester,
            locale: locale,
            collections: const [films, reading],
          );

          await typeName(tester, '  ');
          await tester.tap(find.text(messages(tester).collectionCreate));
          await tester.pumpAndSettle();

          expect(
            find.textContaining(
              RegExp('collections?[A-Z]'),
              findRichText: true,
            ),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    /// Collections named from short to long.
    List<Collection> mixed(int count) => [
      for (var i = 0; i < count; i++)
        Collection(
          uuid: 'c-$i',
          name: i.isEven
              ? 'Films ${i.toString().padLeft(2, '0')}'
              : 'A collection whose name is long enough to be cut at the end '
                    'of its row, number ${i.toString().padLeft(2, '0')}',
          kind: i.isEven ? CollectionKind.file : CollectionKind.bookmark,
          itemCount: i,
        ),
    ];

    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('GivenTextAt${scale}x_WhenCollectionsAreOpen'
          '_ThenCreateIsCentredOnTheNameField', (tester) async {
        scaleTheText(tester, scale);
        await openCollections(tester, size: Breakpoint.minimumWindowSize);

        tester.expectTheButtonCentredOnTheField(
          CollectionsScreen,
          inScreen(
            find.widgetWithText(
              FilledButton,
              messages(tester).collectionCreate,
            ),
          ),
        );
      });

      testWidgets('GivenTextAt${scale}x_WhenACollectionIsBeingRenamed'
          '_ThenSaveAndCancelAreCentredOnTheNameField', (tester) async {
        scaleTheText(tester, scale);
        await openCollections(tester, size: Breakpoint.minimumWindowSize);
        await tester.tap(inScreen(find.byIcon(Icons.edit_outlined)));
        await tester.pumpAndSettle();

        final l10n = messages(tester);
        tester
          ..expectTheButtonCentredOnTheField(
            CollectionsScreen,
            inScreen(
              find.widgetWithText(FilledButton, l10n.collectionRenameSave),
            ),
          )
          ..expectTheButtonCentredOnTheField(
            CollectionsScreen,
            inScreen(find.widgetWithText(TextButton, l10n.cancel)),
          );
      });
    }

    testWidgets(
      'GivenCollections_WhenOpened_ThenItIsAFullScreenDialogShowingADialogPageWithItsCloseButton',
      (tester) async {
        await openCollections(tester);

        tester.expectAFullScreenDialogPage(
          CollectionsScreen,
          closeTooltip: messages(tester).preferencesClose,
        );
      },
    );

    for (final escape in [true, false]) {
      testWidgets(
        'GivenCollections_WhenLeftBy${escape ? 'Escape' : 'ItsCloseButton'}'
        '_ThenItClosesAsBefore',
        (tester) async {
          await openCollections(tester);

          await tester.expectLeftBy(
            CollectionsScreen,
            escape: escape,
            closeTooltip: messages(tester).preferencesClose,
          );
          expect(find.byType(ShellScreen), findsOneWidget);
        },
      );
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('GivenCollectionsWithLongAndShortNames_WhenListed'
          '_ThenEveryRowHasOneHeight (text at ${scale}x)', (tester) async {
        scaleTheText(tester, scale);
        await openCollections(
          tester,
          collections: mixed(2),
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
      'GivenNoCollections_WhenDrawn_ThenItIsTheOneSentenceEmptyView',
      (tester) async {
        await openCollections(tester, collections: const []);

        tester.expectTheOneSentenceEmptyView(
          CollectionsScreen,
          messages(tester).collectionsNone,
        );
      },
    );

    testWidgets(
      'GivenCollectionsScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveTheBodysEdge',
      (tester) async {
        final collections = mixed(20);
        await openCollections(
          tester,
          collections: collections,
          size: Breakpoint.minimumWindowSize,
        );

        await tester.expectTheLastRowEnds24PixelsAboveTheBody(
          CollectionsScreen,
          find
              .ancestor(
                of: inScreen(find.text(collections.last.name)),
                matching: find.byType(Card),
              )
              .first,
        );
      },
    );

    testWidgets(
      'GivenTwoCollections_WhenListed_ThenTheirCardsAre8PixelsApart',
      (tester) async {
        await openCollections(tester, collections: const [films, reading]);

        tester.expectTheCardsApart(inScreen(find.byType(Card)));
      },
    );

    testWidgets('GivenANotice_WhenDrawn_ThenItIsAnIconBesideItsWords', (
      tester,
    ) async {
      await openCollections(
        tester,
        collections: const [],
        writeOutcomes: const [
          CollectionWrite.failed(
            failure: Failure.invalidInput(
              family: CoreStatusFamily.collection,
              code: COLLECTION_ERR_INVALID_INPUT,
            ),
          ),
        ],
      );

      await typeName(tester, 'Sci-fi');
      await tester.tap(find.text(messages(tester).collectionCreate));
      await tester.pumpAndSettle();

      tester.expectAFailuresLine(
        CollectionsScreen,
        messages(tester).failureInvalidInput,
      );
      expect(
        inScreen(
          find.widgetWithText(TextButton, messages(tester).editorDismiss),
        ),
        findsOneWidget,
      );
    });

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, collections) in [
        ('Listed', mixed(20)),
        ('None', const <Collection>[]),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenCollectionsAre${state}_ThenNothingOverflows', (tester) async {
          scaleTheText(tester, scale);
          await openCollections(
            tester,
            collections: collections,
            size: Breakpoint.minimumWindowSize,
          );

          expect(tester.takeException(), isNull);
          await tester.tap(
            inScreen(find.text(messages(tester).collectionCreate)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final (chosen, system) in [
      (ThemeMode.dark, Brightness.light),
      (ThemeMode.light, Brightness.dark),
    ]) {
      final name = chosen == ThemeMode.dark ? 'Dark' : 'Light';
      final other = system == Brightness.dark ? 'Dark' : 'Light';
      testWidgets('Given${name}ChosenOnA${other}System'
          '_WhenCollectionsAndManageLibrariesAreOpen_ThenBothAre$name', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = system;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final expected = chosen == ThemeMode.dark
            ? Brightness.dark
            : Brightness.light;
        await openCollections(tester, themeMode: chosen);

        final page = inScreen(find.byType(DialogPage));
        expect(Theme.of(tester.element(page)).brightness, expected);
        final ground = tester
            .widget<Scaffold>(inScreen(find.byType(Scaffold)).first)
            .backgroundColor!;
        expect(ThemeData.estimateBrightnessForColor(ground), expected);

        await tester.tap(
          inScreen(find.byTooltip(messages(tester).preferencesClose)),
        );
        await tester.pumpAndSettle();
        await tester.openLibrariesPage();

        final manage = find.byType(LibrariesView);
        expect(Theme.of(tester.element(manage)).brightness, expected);
        final surface = tester
            .widget<Material>(
              find
                  .descendant(
                    of: find.ancestor(
                      of: manage,
                      matching: find.byType(Dialog),
                    ),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color!;
        expect(ThemeData.estimateBrightnessForColor(surface), expected);
      });
    }

    testWidgets(
      'GivenAListPageOpen_WhenAnUpdateIsFound_ThenThePromptWaitsUntilThePageCloses',
      (tester) async {
        final support = Directory.systemTemp.createTempSync('alexandria_dp');
        addTearDown(() => support.deleteSync(recursive: true));
        // Offline at startup, so nothing is offered until the test asks.
        final source = FakeReleaseSource();
        final opened = await openCollections(
          tester,
          extraOverrides: [
            appVersionProvider.overrideWithValue('1.1.0'),
            isReleaseBuildProvider.overrideWithValue(true),
            releaseSourceProvider.overrideWithValue(source),
            downloaderProvider.overrideWithValue(FakeDownloader()),
            installKindProbeProvider.overrideWithValue(
              FakeInstallKindProbe(InstallKind.linuxInstaller),
            ),
            pendingUpdateStoreProvider.overrideWith(
              (ref) async => pendingStoreIn(support),
            ),
            browserLauncherProvider.overrideWithValue(FakeBrowserLauncher()),
          ],
        );
        expect(find.byType(UpdateDialog), findsNothing);

        source.release = aRelease('1.2.0');
        await opened.container
            .read(updateControllerProvider.notifier)
            .checkNow();
        await tester.pumpAndSettle();

        expect(find.byType(UpdateDialog), findsNothing);
        expect(find.byType(CollectionsScreen), findsOneWidget);

        await tester.tap(
          inScreen(find.byTooltip(messages(tester).preferencesClose)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CollectionsScreen), findsNothing);
        expect(find.byType(UpdateDialog), findsOneWidget);
      },
    );
  });
}
