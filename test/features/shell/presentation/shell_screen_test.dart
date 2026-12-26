import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/startup/core_unavailable_screen.dart';
import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/presentation/catalog_search_view.dart';
import 'package:alexandria_ui/features/catalog/presentation/home_dashboard.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_view.dart';
import 'package:alexandria_ui/features/playback/presentation/player_bar.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/background_activity_strip.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_menu_bar.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_navigation_panel.dart';
import 'package:alexandria_ui/features/lifecycle/presentation/missing_files_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/library_menu.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/app_harness.dart';
import '../../../support/busy_shell.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/fake_media_player.dart';
import '../../../support/in_memory_settings_store.dart';
import '../../../support/shell_harness.dart';

/// The application shell (UC-38, FR-UX-01, FR-UX-02, FR-UX-11).
void main() {
  Finder panel() => find.byType(ShellNavigationPanel);

  /// Pumps the shell at [surfaceSize] over one library, Course.
  Future<ProviderContainer> pumpWithALibrary(
    WidgetTester tester, {
    required Size surfaceSize,
  }) => tester.pumpShell(
    surfaceSize: surfaceSize,
    extraOverrides: [
      libraryGatewayProvider.overrideWithValue(
        FakeLibraryGateway(
          libraries: const [
            Library(uuid: 'lib-1', name: 'Course', rootPath: '/course'),
          ],
        ),
      ),
    ],
  );

  // The three tiers, and the minimum supported window itself.
  const surfaces = <String, Size>{
    'TheMinimumWindow': Size(1024, 640),
    'ACompactWindow': Size(1100, 700),
    'AMediumWindow': Size(1280, 800),
    'AnExpandedWindow': Size(1700, 1000),
    // Wide enough for labels and short: the breakpoints are widths, so this
    // is the shape that catches a panel which clips instead of adapting.
    'AWideButShortWindow': Size(1360, 640),
  };

  /// The floating panel [child] is drawn in: the menu's, the page's or the
  /// footer's.
  Finder panelOf(Finder child) =>
      find.ancestor(of: child, matching: find.byType(BifrostPanel)).first;

  Rect menuPanel(WidgetTester tester) =>
      tester.getRect(panelOf(find.byType(ShellNavigationPanel)));

  Rect pagePanel(WidgetTester tester) =>
      tester.getRect(panelOf(find.byType(ShellContentArea)));

  /// The colour the shell's ground is painted in: its outer scaffold's.
  Color? ground(WidgetTester tester) => tester
      .widget<Scaffold>(
        find
            .descendant(
              of: find.byType(ShellScreen),
              matching: find.byType(Scaffold),
            )
            .first,
      )
      .backgroundColor;

  BifrostColors colorsOf(WidgetTester tester) =>
      BifrostColors.of(tester.element(find.byType(ShellContentArea)));

  /// The shell over [busyShellOverrides], at [surfaceSize], with no re-check
  /// of its own at startup: the footer is empty until the test fills it.
  Future<ProviderContainer> pumpBusy(
    WidgetTester tester, {
    Size surfaceSize = Breakpoint.minimumWindowSize,
    ThemeMode themeMode = ThemeMode.light,
    List<Library> libraries = const [
      Library(uuid: 'lib-1', name: 'Course', rootPath: '/course'),
    ],
  }) => tester.pumpShell(
    surfaceSize: surfaceSize,
    themeMode: themeMode,
    settings: InMemorySettingsStore(
      themeMode: themeMode,
      rechecksAtStartup: false,
    ),
    extraOverrides: [
      ...busyShellOverrides(),
      libraryGatewayProvider.overrideWithValue(
        FakeLibraryGateway(libraries: libraries),
      ),
    ],
  );

  /// Resizes the window to [size], as the window manager would.
  Future<void> resize(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  /// How many lines are painted across the whole top of the strip in the
  /// border colour.
  int linesAtopTheStrip(WidgetTester tester) {
    final border = colorsOf(tester).border;
    final strip = tester.getRect(find.byType(BackgroundActivityStrip));
    final lines = find.descendant(
      of: find.byType(BackgroundActivityStrip),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).border?.top.color == border &&
            (widget.decoration as BoxDecoration).border?.top.width == 1,
      ),
    );

    return lines.evaluate().where((element) {
      final box = element.renderObject! as RenderBox;
      final rect = box.localToGlobal(Offset.zero) & box.size;

      return rect.top == strip.top && rect.width == strip.width;
    }).length;
  }

  group('the floating shell (Decision 1)', () {
    for (final (size, width) in [
      (Breakpoint.minimumWindowSize, 80.0),
      (const Size(1280, 800), 96.0),
      (const Size(1700, 1000), 256.0),
    ]) {
      testWidgets(
        'GivenEachTier_WhenTheShellIsDrawn_ThenTheMenuAndThePageAreTwoPanelsOnTheGround'
        ' (${size.width.toInt()})',
        (tester) async {
          await pumpBusy(tester, surfaceSize: size);

          expect(
            menuPanel(tester),
            Rect.fromLTRB(8, 8, 8 + width, size.height - 8),
          );
          expect(
            pagePanel(tester),
            Rect.fromLTRB(8 + width + 8, 8, size.width - 8, size.height - 8),
          );
          expect(ground(tester), colorsOf(tester).ground);
        },
      );
    }

    testWidgets(
      'GivenASurfaceNarrowerThanTheMinimumWindow_WhenTheShellIsDrawn_ThenItDrawsTheMinimumWindowsLayout',
      (tester) async {
        // The window is never under 1024 px; a test surface that is still
        // draws what the minimum window draws (Decision 15).
        await pumpBusy(tester, surfaceSize: const Size(700, 800));

        expect(tester.takeException(), isNull);
        expect(menuPanel(tester).width, 80);
        expect(pagePanel(tester).left, 8 + 80 + 8);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byTooltip('Home'), findsOneWidget);
      },
    );

    for (final (name, system, chosen, drawn) in [
      ('DarkChosenOnALightSystem', Brightness.light, ThemeMode.dark, 'Dark'),
      ('LightChosenOnADarkSystem', Brightness.dark, ThemeMode.light, 'Light'),
    ]) {
      testWidgets(
        'Given${name}_WhenTheShellIsDrawn_ThenGroundPanelsAndFooterAre$drawn',
        (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = system;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final container = await pumpBusy(tester, themeMode: chosen);
          await tester.playATrack(container);

          final colors =
              (chosen == ThemeMode.dark ? AppTheme.dark : AppTheme.light)
                  .extension<BifrostColors>()!;
          expect(ground(tester), colors.ground);
          for (final child in [
            find.byType(ShellNavigationPanel),
            find.byType(ShellContentArea),
            find.byType(PlayerBar),
          ]) {
            final panel = tester.widget<Material>(
              find
                  .descendant(
                    of: panelOf(child),
                    matching: find.byType(Material),
                  )
                  .first,
            );
            expect(panel.color, colors.background);
          }
        },
      );
    }
  });

  group('the room the page keeps (Decision 3)', () {
    // The content itself, not the stretch under the bar: the gap between
    // the bar and the page is not room the page has.
    for (final (where, inALibrary, content) in [
      ('ALibrary', true, LibraryView),
      ('Home', false, HomeDashboard),
    ]) {
      testWidgets(
        'GivenTheMinimumWindowWithMusicPlayingAndARunGoing_When${where}IsOpen'
        '_ThenTheContentKeepsAtLeast430Pixels',
        (tester) async {
          final container = await pumpBusy(tester);
          await tester.playATrack(container);
          await tester.startARun(container);
          if (inALibrary) await tester.openLibrary(shelf);

          final page = tester.getRect(find.byType(content));
          expect(
            page.top,
            greaterThanOrEqualTo(
              tester.getBottomLeft(find.byType(ShellMenuBar)).dy,
            ),
            reason: 'the content is under the bar',
          );
          final room = page.height;
          debugPrint('the content at 1024 x 640 on $where: $room');
          expect(room, greaterThanOrEqualTo(430));
          expect(tester.takeException(), isNull);

          container.dispose();
        },
      );
    }
  });

  group('the footer (Decisions 5 and 16)', () {
    testWidgets(
      'GivenMusicPlayingAndARunGoing_WhenTheShellIsDrawn_ThenTheFooterIsAThirdPanelAcrossBothWithTheBarAboveTheStrip',
      (tester) async {
        const size = Size(1280, 800);
        final container = await pumpBusy(tester, surfaceSize: size);
        await tester.playATrack(container);
        await tester.startARun(container);

        final footer = panelOf(find.byType(PlayerBar));
        expect(
          find.descendant(
            of: footer,
            matching: find.byType(BackgroundActivityStrip),
          ),
          findsOneWidget,
        );
        final rect = tester.getRect(footer);
        expect(rect.left, menuPanel(tester).left);
        expect(rect.right, pagePanel(tester).right);
        expect(rect.top, pagePanel(tester).bottom + BifrostSizes.panelGap);
        expect(rect.bottom, size.height - BifrostSizes.panelGap);

        final bar = tester.getRect(find.byType(PlayerBar));
        final strip = tester.getRect(find.byType(BackgroundActivityStrip));
        expect(bar.bottom, lessThanOrEqualTo(strip.top));
        expect(strip.height, BackgroundActivityStrip.expandedHeight);
        expect(
          find.descendant(
            of: find.byType(PlayerBar),
            matching: find.byType(Divider),
          ),
          findsNothing,
          reason: 'the footer is a panel of its own: the bar draws no line',
        );
        expect(linesAtopTheStrip(tester), 1);

        container.dispose();
      },
    );

    testWidgets(
      'GivenOnlyARunGoing_WhenTheShellIsDrawn_ThenNoLineIsPaintedAboveTheStrip',
      (tester) async {
        final container = await pumpBusy(tester);
        await tester.startARun(container);

        expect(
          tester.getSize(find.byType(BackgroundActivityStrip)).height,
          BackgroundActivityStrip.expandedHeight,
        );
        expect(linesAtopTheStrip(tester), 0);

        container.dispose();
      },
    );

    testWidgets(
      'GivenNothingPlaying_WhenARunStartsAndEnds_ThenTheStripsStateIsBuiltOnce',
      (tester) async {
        final container = await pumpBusy(tester);
        final strip = tester.state(find.byType(BackgroundActivityStrip));

        await tester.startARun(container);
        expect(tester.state(find.byType(BackgroundActivityStrip)), same(strip));

        await tester.endTheRun(container);
        expect(tester.state(find.byType(BackgroundActivityStrip)), same(strip));
        expect(tester.getSize(find.byType(BackgroundActivityStrip)).height, 0);

        container.dispose();
      },
    );

    // The line above the strip comes and goes with the music: the row under
    // it, and whatever the owner was doing with its controls, stays.
    testWidgets(
      'GivenARunReportedAndTheStopButtonFocused_WhenATrackLoads_ThenTheButtonKeepsItsStateAndFocus',
      (tester) async {
        final container = await pumpBusy(tester);
        await tester.startARun(container);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        final stop = find.descendant(
          of: find.byType(BackgroundActivityStrip),
          matching: find.byTooltip(l10n.activityCancel),
        );
        Finder glyph() =>
            find.descendant(of: stop, matching: find.byType(Icon));

        final button = tester.state(stop);
        final focus = Focus.of(tester.element(glyph()));
        focus.requestFocus();
        await tester.pump();
        expect(focus.hasPrimaryFocus, isTrue);

        await tester.playATrack(container);
        expect(linesAtopTheStrip(tester), 1, reason: 'the line is drawn');
        expect(tester.state(stop), same(button));
        expect(Focus.of(tester.element(glyph())), same(focus));
        expect(focus.hasPrimaryFocus, isTrue);

        container.dispose();
      },
    );
  });

  group('what a resize keeps (Decision 1)', () {
    testWidgets(
      'GivenASearchTermAScrolledMenuASongPlayingAndARunReported_WhenTheWindowCrosses1280And1600_ThenAllFourAreKept',
      (tester) async {
        final container = await pumpBusy(
          tester,
          libraries: [
            for (var n = 1; n <= 40; n++)
              Library(
                uuid: 'lib-$n',
                name: 'Library ${n.toString().padLeft(2, '0')}',
                rootPath: '/library-$n',
              ),
          ],
        );
        await tester.playATrack(container);
        await tester.startARun(container);
        await tester.enterText(find.byType(CatalogSearchField), 'Mare');
        await tester.pumpAndSettle();

        final menu = find
            .descendant(
              of: find.byType(ShellNavigationPanel),
              matching: find.byType(Scrollable),
            )
            .first;
        final scrolled = tester.state<ScrollableState>(menu);
        scrolled.position.jumpTo(200);
        await tester.pumpAndSettle();
        final strip = tester.state(find.byType(BackgroundActivityStrip));

        // The song, and where in it: a minute and 23 seconds of four.
        (container.read(audioPlayerProvider) as FakeMediaPlayer).reportPosition(
          const Duration(seconds: 83),
          duration: const Duration(minutes: 4),
        );
        await tester.pumpAndSettle();
        final seek = find.descendant(
          of: find.byType(PlayerBar),
          matching: find.byType(Slider),
        );
        // The track busy_shell plays has no tags: its title is its name.
        const title = '01 - Maré Alta.flac';
        expect(
          find.descendant(
            of: find.byType(PlayerBar),
            matching: find.text(title),
          ),
          findsOneWidget,
        );
        expect(tester.widget<Slider>(seek).value, 83000);

        for (final size in const [
          Size(1280, 800),
          Size(1700, 1000),
          Breakpoint.minimumWindowSize,
        ]) {
          await resize(tester, size);
          final at = '${size.width.toInt()}';

          expect(
            find.descendant(
              of: find.byType(CatalogSearchField),
              matching: find.text('Mare'),
            ),
            findsOneWidget,
            reason: 'the search term at $at',
          );
          expect(tester.state<ScrollableState>(menu), same(scrolled));
          expect(
            scrolled.position.pixels,
            200,
            reason: 'the menu scrolled at $at',
          );
          expect(
            container.read(audioPlaybackControllerProvider).current?.uuid,
            'track',
            reason: 'the song at $at',
          );
          expect(
            find.descendant(
              of: find.byType(PlayerBar),
              matching: find.text(title),
            ),
            findsOneWidget,
            reason: 'the song\'s title at $at',
          );
          expect(
            tester.widget<Slider>(seek).value,
            83000,
            reason: 'where in the song at $at',
          );
          expect(
            tester.state(find.byType(BackgroundActivityStrip)),
            same(strip),
          );
          expect(
            tester.getSize(find.byType(BackgroundActivityStrip)).height,
            BackgroundActivityStrip.expandedHeight,
            reason: 'the run at $at',
          );
          expect(tester.takeException(), isNull);
        }

        container.dispose();
      },
    );

    testWidgets(
      'GivenTheShell_WhenAFullScreenDialogOpensOverIt_ThenNoKeyIsUsedTwice',
      (tester) async {
        await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);

        await tester.tap(find.byType(LibraryMenu));
        await tester.pumpAndSettle();
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );
        await tester.tap(find.text(l10n.missingFilesOpen));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(MissingFilesScreen), findsOneWidget);
        expect(find.byType(ShellScreen), findsOneWidget);
      },
    );
  });

  group('the library tools the panel reaches (UC-37 main flow step 1)', () {
    /// Opens the bar's Library menu.
    Future<AppLocalizations> openTools(WidgetTester tester) async {
      await tester.tap(find.byType(LibraryMenu));
      await tester.pumpAndSettle();

      return AppLocalizations.of(tester.element(find.byType(ShellScreen)));
    }

    testWidgets(
      'GivenTheShell_WhenTheToolsAreOpened_ThenTheMissingFilesReviewIsOffered',
      (tester) async {
        // UC-37 main flow step 1: "from the Library menu or from an index
        // run's outcome". This is the first of the two.
        await tester.pumpShell();

        final l10n = await openTools(tester);

        expect(find.text(l10n.missingFilesOpen), findsOneWidget);
      },
    );

    testWidgets(
      'GivenTheShell_WhenTheToolsAreOpened_ThenEveryLibraryWideAreaIsOffered',
      (tester) async {
        // The areas that belong to no single library, and so have no entry
        // in the left menu (FR-CT-20) — but must still be reachable from
        // anywhere rather than only from home.
        await tester.pumpShell();

        final l10n = await openTools(tester);

        expect(find.text(l10n.libraryMenuAdd), findsOneWidget);
        expect(find.text(l10n.collectionsOpen), findsOneWidget);
        expect(find.text(l10n.watchlistsOpen), findsOneWidget);
        expect(find.text(l10n.readingListsOpen), findsOneWidget);
        expect(find.text(l10n.deletedItemsOpen), findsOneWidget);
      },
    );

    testWidgets('GivenTheToolsAreOpen_WhenTheReviewIsChosen_ThenItOpens', (
      tester,
    ) async {
      await tester.pumpShell();

      final l10n = await openTools(tester);
      await tester.tap(find.text(l10n.missingFilesOpen));
      await tester.pumpAndSettle();

      expect(find.byType(MissingFilesScreen), findsOneWidget);
    });

    testWidgets(
      'GivenTheMinimumWindow_WhenTheBarIsRead_ThenTheToolsAreStillReachable',
      (tester) async {
        // FR-UX-02: the bar collapses rather than dropping an entry.
        await tester.pumpShell(surfaceSize: const Size(1024, 640));

        expect(find.byType(LibraryMenu), findsOneWidget);
      },
    );
  });

  group('the widest tier (FR-UX-02)', () {
    /// Where [label]'s text sits relative to its entry's icon [icon].
    Offset labelFromIcon(WidgetTester tester, String label, IconData icon) =>
        tester.getCenter(
          find.descendant(of: panel(), matching: find.text(label)),
        ) -
        tester.getCenter(
          find.descendant(of: panel(), matching: find.byIcon(icon)),
        );

    testWidgets(
      'GivenAnExpandedWindow_WhenThePanelIsDrawn_ThenLabelsSitBesideTheIcons',
      (tester) async {
        // The third tier had no behaviour of its own: 1600 looked exactly like
        // 1280. At this width the labels sit beside the icons rather than
        // under them, which is what the extra room buys.
        await pumpWithALibrary(tester, surfaceSize: const Size(1700, 1000));

        final offset = labelFromIcon(
          tester,
          'Bookmarks',
          Icons.bookmark_outline,
        );
        expect(offset.dx, greaterThan(0));
        expect(offset.dy.abs(), lessThan(4));
      },
    );

    testWidgets(
      'GivenAMediumWindow_WhenThePanelIsDrawn_ThenLabelsSitBeneathTheIcons',
      (tester) async {
        await pumpWithALibrary(tester, surfaceSize: const Size(1280, 800));

        final offset = labelFromIcon(
          tester,
          'Bookmarks',
          Icons.bookmark_outline,
        );
        expect(offset.dx.abs(), lessThan(4));
        expect(offset.dy, greaterThan(0));
      },
    );

    testWidgets(
      'GivenAnExpandedWindow_WhenThePanelIsDrawn_ThenEveryLabelIsStillRead',
      (tester) async {
        await pumpWithALibrary(tester, surfaceSize: const Size(1700, 1000));

        for (final label in ['Home', 'Bookmarks', 'Course']) {
          expect(
            find.descendant(of: panel(), matching: find.text(label)),
            findsOneWidget,
            reason: 'no entry is dropped at any tier (FR-UX-02)',
          );
        }
      },
    );
  });

  group('structure', () {
    testWidgets(
      'GivenASignedInOwner_WhenTheShellOpens_ThenItHasAPanelAndAContentArea',
      (tester) async {
        await tester.pumpShell();

        expect(find.byType(ShellNavigationPanel), findsOneWidget);
        expect(find.byType(ShellContentArea), findsOneWidget);
      },
    );

    testWidgets(
      'GivenTheShellOpens_WhenNothingHasBeenPicked_ThenTheDashboardIsShown',
      (tester) async {
        final container = await tester.pumpShell();

        expect(
          container.read(shellControllerProvider),
          const HomeDestination(),
        );
      },
    );

    testWidgets(
      'GivenTheCoreCannotBeLoaded_WhenTheApplicationStarts_ThenTheShellIsNotShown',
      (tester) async {
        // AF-04: the core-unavailable state is presented instead, with its own
        // retry, rather than the application terminating or the shell opening
        // over a core that is not there.
        await tester.pumpFailedStartup();

        expect(find.byType(ShellScreen), findsNothing);
        expect(find.byType(CoreUnavailableScreen), findsOneWidget);
      },
    );
  });

  group('navigation', () {
    testWidgets(
      'GivenTheShell_WhenADestinationIsPickedInThePanel_ThenItsAreaIsShown',
      (tester) async {
        final container = await tester.pumpShell();
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ShellScreen)),
        );

        await tester.tap(
          find.descendant(
            of: panel(),
            matching: find.text(l10n.destinationBookmarks),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          container.read(shellControllerProvider),
          const BookmarksDestination(),
        );
        expect(
          find.descendant(
            of: find.byType(ShellContentArea),
            matching: find.text(l10n.destinationBookmarks),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'GivenEveryEntry_WhenEachIsPicked_ThenEachHeadsTheContentArea',
      (tester) async {
        await pumpWithALibrary(tester, surfaceSize: const Size(1280, 900));

        // Bookmarks first: the shell opens on home, and picking the entry
        // already shown proves nothing.
        for (final label in ['Bookmarks', 'Course', 'Home']) {
          await tester.tap(
            find.descendant(of: panel(), matching: find.text(label)),
          );
          await tester.pumpAndSettle();

          expect(
            find.descendant(
              of: find.byType(ShellContentArea),
              matching: find.text(label),
            ),
            findsOneWidget,
            reason: 'the content area should be headed by $label',
          );
        }
      },
    );

    testWidgets(
      'GivenTheShell_WhenTheOwnerUsesTheKeyboard_ThenADestinationCanBeReached',
      (tester) async {
        // FR-UX-11: the panel is the shell's primary action surface, and it is
        // reachable without a pointer.
        final container = await tester.pumpShell();

        // Tabbed until a destination takes the focus rather than a fixed
        // number of presses: the shell has grown focusable controls since
        // UC-38 — the search field is one — and counting keystrokes would
        // make this test about the tab order rather than about reachability.
        for (var press = 0; press < 15; press++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();

          if (container.read(shellControllerProvider) !=
              const HomeDestination()) {
            break;
          }
        }

        expect(
          container.read(shellControllerProvider),
          isNot(const HomeDestination()),
          reason: 'FR-UX-11: the panel is reachable without a pointer',
        );
      },
    );
  });

  group('breakpoints', () {
    for (final entry in surfaces.entries) {
      testWidgets(
        'Given${entry.key}_WhenTheShellIsLaidOut_ThenNoEntryIsDropped',
        (tester) async {
          await pumpWithALibrary(tester, surfaceSize: entry.value);

          // A label where the tier draws one, its tooltip where it does not.
          final labelled = Breakpoint.of(
            entry.value.width,
          ).showsNavigationLabels;
          for (final label in ['Home', 'Bookmarks', 'Course']) {
            expect(
              labelled
                  ? find.descendant(of: panel(), matching: find.text(label))
                  : find.byTooltip(label),
              findsOneWidget,
              reason: 'FR-UX-02: the panel collapses, it never drops $label',
            );
          }
        },
      );

      testWidgets(
        'Given${entry.key}_WhenTheShellIsLaidOut_ThenNothingIsClipped',
        (tester) async {
          await pumpWithALibrary(tester, surfaceSize: entry.value);

          // An overflowing layout throws during paint, which the tester
          // records; reaching here with nothing recorded is the assertion.
          expect(tester.takeException(), isNull);
          expect(find.byType(ShellContentArea), findsOneWidget);
        },
      );
    }

    testWidgets(
      'GivenTheMinimumWindow_WhenThePanelIsLaidOut_ThenItCollapsesToIcons',
      (tester) async {
        await tester.pumpShell(surfaceSize: Breakpoint.minimumWindowSize);

        expect(
          find.descendant(of: panel(), matching: find.text('Home')),
          findsNothing,
        );
        expect(find.byTooltip('Home'), findsOneWidget);
      },
    );

    testWidgets(
      'GivenAMediumWindow_WhenThePanelIsLaidOut_ThenItsEntriesAreLabelled',
      (tester) async {
        await tester.pumpShell(surfaceSize: const Size(1280, 800));

        expect(
          find.descendant(of: panel(), matching: find.text('Home')),
          findsOneWidget,
        );
        expect(find.byTooltip('Home'), findsNothing);
      },
    );
  });

  group('themes and languages', () {
    for (final (name, mode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      testWidgets(
        'GivenThe${name}Theme_WhenTheShellOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await tester.pumpShell(themeMode: mode);

          final context = tester.element(find.byType(ShellScreen));
          expect(
            Theme.of(context).brightness,
            mode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
          expect(find.byType(ShellNavigationPanel), findsOneWidget);
        },
      );
    }

    for (final (name, locale) in [
      ('English', const Locale('en')),
      ('Portuguese', const Locale('pt', 'BR')),
    ]) {
      testWidgets(
        'Given${name}_WhenTheShellOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await tester.pumpShell(locale: locale);

          final l10n = AppLocalizations.of(
            tester.element(find.byType(ShellScreen)),
          );

          for (final label in [
            l10n.destinationHome,
            l10n.destinationBookmarks,
          ]) {
            expect(label, isNotEmpty);
            expect(label, isNot(contains('destination')));
            expect(
              find.descendant(of: panel(), matching: find.text(label)),
              findsOneWidget,
            );
          }
          // Home and the bookmarks both have content of their own — the
          // dashboard (UC-14) and the bookmark manager (UC-28) — so what this
          // checks is that the one the shell is *not* opened on renders in the
          // owner's language too.
          await tester.tap(
            find.descendant(
              of: panel(),
              matching: find.text(l10n.destinationBookmarks),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text(l10n.bookmarkAdd), findsOneWidget);
        },
      );
    }
  });
}
