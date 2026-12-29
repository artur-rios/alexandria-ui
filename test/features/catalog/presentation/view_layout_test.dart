import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/settings/settings_store.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/domain/view_layout.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_tiles.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/domain/library_gateway.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_view.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/failing_settings_store.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/in_memory_settings_store.dart';
import '../../../support/shell_harness.dart';

/// Switching the view layout (UC-10, FR-CT-03, FR-CT-04).
void main() {
  /// Opens a library folder with two files in it.
  Future<ProviderContainer> openListing(
    WidgetTester tester, {
    SettingsStore? settings,
    Size surfaceSize = const Size(1440, 900),
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    final container = await tester.pumpShell(
      themeMode: themeMode,
      settings: settings,
      surfaceSize: surfaceSize,
      locale: locale,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(
          FakeCatalogGateway(
            listings: {
              FileType.video: loadedDetails([
                aFile(
                  type: FileType.video,
                  name: 'Interstellar.mp4',
                  path: '/home/owner/videos/Interstellar.mp4',
                ),
                aFile(
                  uuid: 'b',
                  type: FileType.video,
                  name: 'Inception.mp4',
                  path: '/home/owner/videos/Inception.mp4',
                ),
              ]),
            },
          ),
        ),
      ],
    );

    await tester.openFolderHolding(FileType.video);

    return container;
  }

  /// Presses the switcher's segment for [layout].
  Future<void> chooseLayout(WidgetTester tester, ViewLayout layout) async {
    final l10n = AppLocalizations.of(tester.element(find.byType(ShellScreen)));
    final label = switch (layout) {
      ViewLayout.list => l10n.layoutList,
      ViewLayout.detailedList => l10n.layoutDetailedList,
      ViewLayout.grid => l10n.layoutGrid,
    };

    await tester.tap(find.byTooltip(label));
    await tester.pumpAndSettle();
  }

  group('the main flow', () {
    testWidgets('GivenAListing_WhenItOpens_ThenTheThreeLayoutsAreOffered', (
      tester,
    ) async {
      await openListing(tester);

      expect(find.byType(SegmentedButton<ViewLayout>), findsOneWidget);
    });

    testWidgets('GivenTheList_WhenTheGridIsChosen_ThenTilesAreDrawn', (
      tester,
    ) async {
      await openListing(tester);
      expect(find.byType(FileTile), findsNothing);

      await chooseLayout(tester, ViewLayout.grid);

      expect(find.byType(FileTile), findsNWidgets(2));
      expect(find.text('Interstellar.mp4'), findsOneWidget);
    });

    testWidgets('GivenTheList_WhenDetailsAreChosen_ThenEachRowShowsItsPath', (
      tester,
    ) async {
      await openListing(tester);
      expect(find.text('/home/owner/videos/Interstellar.mp4'), findsNothing);

      await chooseLayout(tester, ViewLayout.detailedList);

      expect(find.text('/home/owner/videos/Interstellar.mp4'), findsOneWidget);
    });

    testWidgets('GivenAChosenLayout_WhenItIsChosen_ThenItIsWritten', (
      tester,
    ) async {
      final settings = InMemorySettingsStore();
      await openListing(tester, settings: settings);

      await chooseLayout(tester, ViewLayout.grid);

      expect(settings.entries.values.join(), contains('grid'));
    });
  });

  // One choice for every library rather than one per type, now that files
  // are browsed by library (library navigation design §4).
  group('the choice sticks (FR-CT-04)', () {
    testWidgets('GivenAGridInOneLibrary_WhenAnotherIsOpened_ThenItIsAGridToo', (
      tester,
    ) async {
      final container = await openListing(tester);
      await chooseLayout(tester, ViewLayout.grid);
      const films = Library(uuid: 'lib-films', name: 'Films', rootPath: '/f');
      (container.read(libraryGatewayProvider) as FakeLibraryGateway)
          .reads['lib-films'] = {
        '': LibraryRead.loaded(
          listing: LibraryListing(
            library: films,
            path: '',
            folders: const [],
            files: [LibraryFile(file: aFile(name: 'Up.mp4'))],
          ),
        ),
      };

      await tester.openLibrary(films);

      expect(find.byType(FileTile), findsOneWidget);
    });

    testWidgets('GivenAGridInALibrary_WhenItIsReopened_ThenItIsStillAGrid', (
      tester,
    ) async {
      await openListing(tester);
      await chooseLayout(tester, ViewLayout.grid);

      await tester.goTo(const HomeDestination());
      await tester.openFolderHolding(FileType.video);

      expect(find.byType(FileTile), findsNWidgets(2));
    });
  });

  group('the listing is too narrow (AF-01)', () {
    testWidgets('GivenDetailsAtTheMinimumWindow_WhenDrawn_ThenTheListIsUsed', (
      tester,
    ) async {
      // Also what proves the decision is made on the listing rather than the
      // window: 1024 clears the layout's floor, and the listing inside it —
      // about 820 wide once the panel, the divider, and the padding are taken
      // off — does not.
      await openListing(tester, surfaceSize: Breakpoint.minimumWindowSize);

      await chooseLayout(tester, ViewLayout.detailedList);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.layoutSubstituted), findsOneWidget);
      // The substitution is stated, and the path column is not clipped onto
      // the name — it is simply not drawn.
      expect(find.text('/home/owner/videos/Interstellar.mp4'), findsNothing);
    });

    testWidgets(
      'GivenASubstitutedLayout_WhenTheToolbarIsDrawn_ThenItsNoticeIsMutedWithAnInformationIcon',
      (tester) async {
        await openListing(tester, surfaceSize: Breakpoint.minimumWindowSize);

        await chooseLayout(tester, ViewLayout.detailedList);

        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        final notice = find.widgetWithText(
          IconBesideText,
          l10n.layoutSubstituted,
        );
        expect(notice, findsOneWidget);
        final muted = BifrostColors.of(tester.element(notice)).muted;
        final drawn = tester.widget<IconBesideText>(notice);
        expect(drawn.icon, Icons.info_outline);
        expect(drawn.colour, muted);
        expect(
          tester
              .widget<RichText>(
                find.descendant(
                  of: find.text(l10n.layoutSubstituted),
                  matching: find.byType(RichText),
                ),
              )
              .text
              .style
              ?.color,
          muted,
          reason: 'the words are muted as well as the icon',
        );
      },
    );

    testWidgets('GivenAFittingLayout_WhenDrawn_ThenNoSubstitutionIsClaimed', (
      tester,
    ) async {
      await openListing(tester);

      await chooseLayout(tester, ViewLayout.detailedList);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.layoutSubstituted), findsNothing);
    });
  });

  // Decision 2: in the floating shell the listing is the window less three
  // 8 px gaps, the menu and twice the page inset. The detailed list's floor
  // stays 900, so it is offered from 1028 px (it was from 1029).
  group('the listing in the floating shell (Decision 2)', () {
    testWidgets(
      'GivenAWindow1028Wide_WhenALibraryIsOpen_ThenTheDetailedListIsOffered',
      (tester) async {
        await openListing(tester, surfaceSize: const Size(1028, 800));

        await chooseLayout(tester, ViewLayout.detailedList);

        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        expect(tester.getSize(find.byType(LibraryView)).width, 900);
        expect(find.text(l10n.layoutSubstituted), findsNothing);
        expect(
          find.text('/home/owner/videos/Interstellar.mp4'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'GivenAWindow1027Wide_WhenTheDetailedListIsChosen_ThenItIsSubstituted',
      (tester) async {
        await openListing(tester, surfaceSize: const Size(1027, 800));

        await chooseLayout(tester, ViewLayout.detailedList);

        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        expect(tester.getSize(find.byType(LibraryView)).width, 899);
        expect(find.text(l10n.layoutSubstituted), findsOneWidget);
      },
    );

    for (final (width, listing) in [
      (1024.0, 896.0),
      (1280.0, 1080.0),
      (1600.0, 1240.0),
    ]) {
      testWidgets(
        'GivenEachTier_WhenALibraryIsOpen_ThenTheListingIsTheWindowLess128Then200Then360'
        ' (${width.toInt()})',
        (tester) async {
          await openListing(tester, surfaceSize: Size(width, 900));

          expect(tester.getSize(find.byType(LibraryView)).width, listing);
        },
      );
    }
  });

  group('what the detailed list adds', () {
    testWidgets('GivenTheDetailedList_WhenItFits_ThenThePathIsBesideTheName', (
      tester,
    ) async {
      // FR-CT-03 calls it "list with details": the detail is a second column
      // beside the name, which is what the medium floor exists for.
      await openListing(tester, surfaceSize: const Size(1600, 900));

      await chooseLayout(tester, ViewLayout.detailedList);

      final name = tester.getCenter(find.text('Inception.mp4'));
      final path = tester.getCenter(
        find.text('/home/owner/videos/Inception.mp4'),
      );

      // Beside, not beneath: further right, on the same line.
      expect(path.dx, greaterThan(name.dx));
      expect(path.dy, equals(name.dy));
    });
  });

  group('the store cannot be written (AF-02)', () {
    testWidgets('GivenTheStoreRefuses_WhenALayoutIsChosen_ThenItStillApplies', (
      tester,
    ) async {
      await openListing(tester, settings: FailingSettingsStore());

      await chooseLayout(tester, ViewLayout.grid);

      expect(find.byType(FileTile), findsNWidgets(2));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.libraryViewUnsaved), findsOneWidget);
    });
  });

  for (final (name, locale) in [
    ('English', const Locale('en')),
    ('Portuguese', const Locale('pt', 'BR')),
  ]) {
    testWidgets('Given${name}_WhenTheSwitcherIsShown_ThenItIsLocalized', (
      tester,
    ) async {
      await openListing(tester, locale: locale);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );

      for (final label in [
        l10n.layoutList,
        l10n.layoutDetailedList,
        l10n.layoutGrid,
      ]) {
        expect(label, isNot(startsWith('layout')));
        expect(find.byTooltip(label), findsOneWidget);
      }
    });
  }
  // Testing Specification 7.1: both themes are test surface, not review
  // surface. A screen that only reads correctly in one is a failing screen.
  group('both themes', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${mode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheScreenOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openListing(tester, themeMode: mode);

          expect(
            Theme.of(tester.element(find.byType(ShellScreen).first)).brightness,
            mode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }
  });
}
