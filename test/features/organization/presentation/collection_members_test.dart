import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_file.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/organization/domain/bookmark.dart';
import 'package:alexandria_ui/features/organization/domain/collection.dart';
import 'package:alexandria_ui/features/organization/domain/collection_gateway.dart';
import 'package:alexandria_ui/features/organization/presentation/collections_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_empty_view.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/two_line_row.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/dialog_ways_out.dart';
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
    List<CatalogFile>? files,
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
              FileType.text: loadedDetails(files ?? [aFile()]),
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

  group("the chooser, drawn as Bifrost's dialog", () {
    /// Files named from short to long, sorted as the chooser lists them.
    List<CatalogFile> many(int count) => [
      for (var i = 0; i < count; i++)
        aFile(
          uuid: 'file-$i',
          name: i.isEven
              ? 'Note ${i.toString().padLeft(2, '0')}.md'
              : 'Note ${i.toString().padLeft(2, '0')} whose name is long enough '
                    'to run past the end of its row in the chooser.md',
        ),
    ];

    /// Opens the chooser over the open collection.
    Future<void> openChooser(WidgetTester tester) async {
      await tester.tap(find.text(messages(tester).collectionAddItems));
      await tester.pumpAndSettle();
    }

    Finder theDialog() => find.ancestor(
      of: find.text(
        lookupAppLocalizations(const Locale('en')).collectionAddChosen,
      ),
      matching: find.byType(AlertDialog),
    );

    Finder surface() =>
        find.descendant(of: theDialog(), matching: find.byType(Material)).first;

    Finder theList() =>
        find.descendant(of: theDialog(), matching: find.byType(ListView));

    Finder actions(WidgetTester tester) => find.descendant(
      of: theDialog(),
      matching: find.byWidgetPredicate(
        (widget) => widget is TextButton || widget is FilledButton,
      ),
    );

    testWidgets('GivenManyItems_WhenTheChooserIsOpen'
        '_ThenItsListScrollsInsideTheDialogAtItsPresentHeight', (tester) async {
      await openCollection(
        tester,
        files: many(40),
        size: const Size(1280, 800),
      );
      await openChooser(tester);

      expect(theDialog(), findsOneWidget);
      expect(
        (tester.widget<AlertDialog>(theDialog()).title! as Text).data,
        messages(tester).collectionAddItems,
      );
      expect(tester.getSize(surface()).width, BifrostSizes.dialogMax);
      expect(tester.getSize(theList()).height, 420);
      final list = tester.state<ScrollableState>(
        find.descendant(of: theList(), matching: find.byType(Scrollable)),
      );
      expect(list.position.maxScrollExtent, greaterThan(0));
      expect(inPicker(find.byType(CheckboxListTile)), findsWidgets);
    });

    // The plan's global constraint: the minimum window, text at 1.5× and 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
          '_WhenTheChooserIsOpenWithManyItems'
          '_ThenItsTwoActionsStayInTheWindow', (tester) async {
        scaleTheText(tester, scale);
        await openCollection(
          tester,
          files: many(40),
          size: Breakpoint.minimumWindowSize,
        );
        await openChooser(tester);

        expect(tester.takeException(), isNull);
        final window = Offset.zero & Breakpoint.minimumWindowSize;
        final dialog = tester.getRect(surface());
        expect(dialog.top, greaterThanOrEqualTo(window.top));
        expect(dialog.bottom, lessThanOrEqualTo(window.bottom));
        expect(actions(tester), findsNWidgets(2));
        for (var i = 0; i < 2; i++) {
          final rect = tester.getRect(actions(tester).at(i));
          expect(rect.top, greaterThanOrEqualTo(window.top));
          expect(rect.bottom, lessThanOrEqualTo(window.bottom));
          expect(rect.right, lessThanOrEqualTo(window.right));
        }
        expect(tester.getSize(theList()).height, 420);
      });
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('GivenItemsWithLongAndShortNames_WhenTheChooserIsOpen'
          '_ThenEveryRowHasOneHeight (text at ${scale}x)', (tester) async {
        scaleTheText(tester, scale);
        await openCollection(
          tester,
          files: many(2),
          size: Breakpoint.minimumWindowSize,
        );
        await openChooser(tester);

        // One height, the theme's own for a one-line tile (not the
        // pages' two-line row).
        final rows = inPicker(find.byType(CheckboxListTile));
        expect(rows, findsNWidgets(2));
        expect(
          tester.getSize(rows.at(0)).height,
          tester.getSize(rows.at(1)).height,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('GivenNothingToOffer_WhenTheChooserIsOpen'
        '_ThenItIsTheOneSentenceEmptyView', (tester) async {
      await openCollection(tester, files: const []);
      await openChooser(tester);

      final view = inPicker(find.byType(ShellEmptyView));
      expect(view, findsOneWidget);
      expect(
        tester.widget<ShellEmptyView>(view).message,
        messages(tester).collectionNoCandidates,
      );
      expect(
        tester
            .getSize(
              find.ancestor(of: view, matching: find.byType(ShellStateScroll)),
            )
            .height,
        420,
      );
    });

    // Review Focus 5: every way out adds nothing, and the focus is where it
    // was (on the dialog, not on a control).
    testWidgets('GivenTheChooser_WhenOpened_ThenNoControlHasTheFocus', (
      tester,
    ) async {
      await openCollection(tester);
      await openChooser(tester);

      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
    });

    for (final way in [...WayOut.values, null]) {
      final by = way?.label ?? 'Cancel';
      testWidgets('GivenTheChooserWithAnItemChosen_WhenLeftBy$by'
          '_ThenItClosesAndNothingIsAdded', (tester) async {
        final opened = await openCollection(tester);
        await openChooser(tester);
        await tester.tap(inPicker(find.text('Deep Blue Sea.md')));
        await tester.pumpAndSettle();

        if (way == null) {
          await tester.tap(
            inPicker(find.widgetWithText(TextButton, messages(tester).cancel)),
          );
          await tester.pumpAndSettle();
        } else {
          await leaveBy(tester, way);
        }

        expect(theDialog(), findsNothing);
        expect(opened.gateway.added, isEmpty);
        expect(find.byType(CollectionsScreen), findsOneWidget);
      });
    }
  });
}
