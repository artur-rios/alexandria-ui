import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/organization/domain/bookmark.dart';
import 'package:alexandria_ui/features/organization/domain/collection.dart';
import 'package:alexandria_ui/features/organization/domain/collection_gateway.dart';
import 'package:alexandria_ui/features/organization/presentation/collections_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/two_line_row.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_bookmarks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_collection_gateway.dart';
import '../../../support/shell_harness.dart';

/// Organizing items into collections (UC-27, FR-OG-04 … FR-OG-07).
void main() {
  const films = Collection(
    uuid: 'c-1',
    name: 'Films',
    kind: CollectionKind.file,
  );

  const reading = Collection(
    uuid: 'c-2',
    name: 'Reading',
    kind: CollectionKind.bookmark,
  );

  const fileUuid = '6a1f8c30-5b2e-4d71-9f03-1c2b3a4d5e6f';

  /// Signs in, opens the collections screen, and opens [collection].
  Future<({ProviderContainer container, FakeCollectionGateway gateway})>
  openCollection(
    WidgetTester tester, {
    Collection collection = films,
    List<CollectionMember> membership = const [],
    List<CollectionWrite> writeOutcomes = const [],
    CollectionMembers? membersOutcome,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(1440, 1000),
  }) async {
    final gateway = FakeCollectionGateway(collections: [collection])
      ..membersOutcome = membersOutcome
      ..writeOutcomes.addAll(writeOutcomes);
    gateway.membership[collection.uuid] = [...membership];

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        collectionGatewayProvider.overrideWithValue(gateway),
        catalogGatewayProvider.overrideWithValue(
          FakeCatalogGateway(
            listings: {
              FileType.text: loadedDetails([aFile()]),
            },
          ),
        ),
        bookmarkGatewayProvider.overrideWithValue(
          FakeBookmarkGateway(
            bookmarks: const [
              Bookmark(
                uuid: 'bm-1',
                url: 'https://example.org/a',
                title: 'A saved page',
              ),
            ],
          ),
        ),
      ],
    );

    final l10n = AppLocalizations.of(tester.element(find.byType(ShellScreen)));
    await tester.openLibraryTool(l10n.collectionsOpen);
    await tester.pumpAndSettle();
    await tester.tap(find.text(collection.name));
    await tester.pumpAndSettle();

    return (container: container, gateway: gateway);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  Finder inScreen(Finder finder) =>
      find.descendant(of: find.byType(CollectionsScreen), matching: finder);

  /// The breadcrumb's root link.
  ///
  /// Targeted through its button rather than by text: the app bar carries the
  /// same word, and both saying "Collections" is the point of a trail.
  Finder breadcrumbRoot(WidgetTester tester) => inScreen(
    find.widgetWithText(TextButton, messages(tester).collectionsTitle),
  );

  /// [finder], but only inside the item picker.
  ///
  /// The dashboard behind the screen lists recent files by the same names, so
  /// an unscoped finder matches twice.
  Finder inPicker(Finder finder) =>
      find.descendant(of: find.byType(AlertDialog), matching: finder);

  /// Opens the picker, chooses [names], and confirms.
  Future<void> addItems(WidgetTester tester, List<String> names) async {
    await tester.tap(find.text(messages(tester).collectionAddItems));
    await tester.pumpAndSettle();

    for (final name in names) {
      await tester.tap(inPicker(find.text(name)));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text(messages(tester).collectionAddChosen));
    await tester.pumpAndSettle();
  }

  group('the main flow', () {
    // Steps 1 and 2, with the breadcrumbs FR-OG-07 asks for.
    testWidgets(
      'GivenACollection_WhenItIsOpened_ThenTheTrailShowsWhereYouAre',
      (tester) async {
        await openCollection(tester);

        expect(breadcrumbRoot(tester), findsOneWidget);
        expect(inScreen(find.text('Films')), findsOneWidget);
      },
    );

    testWidgets('GivenTheTrail_WhenTheRootIsTapped_ThenTheListReturns', (
      tester,
    ) async {
      await openCollection(tester);

      await tester.tap(breadcrumbRoot(tester));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).collectionAddItems), findsNothing);
      expect(find.text(messages(tester).collectionCreate), findsOneWidget);
    });

    testWidgets('GivenMembers_WhenTheCollectionOpens_ThenTheyAreListed', (
      tester,
    ) async {
      await openCollection(
        tester,
        membership: const [CollectionMember(uuid: 'f-1', name: 'Solaris.epub')],
      );

      expect(inScreen(find.text('Solaris.epub')), findsOneWidget);
    });

    testWidgets('GivenNoMembers_WhenTheCollectionOpens_ThenItSaysSo', (
      tester,
    ) async {
      await openCollection(tester);

      expect(find.text(messages(tester).collectionEmpty), findsOneWidget);
    });

    // Steps 3 and 4.
    testWidgets('GivenAnItemIsChosen_WhenAddIsAsked_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openCollection(tester);

      await addItems(tester, ['Deep Blue Sea.md']);

      // One call carrying the batch, not one call per item: the core links
      // what it can and reports each, so there is nothing left to recover by
      // splitting the request up.
      //
      // Compared field by field: a record holding a List compares that field
      // by identity, so two equal-but-distinct batches would never match.
      expect(opened.gateway.added, hasLength(1));
      expect(opened.gateway.added.single.uuid, 'c-1');
      expect(opened.gateway.added.single.itemUuids, [fileUuid]);
    });

    testWidgets('GivenAnItemWasAdded_WhenItSettles_ThenTheReportNamesIt', (
      tester,
    ) async {
      await openCollection(tester);

      await addItems(tester, ['Deep Blue Sea.md']);

      expect(
        find.text(messages(tester).collectionItemsAdded('Deep Blue Sea.md')),
        findsOneWidget,
      );
    });

    // Steps 5 and 6.
    testWidgets('GivenAMember_WhenItIsRemoved_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openCollection(
        tester,
        membership: const [CollectionMember(uuid: 'f-1', name: 'Solaris.epub')],
      );

      await tester.tap(inScreen(find.byIcon(Icons.remove_circle_outline)));
      await tester.pumpAndSettle();

      expect(opened.gateway.removed, [(uuid: 'c-1', itemUuid: 'f-1')]);
      expect(inScreen(find.text('Solaris.epub')), findsNothing);
    });
  });

  // AF-01: a collection accepts one kind, and nothing else is offered.
  group('items of the wrong kind', () {
    testWidgets('GivenAFileCollection_WhenAddingIsOffered_ThenFilesAreListed', (
      tester,
    ) async {
      await openCollection(tester);

      await tester.tap(find.text(messages(tester).collectionAddItems));
      await tester.pumpAndSettle();

      expect(inPicker(find.text('Deep Blue Sea.md')), findsOneWidget);
      expect(inPicker(find.text('A saved page')), findsNothing);
    });

    testWidgets(
      'GivenABookmarkCollection_WhenAddingIsOffered_ThenBookmarksAreListed',
      (tester) async {
        await openCollection(tester, collection: reading);

        await tester.tap(find.text(messages(tester).collectionAddItems));
        await tester.pumpAndSettle();

        expect(inPicker(find.text('A saved page')), findsOneWidget);
        expect(inPicker(find.text('Deep Blue Sea.md')), findsNothing);
      },
    );
  });

  // AF-02: already a member, and the core is not asked.
  group('an item already in the collection', () {
    testWidgets('GivenItIsAlreadyThere_WhenAddedAgain_ThenNothingIsSent', (
      tester,
    ) async {
      final opened = await openCollection(
        tester,
        membership: const [
          CollectionMember(uuid: fileUuid, name: 'Deep Blue Sea.md'),
        ],
      );

      await addItems(tester, ['Deep Blue Sea.md']);

      expect(opened.gateway.added, isEmpty);
      expect(
        find.text(
          messages(tester).collectionItemsAlreadyPresent('Deep Blue Sea.md'),
        ),
        findsOneWidget,
      );
    });
  });

  // AF-03: the core reports the collection or the item as not found.
  group('a collection the core no longer has', () {
    testWidgets('GivenItIsGone_WhenAnItemIsRemoved_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openCollection(
        tester,
        membership: const [CollectionMember(uuid: 'f-1', name: 'Solaris.epub')],
        writeOutcomes: const [
          CollectionWrite.failed(
            failure: Failure.notFound(
              family: CoreStatusFamily.collection,
              code: COLLECTION_ERR_NOT_FOUND,
            ),
          ),
        ],
      );

      await tester.tap(inScreen(find.byIcon(Icons.remove_circle_outline)));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).collectionNotFound), findsOneWidget);
    });
  });

  // AF-04: exactly which succeeded and which did not.
  group('an addition the core partly refuses', () {
    testWidgets('GivenAWrongKindItem_WhenItAnswers_ThenTheReportSaysWhich', (
      tester,
    ) async {
      final opened = await openCollection(tester);
      opened.gateway.rejections[fileUuid] = ItemRejection.wrongKind;

      await addItems(tester, ['Deep Blue Sea.md']);

      expect(
        find.text(
          messages(tester).collectionItemNotAdded(
            'Deep Blue Sea.md',
            messages(tester).collectionItemWrongKind,
          ),
        ),
        findsOneWidget,
      );
    });

    // AF-04's other reason, told apart from the one above — which is the whole
    // point of the core reporting per item rather than per request.
    testWidgets('GivenAnItemThatIsGone_WhenItAnswers_ThenTheReasonDiffers', (
      tester,
    ) async {
      final opened = await openCollection(tester);
      opened.gateway.rejections[fileUuid] = ItemRejection.notFound;

      await addItems(tester, ['Deep Blue Sea.md']);

      expect(
        find.text(
          messages(tester).collectionItemNotAdded(
            'Deep Blue Sea.md',
            messages(tester).collectionItemGone,
          ),
        ),
        findsOneWidget,
      );
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenACollectionOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openCollection(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(CollectionsScreen))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenAnItemIsAdded_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openCollection(tester, locale: locale);

          await addItems(tester, ['Deep Blue Sea.md']);

          expect(
            find.textContaining(RegExp('collection[A-Z]'), findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    /// Members named from short to long.
    List<CollectionMember> mixed(int count) => [
      for (var i = 0; i < count; i++)
        CollectionMember(
          uuid: 'f-$i',
          name: i.isEven
              ? 'Film ${i.toString().padLeft(2, '0')}.mkv'
              : 'A member whose name is long enough to be cut at the end of '
                    'its row, number ${i.toString().padLeft(2, '0')}.mkv',
        ),
    ];

    for (final scale in [1.0, 2.0]) {
      testWidgets('GivenMembersWithLongAndShortNames_WhenListed'
          '_ThenEveryRowHasOneHeight (text at ${scale}x)', (tester) async {
        scaleTheText(tester, scale);
        await openCollection(
          tester,
          membership: mixed(2),
          size: Breakpoint.minimumWindowSize,
        );

        final rows = inScreen(find.byType(ListTile));
        tester.expectOneHeight(rows, count: 2);
        expect(
          tester.getSize(rows.first).height,
          TwoLineRow.heightIn(tester.element(rows.first)),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('GivenNoMembers_WhenDrawn_ThenItIsTheOneSentenceEmptyView', (
      tester,
    ) async {
      await openCollection(tester);

      tester.expectTheOneSentenceEmptyView(
        CollectionsScreen,
        messages(tester).collectionEmpty,
      );
    });

    testWidgets(
      'GivenMembersScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveTheBodysEdge',
      (tester) async {
        final members = mixed(20);
        await openCollection(
          tester,
          membership: members,
          size: Breakpoint.minimumWindowSize,
        );

        await tester.expectTheLastRowEnds24PixelsAboveTheBody(
          CollectionsScreen,
          find
              .ancestor(
                of: inScreen(find.text(members.last.name)),
                matching: find.byType(ListTile),
              )
              .first,
        );
      },
    );

    testWidgets(
      'GivenAnItemTheCoreRefused_WhenTheReportIsDrawn_ThenItsLineIsAnIconBesideItsWords',
      (tester) async {
        final opened = await openCollection(tester);
        opened.gateway.rejections[fileUuid] = ItemRejection.wrongKind;

        await addItems(tester, ['Deep Blue Sea.md']);

        tester.expectAFailuresLine(
          CollectionsScreen,
          messages(tester).collectionItemNotAdded(
            'Deep Blue Sea.md',
            messages(tester).collectionItemWrongKind,
          ),
        );
      },
    );

    testWidgets(
      'GivenTheTrail_WhenDrawn_ThenItsChevronIsMutedAndALongNameIsCut',
      (tester) async {
        const long = Collection(
          uuid: 'c-1',
          name:
              'A collection whose name is long enough to run past the end of '
              'the trail at the minimum window, even at the normal size',
          kind: CollectionKind.file,
        );
        await openCollection(
          tester,
          collection: long,
          size: Breakpoint.minimumWindowSize,
        );

        expect(tester.takeException(), isNull);
        final chevron = tester.widget<Icon>(
          inScreen(find.byIcon(Icons.chevron_right)),
        );
        expect(
          chevron.color,
          BifrostColors.of(
            tester.element(find.byType(CollectionsScreen)),
          ).muted,
        );
        final name = tester.widget<Text>(inScreen(find.text(long.name)));
        expect(name.maxLines, 1);
        expect(name.overflow, TextOverflow.ellipsis);
      },
    );

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, members) in [
        ('Listed', mixed(20)),
        ('None', const <CollectionMember>[]),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenMembersAre${state}_ThenNothingOverflows', (tester) async {
          scaleTheText(tester, scale);
          await openCollection(
            tester,
            membership: members,
            size: Breakpoint.minimumWindowSize,
          );

          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
