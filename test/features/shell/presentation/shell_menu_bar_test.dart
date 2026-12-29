import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/presentation/catalog_search_view.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_view.dart';
import 'package:alexandria_ui/features/libraries/presentation/libraries_view.dart';
import 'package:alexandria_ui/features/lifecycle/presentation/missing_files_screen.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/menu_entry.dart';
import 'package:alexandria_ui/features/shell/presentation/library_menu.dart';
import 'package:alexandria_ui/features/shell/presentation/preferences_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/settings_menu.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_menu_bar.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_navigation_panel.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/fake_folder_picker.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/shell_harness.dart';

/// The shell's menu bar (UC-37 main flow step 1, UC-39, FR-UX-01, FR-UX-02).
void main() {
  AppLocalizations localizations(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  /// Opens the Library menu.
  Future<void> openLibrary(WidgetTester tester) async {
    await tester.tap(find.byType(LibraryMenu));
    await tester.pumpAndSettle();
  }

  group('placement (FR-UX-01)', () {
    testWidgets('GivenASignedInOwner_WhenTheShellOpens_ThenTheMenuBarIsShown', (
      tester,
    ) async {
      await tester.pumpShell();

      expect(find.byType(ShellMenuBar), findsOneWidget);
    });

    testWidgets(
      'GivenTheShell_WhenTheMenuBarIsShown_ThenTheRailCarriesNoLibraryMenu',
      (tester) async {
        // The rail is destinations and nothing else: a second entry point
        // would be two controls claiming to be one.
        await tester.pumpShell();

        expect(
          find.descendant(
            of: find.byType(ShellNavigationPanel),
            matching: find.byType(LibraryMenu),
          ),
          findsNothing,
        );
      },
    );
  });

  group('the library menu (UC-37 main flow step 1)', () {
    testWidgets(
      'GivenTheMenuBar_WhenTheLibraryMenuIsOpened_ThenEveryLibraryWideAreaIsOffered',
      (tester) async {
        await tester.pumpShell();
        final l10n = localizations(tester);

        await openLibrary(tester);

        for (final label in [
          l10n.libraryMenuAdd,
          l10n.libraryMenuManage,
          l10n.collectionsOpen,
          l10n.watchlistsOpen,
          l10n.readingListsOpen,
          l10n.deletedItemsOpen,
          l10n.missingFilesOpen,
        ]) {
          // In the menu itself, so the same words elsewhere in the shell
          // cannot satisfy it.
          expect(
            find.descendant(
              of: find.byType(MenuItemButton),
              matching: find.text(label),
            ),
            findsOneWidget,
            reason: label,
          );
        }
      },
    );

    testWidgets(
      'GivenTheLibraryMenu_WhenItIsOpened_ThenTheLibrariesHeadingComesFirst',
      (tester) async {
        await tester.pumpShell();
        final l10n = localizations(tester);

        await openLibrary(tester);

        final headings = tester
            .widgetList<MenuGroupHeading>(find.byType(MenuGroupHeading))
            .map((heading) => heading.text);
        expect(headings.first, l10n.libraryMenuLibraries);
        expect(
          tester.getTopLeft(find.text(l10n.libraryMenuAdd)).dy,
          greaterThan(
            tester.getTopLeft(find.byType(MenuGroupHeading).first).dy,
          ),
        );
        expect(
          tester.getTopLeft(find.text(l10n.libraryMenuAdd)).dy,
          lessThan(tester.getTopLeft(find.text(l10n.libraryMenuManage)).dy),
        );
      },
    );

    testWidgets(
      'GivenTheLibraryMenu_WhenAddLibraryIsChosen_ThenTheAddFlowStarts',
      (tester) async {
        final picker = FakeFolderPicker();
        await tester.pumpShell(
          extraOverrides: <Override>[
            folderPickerProvider.overrideWithValue(picker),
          ],
        );
        final l10n = localizations(tester);

        await openLibrary(tester);
        await tester.tap(find.text(l10n.libraryMenuAdd));
        await tester.pumpAndSettle();

        expect(picker.openCount, 1);
        // Where the owner already is: no screen was opened for it.
        expect(find.byType(LibrariesView), findsNothing);
      },
    );

    testWidgets(
      'GivenTheLibraryMenu_WhenManageLibrariesIsChosen_ThenTheDialogOpens',
      (tester) async {
        await tester.pumpShell();
        final l10n = localizations(tester);

        await openLibrary(tester);
        await tester.tap(find.text(l10n.libraryMenuManage));
        await tester.pumpAndSettle();

        expect(find.byType(LibrariesView), findsOneWidget);
        expect(find.byType(Dialog), findsOneWidget);
      },
    );

    testWidgets('GivenTheLibraryMenu_WhenAnEntryIsChosen_ThenItsScreenOpens', (
      tester,
    ) async {
      await tester.pumpShell();
      final l10n = localizations(tester);

      await openLibrary(tester);
      await tester.tap(find.text(l10n.missingFilesOpen));
      await tester.pumpAndSettle();

      expect(find.byType(MissingFilesScreen), findsOneWidget);
    });
  });

  group('across the breakpoints (FR-UX-02)', () {
    testWidgets(
      'GivenACompactWindow_WhenTheMenuBarIsShown_ThenTheLibraryMenuIsIconOnly',
      (tester) async {
        await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);
        final l10n = localizations(tester);

        expect(
          find.descendant(
            of: find.byType(LibraryMenu),
            matching: find.text(l10n.libraryToolsLabel),
          ),
          findsNothing,
        );
        expect(find.byIcon(Icons.widgets_outlined), findsOneWidget);
      },
    );

    testWidgets(
      'GivenACompactWindow_WhenTheLibraryMenuIsOpened_ThenEveryEntryIsStillReachable',
      (tester) async {
        // Collapsed, not clipped: the trigger loses its label and the menu
        // behind it loses nothing.
        await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);
        final l10n = localizations(tester);

        await openLibrary(tester);

        expect(find.text(l10n.missingFilesOpen), findsOneWidget);
      },
    );

    testWidgets(
      'GivenAMediumWindow_WhenTheMenuBarIsShown_ThenTheLibraryMenuIsLabelled',
      (tester) async {
        await tester.pumpShell(surfaceSize: const Size(1280, 800));
        final l10n = localizations(tester);

        expect(
          find.descendant(
            of: find.byType(LibraryMenu),
            matching: find.text(l10n.libraryToolsLabel),
          ),
          findsOneWidget,
        );
      },
    );

    // The Settings menu collapses the same way the Library menu does; it
    // needs the same three checks so a regression in one trigger's tooltip
    // wiring cannot hide behind the other trigger's coverage.
    testWidgets(
      'GivenACompactWindow_WhenTheMenuBarIsShown_ThenTheSettingsMenuIsIconOnly',
      (tester) async {
        await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);
        final l10n = localizations(tester);

        expect(
          find.descendant(
            of: find.byType(SettingsMenu),
            matching: find.text(l10n.settingsMenuLabel),
          ),
          findsNothing,
        );
        expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      },
    );

    testWidgets(
      'GivenACompactWindow_WhenTheSettingsMenuCollapses_ThenItsTooltipIsReachable',
      (tester) async {
        // A hoverable, non-zero-size hit region: the same measurement that
        // catches a tooltip anchored to a shrunk-away child instead of the
        // whole trigger.
        await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);
        final l10n = localizations(tester);

        final size = tester.getSize(find.byTooltip(l10n.settingsMenuOpen));
        expect(size.width, greaterThan(0));
        expect(size.height, greaterThan(0));
      },
    );

    testWidgets(
      'GivenACompactWindow_WhenTheSettingsMenuIsOpened_ThenPreferencesIsStillReachable',
      (tester) async {
        await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);
        final l10n = localizations(tester);

        await tester.tap(find.byType(SettingsMenu));
        await tester.pumpAndSettle();

        expect(find.text(l10n.preferencesLabel), findsOneWidget);
      },
    );
  });

  group('the settings menu (UC-39 main flow step 1)', () {
    testWidgets(
      'GivenTheMenuBar_WhenTheSettingsMenuIsOpened_ThenPreferencesAreOffered',
      (tester) async {
        await tester.pumpShell();
        final l10n = localizations(tester);

        await tester.tap(find.byType(SettingsMenu));
        await tester.pumpAndSettle();

        expect(find.text(l10n.preferencesLabel), findsOneWidget);
      },
    );

    testWidgets(
      'GivenTheSettingsMenu_WhenItIsOpened_ThenNoAccountActionIsOffered',
      (tester) async {
        // There is no account: the menu that held "Change credentials" and
        // "Sign out" keeps Preferences only (library navigation design §2).
        await tester.pumpShell();

        await tester.tap(find.byType(SettingsMenu));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.key_outlined), findsNothing);
        expect(find.byIcon(Icons.logout_outlined), findsNothing);
      },
    );

    testWidgets(
      'GivenTheSettingsMenu_WhenPreferencesAreChosen_ThenTheDialogOpens',
      (tester) async {
        await tester.pumpShell();
        final l10n = localizations(tester);

        await tester.tap(find.byType(SettingsMenu));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.preferencesLabel));
        await tester.pumpAndSettle();

        expect(find.byType(PreferencesDialog), findsOneWidget);
      },
    );

    testWidgets(
      'GivenTheShell_WhenTheRailIsShown_ThenItCarriesNoActionsBesideDestinations',
      (tester) async {
        // The rail is destinations and nothing else once the bar carries the
        // two actions that used to sit under it.
        await tester.pumpShell();

        expect(
          find.descendant(
            of: find.byType(ShellNavigationPanel),
            matching: find.byIcon(Icons.settings_outlined),
          ),
          findsNothing,
        );
      },
    );
  });

  group('the search field (UC-11 main flow step 1)', () {
    testWidgets(
      'GivenTheShell_WhenAFileTypeIsShown_ThenTheSearchFieldIsInTheMenuBar',
      (tester) async {
        await tester.pumpShell();

        expect(
          find.descendant(
            of: find.byType(ShellMenuBar),
            matching: find.byType(CatalogSearchField),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'GivenTheShell_WhenBookmarksAreShown_ThenNoSearchFieldIsOffered',
      (tester) async {
        // FR-CT-06 matches files and metadata, and a bookmark is neither: the
        // field would answer a question the area cannot ask.
        final container = await tester.pumpShell();

        container
            .read(shellControllerProvider.notifier)
            .go(const BookmarksDestination());
        await tester.pumpAndSettle();

        expect(find.byType(CatalogSearchField), findsNothing);
      },
    );

    testWidgets(
      'GivenTheMenuBarsField_WhenATermIsTyped_ThenTheResultsReplaceTheListing',
      (tester) async {
        await tester.pumpShell();

        await tester.enterText(find.byType(CatalogSearchField), 'anything');
        await tester.pumpAndSettle();

        expect(find.byType(CatalogSearchResults), findsOneWidget);
      },
    );
  });

  group('the bar\'s fit with the field shown (FR-UX-01, FR-UX-02)', () {
    // Every golden captures bookmarks, which withholds the field, so none of
    // them ever exercises the arrangement the bar spends most of its life
    // in: a full `TextField` — label, prefix icon — sitting in a `Row`
    // beside the `MenuBar`. A compact-window test elsewhere already renders
    // that arrangement at the bar's narrowest width, so a `RenderFlex`
    // overflow there would already throw; what nothing checks is the bar's
    // height and whether the field actually shares the menus' row rather
    // than being pushed onto one of its own.
    //
    // Bifrost draws a labelled `TextField` `BifrostSizes.control` (44)
    // logical pixels tall, and the menus' triggers 48 (Material's own
    // minimum for a menu button, which Bifrost's theme leaves as it is);
    // `ShellMenuBar` puts `BifrostSpace.s8` (8) of padding above and below
    // the tallest of them, so a bar doing its job sits at 64. 64 is the
    // ceiling used below: no slack left, and far from the height of a
    // genuinely broken layout — the field wrapping under the menu row and
    // roughly doubling the bar's height.
    const maxBarHeight = 64.0;

    Future<void> expectTheBarFitsInOneRow(WidgetTester tester) async {
      final barHeight = tester.getSize(find.byType(ShellMenuBar)).height;
      expect(barHeight, lessThanOrEqualTo(maxBarHeight));

      final libraryRect = tester.getRect(find.byType(LibraryMenu));
      final settingsRect = tester.getRect(find.byType(SettingsMenu));
      final fieldRect = tester.getRect(find.byType(CatalogSearchField));

      // Same row rather than one control pushing the other out of the bar:
      // each control's vertical extent overlaps the other two's.
      for (final menuRect in [libraryRect, settingsRect]) {
        expect(fieldRect.top, lessThan(menuRect.bottom));
        expect(fieldRect.bottom, greaterThan(menuRect.top));
      }
    }

    testWidgets(
      'GivenTheMinimumWindow_WhenASearchableDestinationIsShown_ThenTheBarFitsInOneRow',
      (tester) async {
        await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);
        await tester.openLibrary(shelf);

        await expectTheBarFitsInOneRow(tester);
      },
    );

    testWidgets(
      'GivenAMediumWindow_WhenASearchableDestinationIsShown_ThenTheBarFitsInOneRow',
      (tester) async {
        await tester.pumpShell(surfaceSize: const Size(1280, 800));
        await tester.openLibrary(shelf);

        await expectTheBarFitsInOneRow(tester);
      },
    );
  });

  group('the page\'s bar (Decision 3)', () {
    Finder inBar(Finder finder) =>
        find.descendant(of: find.byType(ShellMenuBar), matching: finder);

    /// The page inset at [width], where the bar's row starts and ends.
    double insetAt(double width) => Breakpoint.of(width).pageInset;

    for (final (where, search) in [
      ('Home', false),
      ('Bookmarks', false),
      ('ASearch', true),
    ]) {
      testWidgets(
        'GivenHomeBookmarksOrASearch_WhenTheBarIsDrawn_ThenItsTitleIsTheDestinationsNameInTheHeadlineStyle'
        ' ($where)',
        (tester) async {
          await tester.pumpShell();
          final l10n = localizations(tester);
          final String title;
          switch (where) {
            case 'Bookmarks':
              await tester.goTo(const BookmarksDestination());
              title = l10n.destinationBookmarks;
            case _ when search:
              // A search over a library is headed by the library's name.
              await tester.openLibrary(shelf);
              await tester.enterText(find.byType(CatalogSearchField), 'any');
              await tester.pumpAndSettle();
              title = shelf.name;
            case _:
              title = l10n.destinationHome;
          }

          expect(
            find.descendant(
              of: find.byType(ShellContentArea),
              matching: find.text(title),
            ),
            findsOneWidget,
          );
          expect(inBar(find.text(title)), findsOneWidget);
          final context = tester.element(find.byType(ShellMenuBar));
          final headline = Theme.of(context).textTheme.headlineSmall!;
          final style = tester.widget<Text>(inBar(find.text(title))).style!;
          expect(style.fontSize, headline.fontSize);
          expect(style.fontWeight, headline.fontWeight);
          expect(style.color, BifrostColors.of(context).text);
        },
      );
    }

    testWidgets(
      'GivenALibrary_WhenTheBarIsDrawn_ThenItCarriesNoTitleAndTheHeaderCarriesTheName',
      (tester) async {
        await tester.pumpShell();
        await tester.openLibrary(shelf);

        expect(inBar(find.text(shelf.name)), findsNothing);
        expect(
          find.descendant(
            of: find.byType(LibraryHeader),
            matching: find.text(shelf.name),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ShellContentArea),
            matching: find.text(shelf.name),
          ),
          findsOneWidget,
        );
      },
    );

    for (final width in const [1024.0, 1280.0, 1700.0]) {
      testWidgets(
        'GivenTheBar_WhenDrawnAtEachTier_ThenTheFieldAndTheMenusAreAtItsEndInThatOrder'
        ' (${width.toInt()})',
        (tester) async {
          await tester.pumpShell(surfaceSize: Size(width, 800));
          final l10n = localizations(tester);

          final bar = tester.getRect(find.byType(ShellMenuBar));
          final title = tester.getRect(inBar(find.text(l10n.destinationHome)));
          final field = tester.getRect(find.byType(CatalogSearchField));
          final library = tester.getRect(find.byType(LibraryMenu));
          final settings = tester.getRect(find.byType(SettingsMenu));
          expect(title.left, bar.left + insetAt(width));
          expect(title.right, lessThanOrEqualTo(field.left));
          expect(field.right, lessThanOrEqualTo(library.left));
          expect(library.right, lessThanOrEqualTo(settings.left));
          expect(settings.right, closeTo(bar.right - insetAt(width), 0.5));

          // The menus keep one place whatever the title and the field.
          for (final destination in [
            const BookmarksDestination(),
            LibraryDestination(shelf.uuid),
          ]) {
            if (destination is LibraryDestination) {
              await tester.openLibrary(shelf);
            } else {
              await tester.goTo(destination);
            }
            expect(
              tester.getRect(find.byType(SettingsMenu)).right,
              settings.right,
              reason: '$destination',
            );
            expect(
              tester.getRect(find.byType(LibraryMenu)).left,
              library.left,
              reason: '$destination',
            );
          }
        },
      );
    }

    testWidgets(
      'GivenTheBar_WhenMeasuredAtEachTier_ThenItIsOneRowOfTheSameHeightAtMost64',
      (tester) async {
        final heights = <double>[];
        for (final width in const [1024.0, 1280.0, 1700.0]) {
          await tester.pumpShell(surfaceSize: Size(width, 800));
          final l10n = localizations(tester);

          final bar = tester.getRect(find.byType(ShellMenuBar));
          heights.add(bar.height);
          final row = [
            tester.getRect(inBar(find.text(l10n.destinationHome))),
            tester.getRect(find.byType(CatalogSearchField)),
            tester.getRect(find.byType(LibraryMenu)),
            tester.getRect(find.byType(SettingsMenu)),
          ];
          for (final a in row) {
            for (final b in row) {
              expect(a.top, lessThan(b.bottom), reason: 'one row at $width');
            }
          }
        }

        debugPrint('the bar\'s height at 1024, 1280 and 1700: $heights');
        expect(heights.toSet(), hasLength(1));
        expect(heights.first, lessThanOrEqualTo(64));
        expect(
          heights.first,
          greaterThanOrEqualTo(BifrostSizes.control + 2 * BifrostSpace.s8),
        );
      },
    );

    testWidgets(
      'GivenALongTitleAtTheMinimumWindow_WhenASearchIsShown_ThenTheTitleIsCutAndNothingOverflows',
      (tester) async {
        const long = Library(
          uuid: 'lib-long',
          name:
              'Scanned letters, postcards and family papers from the '
              'nineteen-seventies and the decades either side of them',
          rootPath: '/papers',
        );
        await tester.pumpShell(
          surfaceSize: Breakpoint.minimumWindowSize,
          extraOverrides: [
            libraryGatewayProvider.overrideWithValue(
              FakeLibraryGateway(libraries: const [long]),
            ),
          ],
        );
        await tester.openLibrary(long);
        await tester.enterText(find.byType(CatalogSearchField), 'any');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final title = inBar(find.text(long.name));
        expect(title, findsOneWidget);
        final text = tester.widget<Text>(title);
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
        expect(
          tester
              .renderObject<RenderParagraph>(
                find.descendant(of: title, matching: find.byType(RichText)),
              )
              .didExceedMaxLines,
          isTrue,
        );
        expect(
          tester.getRect(title).right,
          lessThanOrEqualTo(
            tester.getRect(find.byType(CatalogSearchField)).left,
          ),
        );
      },
    );

    for (final (name, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      testWidgets(
        'GivenTextAt${name}ItsSize_WhenTheBarIsDrawnAtTheMinimumWindow_ThenItGrowsAndNothingOverflows',
        (tester) async {
          await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);
          final plain = tester.getSize(find.byType(ShellMenuBar)).height;

          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(find.byType(ShellMenuBar)).height,
            greaterThan(plain),
          );
          final l10n = localizations(tester);
          final bar = tester.getRect(find.byType(ShellMenuBar));
          for (final part in [
            inBar(find.text(l10n.destinationHome)),
            find.byType(CatalogSearchField),
            find.byType(LibraryMenu),
            find.byType(SettingsMenu),
          ]) {
            final rect = tester.getRect(part);
            expect(rect.top, greaterThanOrEqualTo(bar.top));
            expect(rect.bottom, lessThanOrEqualTo(bar.bottom));
          }
        },
      );
    }
  });
}
