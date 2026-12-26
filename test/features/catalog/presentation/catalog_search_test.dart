import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart'
    as gateway
    show CatalogListing;
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_tiles.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/presentation/libraries_view.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_view.dart';
import 'package:alexandria_ui/features/catalog/presentation/catalog_search_view.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/section_heading.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_empty_view.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_menu_bar.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/viewers/presentation/document_viewer_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/fake_folder_picker.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/fake_media_player.dart';
import '../../../support/fake_playback.dart';
import '../../../support/shell_harness.dart';

/// Searching the catalog (UC-11, FR-CT-06, FR-CT-09).
void main() {
  /// Signs in with [listings] bound.
  Future<ProviderContainer> openShell(
    WidgetTester tester, {
    Map<FileType, gateway.CatalogListing>? listings,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
  }) => tester.pumpShell(
    themeMode: themeMode,
    locale: locale,
    extraOverrides: <Override>[
      catalogGatewayProvider.overrideWithValue(
        FakeCatalogGateway(listings: listings),
      ),
      // The empty catalog offers to add a library; cancelling the picker it
      // opens keeps a test that presses it off the platform channel.
      folderPickerProvider.overrideWithValue(FakeFolderPicker()),
    ],
  );

  /// Types [term] into the search field.
  Future<void> search(WidgetTester tester, String term) async {
    await tester.enterText(find.byType(TextField), term);
    await tester.pumpAndSettle();
  }

  /// The active locale's strings, read off the shell that is already open.
  AppLocalizations localizations(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  /// Opens the shell over [gateway] and searches for [term].
  ///
  /// Takes a whole gateway rather than [openShell]'s `listings` map, so a
  /// test can fill it through [FakeCatalogGateway.addDocument].
  Future<void> searchFor(
    WidgetTester tester, {
    required String term,
    required FakeCatalogGateway gateway,
  }) async {
    await tester.pumpShell(
      extraOverrides: [catalogGatewayProvider.overrideWithValue(gateway)],
    );
    await search(tester, term);
  }

  /// A library with two notes and one image in it.
  Map<FileType, gateway.CatalogListing> aLibrary() => {
    FileType.text: loadedDetails([
      aFile(name: 'Deep Blue Sea.md'),
      aFile(uuid: 'c', name: 'Giant Squid.md'),
    ]),
    FileType.image: loadedDetails([
      aFile(uuid: 'b', name: 'blue.png', type: FileType.image),
    ]),
  };

  group('leaving a search behind', () {
    testWidgets(
      'GivenASearchIsOpen_WhenAnotherAreaIsChosen_ThenThatAreaIsShown',
      (tester) async {
        // Navigating is a request for that area. A search left standing would
        // leave the panel highlighting one thing and the content showing
        // another, with only the clear button to escape it.
        await openShell(tester, listings: aLibrary());
        await search(tester, 'blue');

        await tester.openLibrary(shelf);

        expect(find.byType(CatalogSearchResults), findsNothing);
        expect(find.byType(LibraryView), findsOneWidget);
      },
    );

    testWidgets(
      'GivenASearchIsOpen_WhenAnotherAreaIsChosen_ThenTheFieldIsEmpty',
      (tester) async {
        final container = await openShell(tester, listings: aLibrary());
        await search(tester, 'blue');

        await tester.openLibrary(shelf);

        expect(container.read(searchTermProvider), isEmpty);
      },
    );
  });

  group('the areas a catalog search does not answer', () {
    testWidgets(
      'GivenTheBookmarksArea_WhenItOpens_ThenNoCatalogSearchIsOffered',
      (tester) async {
        // Bookmarks are not files, and the catalog search matches file names
        // (FR-CT-06). A field that silently replaced the bookmarks with file
        // results would be offering an answer to a question it cannot ask.
        await openShell(tester, listings: aLibrary());

        await tester.goTo(const BookmarksDestination());
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );

        expect(find.widgetWithText(TextField, l10n.searchLabel), findsNothing);
      },
    );

    testWidgets('GivenALibrary_WhenItOpens_ThenTheCatalogSearchIsOffered', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary());

      await tester.openLibrary(shelf);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      expect(find.widgetWithText(TextField, l10n.searchLabel), findsOneWidget);
    });
  });

  group('the main flow', () {
    testWidgets('GivenTheShell_WhenItOpens_ThenASearchFieldIsOffered', (
      tester,
    ) async {
      await openShell(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      expect(find.widgetWithText(TextField, l10n.searchLabel), findsOneWidget);
    });

    testWidgets('GivenATerm_WhenItIsEntered_ThenMatchesAcrossTypesAreShown', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary());

      await search(tester, 'blue');

      expect(find.text('Deep Blue Sea.md'), findsOneWidget);
      expect(find.text('blue.png'), findsOneWidget);
      expect(find.text('Giant Squid.md'), findsNothing);
    });

    testWidgets('GivenMatchesOfTwoTypes_WhenShown_ThenTheyAreGroupedByType', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary());

      await search(tester, 'blue');

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      // The group headings are the panel's own words for the types.
      expect(find.text(l10n.destinationNotes), findsWidgets);
      expect(find.text(l10n.destinationImages), findsWidgets);
    });

    testWidgets('GivenAMatch_WhenItIsShown_ThenTheTermIsHighlighted', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary());

      await search(tester, 'blue');

      // A rich-text title is what carries the marked span; a plain Text would
      // mean the highlight was never applied.
      final titles = tester.widgetList<Text>(
        find.descendant(of: find.byType(ListTile), matching: find.byType(Text)),
      );
      expect(
        titles.any((text) => text.textSpan != null),
        isTrue,
        reason: 'the matched term should be marked in the name',
      );
    });
  });

  group('nothing matches (AF-01, FR-CT-09)', () {
    testWidgets('GivenNoMatch_WhenTheTermIsEntered_ThenTheTermIsNamed', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary());

      await search(tester, 'reggae');

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.searchNoResults('reggae')), findsOneWidget);
    });
  });

  group('the term is cleared (AF-02)', () {
    testWidgets('GivenASearch_WhenTheTermIsCleared_ThenTheListingReturns', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary());
      await search(tester, 'blue');
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.searchResultsFor('blue')), findsOneWidget);

      await tester.tap(find.byTooltip(l10n.searchClear));
      await tester.pumpAndSettle();

      expect(find.text(l10n.searchResultsFor('blue')), findsNothing);
    });

    testWidgets('GivenAWhitespaceTerm_WhenItIsEntered_ThenNoSearchRuns', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary());

      await search(tester, '   ');

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.searchResultsFor('   ')), findsNothing);
    });
  });

  group('part of the catalog could not be read (AF-03)', () {
    testWidgets('GivenAFailedType_WhenTheCatalogIsSearched_ThenItSaysSo', (
      tester,
    ) async {
      await openShell(
        tester,
        listings: {
          ...aLibrary(),
          FileType.text: const gateway.CatalogListing.failed(
            failure: Failure.disk(family: CoreStatusFamily.file, code: 6),
          ),
        },
      );

      await search(tester, 'blue');

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      // The results are a partial answer, and saying so is the difference
      // between a partial answer and a wrong one.
      expect(find.text(l10n.searchPartial), findsOneWidget);
    });

    testWidgets('GivenEveryTypeAnswers_WhenSearched_ThenNoPartialIsClaimed', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary());

      await search(tester, 'blue');

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.searchPartial), findsNothing);
    });
  });

  group('the catalog is empty (AF-04)', () {
    testWidgets('GivenNothingCatalogued_WhenSearched_ThenAFolderIsOffered', (
      tester,
    ) async {
      await openShell(tester);

      await search(tester, 'blue');

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.catalogEmptyFirstRun), findsOneWidget);

      // The content area's offer, not the left menu's entry beside it.

      await tester.tap(
        find.descendant(
          of: find.byType(ShellContentArea),

          matching: find.text(l10n.libraryAdd),
        ),
      );
      await tester.pumpAndSettle();

      // The add flow runs where the owner is: no screen opens for it.
      expect(find.byType(LibrariesView), findsNothing);
    });
  });

  group('naming results', () {
    testWidgets('GivenAMatch_WhenTheResultsAreShown_ThenItReadsItsFileName', (
      tester,
    ) async {
      // A file's name on disk is what it is called.
      await searchFor(
        tester,
        term: 'notes',
        gateway: FakeCatalogGateway()
          ..addDocument(uuid: '2', name: 'notes.pdf'),
      );

      // Exact rather than containing: the subtitle shows the file's path,
      // which also contains "notes.pdf" as its tail, and a containing match
      // would pass even if the title itself were never checked.
      expect(find.text('notes.pdf'), findsOneWidget);
    });
  });

  for (final (name, locale) in [
    ('English', const Locale('en')),
    ('Portuguese', const Locale('pt', 'BR')),
  ]) {
    testWidgets('Given${name}_WhenNothingMatches_ThenItIsLocalized', (
      tester,
    ) async {
      await openShell(tester, listings: aLibrary(), locale: locale);

      await search(tester, 'reggae');

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(l10n.searchNoResults('reggae'), isNot(startsWith('search')));
      expect(find.text(l10n.searchNoResults('reggae')), findsOneWidget);
    });
  }
  // Testing Specification 7.1: both themes are test surface, not review
  // surface. A screen that only reads correctly in one is a failing screen.
  group('both themes', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${mode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheScreenOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openShell(tester, themeMode: mode);

          expect(
            Theme.of(tester.element(find.byType(ShellScreen).first)).brightness,
            mode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }
  });
  group('a hit that lives in a library', () {
    // A library keeps its files out of the type panels, so a result found
    // here and then missing from its panel reads as a bug. The row says why
    // (FR-CT-16).
    Future<void> searchInLibrary(
      WidgetTester tester, {
      String? libraryUuid = 'lib-1',
      List<Library> libraries = const [
        Library(uuid: 'lib-1', name: 'Rust course', rootPath: '/courses/rust'),
      ],
    }) async {
      // Named `catalog` rather than `gateway`: this file imports the domain
      // listing under that prefix, and a local of the same name hides it.
      final catalog = FakeCatalogGateway(
        listings: {
          FileType.document: gateway.CatalogListing.loaded(
            files: [
              FileDetails(
                file: aFile(name: 'lecture-01.pdf'),
                libraryUuid: libraryUuid,
              ),
            ],
          ),
        },
      );

      await tester.pumpShell(
        extraOverrides: [
          catalogGatewayProvider.overrideWithValue(catalog),
          libraryGatewayProvider.overrideWithValue(
            FakeLibraryGateway(libraries: libraries),
          ),
        ],
      );
      await search(tester, 'lecture');
    }

    testWidgets('GivenAHitInALibrary_WhenItIsListed_ThenItNamesTheLibrary', (
      tester,
    ) async {
      await searchInLibrary(tester);

      expect(
        find.text(localizations(tester).searchInLibrary('Rust course')),
        findsOneWidget,
      );
    });

    testWidgets(
      'GivenAHitOutsideEveryLibrary_WhenItIsListed_ThenItIsNotTagged',
      (tester) async {
        // The half that makes the test above mean something: a row that tagged
        // everything would pass it.
        await searchInLibrary(tester, libraryUuid: null);

        expect(find.byType(Chip), findsNothing);
      },
    );

    testWidgets(
      'GivenTheLibrariesAreNotReadYet_WhenAHitIsListed_ThenItStillSaysItIsInOne',
      (tester) async {
        // The name is looked up, not carried on the row — so the tag has to
        // work before the lookup answers. Saying "in a library" is the part
        // that explains the panel the file is missing from.
        await searchInLibrary(tester, libraries: const []);

        expect(
          find.text(localizations(tester).searchInALibrary),
          findsOneWidget,
        );
      },
    );
  });

  group('drawn from Bifrost', () {
    /// The rows of a search across [files], in the window [size] at text
    /// [scale]: some long, some in a library, some partial.
    Future<void> searchAcross(
      WidgetTester tester, {
      required Map<FileType, gateway.CatalogListing> listings,
      required String term,
      Size size = const Size(1280, 800),
      double scale = 1,
      List<Override> extraOverrides = const [],
    }) async {
      if (scale != 1) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await tester.pumpShell(
        surfaceSize: size,
        extraOverrides: [
          catalogGatewayProvider.overrideWithValue(
            FakeCatalogGateway(listings: listings),
          ),
          libraryGatewayProvider.overrideWithValue(
            FakeLibraryGateway(
              libraries: const [
                Library(
                  uuid: 'lib-1',
                  name: 'Rust course',
                  rootPath: '/courses/rust',
                ),
              ],
            ),
          ),
          folderPickerProvider.overrideWithValue(FakeFolderPicker()),
          ...extraOverrides,
        ],
      );
      await search(tester, term);
    }

    /// Notes whose names and paths run from short to long, the odd ones in a
    /// library, and one image.
    Map<FileType, gateway.CatalogListing> mixed({int notes = 6}) => {
      FileType.text: gateway.CatalogListing.loaded(
        files: [
          for (var i = 0; i < notes; i++)
            FileDetails(
              file: aFile(
                uuid: 'note-$i',
                name: i.isEven
                    ? 'blue $i.md'
                    : 'A blue note whose name is long enough to be cut at '
                          'the end of its row, number $i.md',
                path: i.isEven
                    ? null
                    : '/home/owner/a/very/long/path/that/goes/on/and/on/'
                          'past/the/edge/of/any/row/note-$i.md',
              ),
              libraryUuid: i.isOdd ? 'lib-1' : null,
            ),
        ],
      ),
      FileType.image: loadedDetails([
        aFile(uuid: 'b', name: 'blue.png', type: FileType.image),
      ]),
    };

    Finder inResults(Finder finder) => find.descendant(
      of: find.byType(CatalogSearchResults),
      matching: finder,
    );

    Finder pagePanel() => find
        .ancestor(
          of: find.byType(ShellContentArea),
          matching: find.byType(BifrostPanel),
        )
        .first;

    testWidgets(
      'GivenMatchesOfTwoTypes_WhenResultsAreDrawn_ThenEachGroupHasASectionHeading',
      (tester) async {
        await searchAcross(tester, listings: aLibrary(), term: 'blue');
        final l10n = localizations(tester);

        for (final title in [l10n.destinationNotes, l10n.destinationImages]) {
          expect(
            inResults(find.widgetWithText(SectionHeading, title)),
            findsOneWidget,
            reason: title,
          );
        }
      },
    );

    testWidgets(
      'GivenAMatch_WhenItsRowIsDrawn_ThenTheTermIsUnderlinedInTheAccent',
      (tester) async {
        await searchAcross(tester, listings: aLibrary(), term: 'blue');

        final drawn = tester
            .widgetList<RichText>(inResults(find.byType(RichText)))
            .singleWhere((text) => text.text.toPlainText() == 'blue.png');

        // Each run of words with the style it is drawn in: its own merged
        // over every span's above it, down from the row's.
        final runs = <String, TextStyle>{};
        void walk(InlineSpan span, TextStyle inherited) {
          final style = inherited.merge(span.style);
          if (span is TextSpan) {
            if (span.text case final String text when text.isNotEmpty) {
              runs[text] = style;
            }
            for (final child in span.children ?? const <InlineSpan>[]) {
              walk(child, style);
            }
          }
        }

        walk(drawn.text, const TextStyle());
        expect(runs.keys, ['blue', '.png']);

        final accent = BifrostColors.of(
          tester.element(find.byWidget(drawn)),
        ).accent;
        final term = runs['blue']!;
        final rest = runs['.png']!;
        // Marked by its shape as well as its colour: the name is already
        // bold, so weight could not tell the term apart.
        expect(term.decoration, TextDecoration.underline);
        expect(term.decorationColor, accent);
        expect(term.color, accent);
        expect(rest.decoration ?? TextDecoration.none, TextDecoration.none);
        expect(rest.color, isNot(accent));
      },
    );

    for (final (given, listings, term, icon, offersALibrary) in [
      ('NoMatch', aLibrary(), 'reggae', Icons.search_off_outlined, false),
      (
        'AnEmptyCatalog',
        const <FileType, gateway.CatalogListing>{},
        'blue',
        Icons.inbox_outlined,
        true,
      ),
    ]) {
      testWidgets('Given${given}_WhenDrawn_ThenItIsTheOneSentenceEmptyView', (
        tester,
      ) async {
        await searchAcross(tester, listings: listings, term: term);
        final l10n = localizations(tester);

        final view = inResults(find.byType(ShellEmptyView));
        expect(view, findsOneWidget);
        final drawn = tester.widget<ShellEmptyView>(view);
        expect(
          drawn.message,
          offersALibrary
              ? l10n.catalogEmptyFirstRun
              : l10n.searchNoResults(term),
        );
        expect(drawn.icon, icon);
        expect(
          find.descendant(
            of: view,
            matching: find.widgetWithText(FilledButton, l10n.libraryAdd),
          ),
          offersALibrary ? findsOneWidget : findsNothing,
        );
        expect(
          find.ancestor(of: view, matching: find.byType(ShellStateScroll)),
          findsOneWidget,
        );
        expect(find.byType(BifrostEmptyState), findsNothing);
      });
    }

    for (final (given, term) in [('Results', 'blue'), ('NoMatch', 'reggae')]) {
      testWidgets('GivenAPartialAnswerWith$given'
          '_WhenDrawn_ThenTheNoteIsMutedWithAnInformationIcon', (tester) async {
        await searchAcross(
          tester,
          listings: {
            ...aLibrary(),
            FileType.document: const gateway.CatalogListing.failed(
              failure: Failure.disk(family: CoreStatusFamily.file, code: 6),
            ),
          },
          term: term,
        );
        final l10n = localizations(tester);

        final note = inResults(
          find.widgetWithText(IconBesideText, l10n.searchPartial),
        );
        expect(note, findsOneWidget);
        final drawn = tester.widget<IconBesideText>(note);
        final muted = BifrostColors.of(tester.element(note)).muted;
        expect(drawn.icon, Icons.info_outline);
        expect(drawn.colour, muted);
        expect(drawn.style?.color, muted);
      });
    }

    testWidgets('GivenAPartialAnswerAndNoMatch_WhenDrawn'
        '_ThenTheNoteFollowsItsSentenceCentredUnderIt', (tester) async {
      final semantics = tester.ensureSemantics();
      await searchAcross(
        tester,
        listings: {
          ...aLibrary(),
          FileType.document: const gateway.CatalogListing.failed(
            failure: Failure.disk(family: CoreStatusFamily.file, code: 6),
          ),
        },
        term: 'reggae',
      );
      final l10n = localizations(tester);

      final sentence = inResults(find.text(l10n.searchNoResults('reggae')));
      final note = inResults(
        find.widgetWithText(IconBesideText, l10n.searchPartial),
      );
      // In the empty state's own scroll, under the view rather than as
      // its action.
      expect(
        find.ancestor(of: note, matching: find.byType(ShellStateScroll)),
        findsOneWidget,
      );
      expect(
        find.ancestor(of: note, matching: find.byType(ShellEmptyView)),
        findsNothing,
      );
      expect(
        tester.getTopLeft(note).dy,
        greaterThan(tester.getBottomLeft(sentence).dy),
      );
      expect(
        tester.getCenter(note).dx,
        moreOrLessEquals(tester.getCenter(sentence).dx, epsilon: 1),
      );

      final order = tester.semantics.simulatedAccessibilityTraversal().toList();
      final said = order.indexWhere(
        (node) => node.label == l10n.searchNoResults('reggae'),
      );
      final noted = order.indexWhere(
        (node) => node.label == l10n.searchPartial,
      );
      expect([said, noted], everyElement(isNonNegative));
      expect(said, lessThan(noted));
      semantics.dispose();
    });

    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'GivenResultsOfMixedLengths_WhenListed_ThenEveryRowHasOneHeight'
        ' (text at ${scale}x)',
        (tester) async {
          await searchAcross(
            tester,
            listings: mixed(notes: 2),
            term: 'blue',
            size: Breakpoint.minimumWindowSize,
            scale: scale,
          );

          // A short name, a long one in a library, and an image's.
          final rows = inResults(find.byType(ListTile));
          expect(rows, findsNWidgets(3));
          final heights = {
            for (var i = 0; i < 3; i++) tester.getSize(rows.at(i)).height,
          };
          expect(heights, hasLength(1));
          final row = heights.single;
          expect(row, greaterThanOrEqualTo(BifrostSizes.row));
          expect(
            row,
            FileRow.heightIn(tester.element(rows.first), detailed: false),
            reason: "a result is as high as a file's row in a library",
          );
          if (scale > 1) expect(row, greaterThan(BifrostSizes.row));
          expect(
            tester
                .widget<Chip>(inResults(find.byType(Chip)).first)
                .visualDensity,
            VisualDensity.compact,
            reason: 'the library tag is a label, not a target',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final (tier, size) in [
      ('Icons', Breakpoint.minimumWindowSize),
      ('Labels', const Size(1280, 800)),
      ('Wide', const Size(1700, 1000)),
    ]) {
      testWidgets(
        'GivenThe${tier}Tier_WhenResultsAreDrawn_ThenTheirFirstLineStartsWhereTheBarsTitleDoes',
        (tester) async {
          await searchAcross(
            tester,
            listings: aLibrary(),
            term: 'blue',
            size: size,
          );
          final l10n = localizations(tester);

          expect(
            tester
                .getTopLeft(inResults(find.text(l10n.searchResultsFor('blue'))))
                .dx,
            tester
                .getTopLeft(
                  find.descendant(
                    of: find.byType(ShellMenuBar),
                    matching: find.text(l10n.destinationHome),
                  ),
                )
                .dx,
          );
        },
      );
    }

    testWidgets(
      'GivenResultsScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveThePanelsEdge',
      (tester) async {
        await searchAcross(
          tester,
          listings: mixed(notes: 20),
          term: 'blue',
          size: Breakpoint.minimumWindowSize,
        );

        final results = tester.state<ScrollableState>(
          inResults(find.byType(Scrollable)).last,
        );
        expect(results.position.maxScrollExtent, greaterThan(0));
        results.position.jumpTo(results.position.maxScrollExtent);
        await tester.pumpAndSettle();

        final last = find
            .ancestor(
              of: inResults(find.text('blue.png')),
              matching: find.byType(ListTile),
            )
            .first;
        expect(
          tester.getRect(pagePanel()).bottom - tester.getRect(last).bottom,
          BifrostSpace.s24,
        );
      },
    );

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, listings, term) in [
        ('Results', mixed(), 'blue'),
        (
          'APartialNoMatch',
          {
            ...aLibrary(),
            FileType.document: const gateway.CatalogListing.failed(
              failure: Failure.disk(family: CoreStatusFamily.file, code: 6),
            ),
          },
          'reggae',
        ),
        ('AnEmptyCatalog', const <FileType, gateway.CatalogListing>{}, 'blue'),
      ]) {
        testWidgets(
          'GivenTheMinimumWindowWithTextAt${given}ItsSize_When${state}AreDrawn_ThenNothingOverflows',
          (tester) async {
            await searchAcross(
              tester,
              listings: listings,
              term: term,
              size: Breakpoint.minimumWindowSize,
              scale: scale,
            );

            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('opening a result (UC-13 main flow step 1)', () {
    testWidgets('GivenAResult_WhenItIsTapped_ThenTheFileItselfOpens', (
      tester,
    ) async {
      await openShell(
        tester,
        listings: {
          FileType.document: loadedDetails([
            aFile(name: 'Blue Book.epub', type: FileType.document),
          ]),
        },
      );
      await search(tester, 'blue');

      await tester.tap(find.text('Blue Book.epub'));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentViewerScreen), findsOneWidget);
    });

    testWidgets(
      'GivenMatchingTracks_WhenOneIsTapped_ThenItPlaysThroughTheMatchingTracks',
      (tester) async {
        final container = await tester.pumpShell(
          extraOverrides: [
            catalogGatewayProvider.overrideWithValue(
              FakeCatalogGateway(
                listings: {
                  FileType.audio: loadedDetails([
                    aFile(
                      uuid: 't-a',
                      name: 'blue-a.flac',
                      type: FileType.audio,
                    ),
                    aFile(uuid: 't-r', name: 'red.flac', type: FileType.audio),
                    aFile(
                      uuid: 't-b',
                      name: 'blue-b.flac',
                      type: FileType.audio,
                    ),
                  ]),
                },
              ),
            ),
            audioPlayerProvider.overrideWithValue(FakeMediaPlayer()),
            playbackSourceGatewayProvider.overrideWithValue(
              FakePlaybackSourceGateway()..pathFor = (uuid) => '/music/$uuid',
            ),
            coverGatewayProvider.overrideWithValue(FakeCoverGateway()),
          ],
        );
        await search(tester, 'blue');

        await tester.tap(find.text('blue-b.flac'));
        await tester.pumpAndSettle();

        final playing = container.read(audioPlaybackControllerProvider);
        expect(playing.current?.uuid, 't-b');
        // The queue is what the search showed, not the whole catalog: a track
        // that did not match is not one the owner asked to hear.
        expect(
          playing.queue.map((file) => file.uuid),
          unorderedEquals(['t-a', 't-b']),
        );
      },
    );
  });
}
