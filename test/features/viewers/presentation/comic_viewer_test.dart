import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/playback_colors.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/viewers/application/comic_viewer_controller.dart';
import 'package:alexandria_ui/features/viewers/domain/file_viewer.dart';
import 'package:alexandria_ui/features/viewers/presentation/comic_viewer_screen.dart';
import 'package:alexandria_ui/features/viewers/presentation/viewer_failure_view.dart';
import 'package:alexandria_ui/features/viewers/presentation/viewer_notice.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_comic_gateway.dart';
import '../../../support/fake_document_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';
import '../../../support/viewer_checks.dart';

/// Reading a comic book (UC-23, FR-VW-03, FR-VW-07, FR-VW-08).
void main() {
  const uuid = 'c1b2a390-4d5e-4f60-8a71-9b2c3d4e5f60';

  /// Opens a library folder holding the comic, and opens it.
  Future<
    ({
      ProviderContainer container,
      FakeComicGateway comics,
      FakeReadingPositionStore positions,
    })
  >
  open(
    WidgetTester tester, {
    FakeComicGateway? comics,
    FakeReadingPositionStore? positions,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(1440, 1000),
    bool openIt = true,
  }) async {
    final file = aFile(
      uuid: uuid,
      name: 'Watchmen 01.cbz',
      path: '/home/owner/comics/Watchmen 01.cbz',
      type: FileType.comic,
    );
    final catalog = FakeCatalogGateway(
      listings: {
        FileType.comic: loadedDetails([file]),
      },
    );
    catalog.details[uuid] = FileDetailsOutcome.read(
      details: FileDetails(file: file, metadata: const {}),
    );

    final archive = comics ?? FakeComicGateway();
    final store = positions ?? FakeReadingPositionStore();

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        comicGatewayProvider.overrideWithValue(archive),
        readingPositionsProvider.overrideWithValue(store),
      ],
    );

    await tester.openFolderHolding(FileType.comic);
    // The row opens the file itself now, so a test that wants it open taps
    // the row, and one that wants the details taps the button beside it —
    // where the Open action still is, for a file that cannot just be opened.
    if (openIt) {
      await tester.tap(find.text('Watchmen 01.cbz').first);
      await tester.pumpAndSettle();
    } else {
      await openDetailsOf(tester, 'Watchmen 01.cbz');
    }

    return (container: container, comics: archive, positions: store);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  group('the main flow', () {
    testWidgets('GivenAComic_WhenItsDetailsOpen_ThenReadingIsOffered', (
      tester,
    ) async {
      await open(tester, openIt: false);

      expect(find.text(messages(tester).viewerOpen), findsOneWidget);
    });

    // Step 2: pages come from the archive without it being extracted, which
    // is the core's own call rather than a temporary directory here.
    testWidgets('GivenAComic_WhenItIsOpened_ThenItsFirstPageIsRead', (
      tester,
    ) async {
      final opened = await open(tester);

      expect(opened.comics.requested, [1]);
      expect(find.byType(Image), findsWidgets);
    });

    // Step 3.
    testWidgets('GivenAPage_WhenTheOwnerTurnsIt_ThenTheNextPageIsRead', (
      tester,
    ) async {
      final opened = await open(tester);

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(opened.comics.requested, [1, 2]);
      expect(find.text(messages(tester).comicPageOf(2, 3)), findsOneWidget);
    });

    testWidgets('GivenTheFirstPage_WhenItIsShown_ThenTurningBackIsNotOffered', (
      tester,
    ) async {
      await open(tester);

      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_left),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('GivenTheLastPage_WhenItIsShown_ThenTurningOnIsNotOffered', (
      tester,
    ) async {
      final opened = await open(tester, comics: FakeComicGateway(pageCount: 1));

      expect(opened.comics.requested, [1]);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_right),
            )
            .onPressed,
        isNull,
      );
    });

    // FR-VW-03's fit controls.
    testWidgets('GivenTheFitIsChanged_WhenItIs_ThenThePageFollows', (
      tester,
    ) async {
      final opened = await open(tester);

      await tester.tap(find.byIcon(Icons.width_normal_outlined));
      await tester.pumpAndSettle();

      expect(
        opened.container.read(comicViewerControllerProvider).fit,
        ComicFit.width,
      );
    });

    // Step 4: the page position is remembered.
    testWidgets('GivenAPageIsRead_WhenItIs_ThenThePositionIsRemembered', (
      tester,
    ) async {
      final opened = await open(tester);

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(opened.positions.recorded.last.uuid, uuid);
      expect(opened.positions.recorded.last.position, 2);
    });

    testWidgets(
      'GivenARememberedPage_WhenTheComicIsOpened_ThenItResumesThere',
      (tester) async {
        final opened = await open(
          tester,
          positions: FakeReadingPositionStore({uuid: 3}),
        );

        expect(opened.comics.requested, [3]);
        expect(find.text(messages(tester).comicPageOf(3, 3)), findsOneWidget);
      },
    );

    // Step 5: nothing was extracted, so nothing is left behind.
    testWidgets('GivenAnOpenComic_WhenItIsClosed_ThenNothingIsRetained', (
      tester,
    ) async {
      final opened = await open(tester);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(ComicViewerScreen), findsNothing);
      expect(
        opened.container.read(comicViewerControllerProvider).bytes,
        isNull,
      );
    });
  });

  // AF-01, AF-02, AF-03: the archive itself.
  group('an archive that cannot be read', () {
    testWidgets('GivenTheFileIsGone_WhenItIsOpened_ThenItIsReportedAsMissing', (
      tester,
    ) async {
      await open(
        tester,
        comics: FakeComicGateway()
          ..archiveFailure = ViewerFailure.missingOnDisk,
      );

      expect(find.text(messages(tester).viewerFileMissing), findsOneWidget);
      expect(find.text(messages(tester).detailsRescan), findsOneWidget);
    });

    testWidgets('GivenACorruptArchive_WhenItIsOpened_ThenItIsReported', (
      tester,
    ) async {
      await open(
        tester,
        comics: FakeComicGateway()..archiveFailure = ViewerFailure.unreadable,
      );

      expect(find.text(messages(tester).viewerUnreadable), findsOneWidget);
    });

    // AF-03: the file is named, so the owner knows which one has a format
    // nothing bundled decodes.
    testWidgets('GivenAnUnsupportedFormat_WhenItIsOpened_ThenTheFileIsNamed', (
      tester,
    ) async {
      await open(
        tester,
        comics: FakeComicGateway()
          ..archiveFailure = ViewerFailure.unsupportedFormat,
      );

      expect(
        find.text(messages(tester).viewerUnsupportedFormat('Watchmen 01.cbz')),
        findsOneWidget,
      );
    });

    testWidgets('GivenAnUnsupportedFormat_WhenClosed_ThenOtherActionsRemain', (
      tester,
    ) async {
      await open(
        tester,
        comics: FakeComicGateway()
          ..archiveFailure = ViewerFailure.unsupportedFormat,
      );

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      // Back to the folder it was opened from, with the file's other actions
      // a press away on its row.
      expect(find.byType(ComicViewerScreen), findsNothing);

      await openDetailsOf(tester, 'Watchmen 01.cbz');
      expect(find.text(messages(tester).renameOpen), findsOneWidget);
    });
  });

  // AF-04: an individual page cannot be decoded.
  group('a page that will not decode', () {
    testWidgets('GivenABadPage_WhenTheOwnerReachesIt_ThenItIsSteppedOver', (
      tester,
    ) async {
      final comics = FakeComicGateway()..undecodable.add(2);
      final opened = await open(tester, comics: comics);

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(opened.comics.requested, [1, 2, 3]);
      expect(find.text(messages(tester).comicPageOf(3, 3)), findsOneWidget);
    });

    testWidgets('GivenABadPage_WhenItIsSteppedOver_ThenTheGapIsMarked', (
      tester,
    ) async {
      final comics = FakeComicGateway()..undecodable.add(2);
      await open(tester, comics: comics);

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(
        find.text(messages(tester).comicPagesSkipped('2')),
        findsOneWidget,
      );
    });

    // Running out of archive mid-gap: the page on screen has to stay on
    // screen.
    testWidgets(
      'GivenEveryPageAheadIsBad_WhenPagingOn_ThenTheLastGoodOneStays',
      (tester) async {
        // The viewer used to end this run holding the stage open with no image
        // and the number of a page that never decoded — a blank frame with
        // working controls and nothing to say why.
        final comics = FakeComicGateway()..undecodable.addAll([2, 3]);
        final opened = await open(tester, comics: comics);

        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        expect(opened.comics.requested, [1, 2, 3]);
        expect(find.text(messages(tester).comicPageOf(1, 3)), findsOneWidget);
        // The image itself, because the number alone was right in one of the
        // ways this was broken and the frame was still empty.
        expect(find.byType(Image), findsWidgets);
        expect(
          find.text(messages(tester).comicPagesSkipped('2, 3')),
          findsOneWidget,
        );
      },
    );

    // Paging backwards over a gap steps backwards, not forwards.
    testWidgets('GivenABadPage_WhenPagingBack_ThenItStepsBackPastIt', (
      tester,
    ) async {
      final comics = FakeComicGateway()..undecodable.add(2);
      final opened = await open(
        tester,
        comics: comics,
        positions: FakeReadingPositionStore({uuid: 3}),
      );

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      expect(opened.comics.requested, [3, 2, 1]);
      expect(find.text(messages(tester).comicPageOf(1, 3)), findsOneWidget);
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheViewerOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await open(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(ComicViewerScreen))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheViewerOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          final comics = FakeComicGateway()..undecodable.add(2);
          await open(tester, locale: locale, comics: comics);

          await tester.tap(find.byIcon(Icons.chevron_right));
          await tester.pumpAndSettle();

          expect(
            find.textContaining(RegExp('comic[A-Z]'), findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    // Decision 6: the failure view is drawn on the black surround, in both
    // themes, and is read there.
    for (final (name, themeMode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      testWidgets('GivenThe${name}Theme_WhenTheComicViewerFailsToOpen'
          '_ThenItsFailureViewReachesAAOnTheSurround', (tester) async {
        await open(
          tester,
          themeMode: themeMode,
          comics: FakeComicGateway()
            ..archiveFailure = ViewerFailure.missingOnDisk,
        );

        expectAAOnTheSurround(
          tester.measureTheFailureViewOnTheSurround(
            ComicViewerScreen,
            message: messages(tester).viewerFileMissing,
            rescan: messages(tester).detailsRescan,
          ),
        );
        expect(
          tester.groundOf(ComicViewerScreen),
          PlaybackColors.standard.surround,
        );
      });
    }

    // Review Focus 4: the surround is the file's, and black whatever the
    // theme; the bars are the application's, and follow the theme it was
    // told to use rather than the system's.
    for (final (chosen, system) in [
      (ThemeMode.light, Brightness.light),
      (ThemeMode.light, Brightness.dark),
      (ThemeMode.dark, Brightness.light),
      (ThemeMode.dark, Brightness.dark),
    ]) {
      final name = chosen == ThemeMode.dark ? 'Dark' : 'Light';
      final other = system == Brightness.dark ? 'Dark' : 'Light';
      testWidgets(
        'Given${name}ChosenOnA${other}System'
        '_WhenTheComicViewerIsOpen_ThenTheSurroundIsBlackAndTheBarsFollowTheApp',
        (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = system;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final expected = chosen == ThemeMode.dark
              ? Brightness.dark
              : Brightness.light;
          await open(tester, themeMode: chosen);

          expect(
            tester.groundOf(ComicViewerScreen),
            PlaybackColors.standard.surround,
          );
          final bars = [
            tester.surfaceAround(
              tester.inPage(
                ComicViewerScreen,
                find.byTooltip(messages(tester).comicFitPage),
              ),
            ),
            tester.surfaceAround(
              tester.inPage(
                ComicViewerScreen,
                find.byTooltip(messages(tester).comicNextPage),
              ),
            ),
          ];
          for (final bar in bars) {
            expect(ThemeData.estimateBrightnessForColor(bar), expected);
          }
        },
      );
    }

    // The bars under the black surround are one tone, the theme's surface,
    // as the video's controls are; the skipped-pages notice above the page
    // bar keeps its container, and so reads apart from it.
    for (final (name, themeMode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      testWidgets('GivenThe${name}Theme_WhenAComicWithASkippedPageIsRead'
          '_ThenItsPageBarIsTheThemesSurfaceApartFromTheNotice', (
        tester,
      ) async {
        await open(
          tester,
          themeMode: themeMode,
          comics: FakeComicGateway()..undecodable.add(2),
        );
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        final screen = tester.element(find.byType(ComicViewerScreen));
        final bar = tester.surfaceAround(
          tester.inPage(
            ComicViewerScreen,
            find.byTooltip(messages(tester).comicNextPage),
          ),
        );
        expect(bar, BifrostColors.of(screen).surface);
        final notice = tester.surfaceAround(
          tester.inPage(ComicViewerScreen, find.byType(IconBesideText)),
        );
        expect(notice, Theme.of(screen).colorScheme.secondaryContainer);
        expect(notice, isNot(bar));
      });
    }

    testWidgets('GivenTheComicViewerFailsToOpen_WhenDrawn'
        '_ThenItsFailureViewIsTheSharedFailureLayout', (tester) async {
      await open(
        tester,
        comics: FakeComicGateway()
          ..archiveFailure = ViewerFailure.missingOnDisk,
      );

      expect(
        find.descendant(
          of: tester.inPage(ComicViewerScreen, find.byType(ViewerFailureView)),
          matching: find.byType(ShellFailureLayout),
        ),
        findsOneWidget,
      );
    });

    // Decision 21.
    testWidgets('GivenTheComicViewer_WhenOpened'
        '_ThenItsBarIsMaterialsHeightWithTheFilesNameAndItsCloseButton', (
      tester,
    ) async {
      await open(tester);

      tester.expectACompactViewerBar(
        ComicViewerScreen,
        title: 'Watchmen 01.cbz',
        closeTooltip: messages(tester).viewerClose,
      );
      IconButton toggle(String tooltip) => tester.widget<IconButton>(
        find.descendant(
          of: tester.inPage(ComicViewerScreen, find.byType(AppBar)),
          matching: find.byWidgetPredicate(
            (widget) => widget is IconButton && widget.tooltip == tooltip,
          ),
        ),
      );
      expect(toggle(messages(tester).comicFitPage).isSelected, isTrue);
      expect(toggle(messages(tester).comicFitWidth).isSelected, isFalse);

      await tester.tap(find.byIcon(Icons.width_normal_outlined));
      await tester.pumpAndSettle();

      expect(toggle(messages(tester).comicFitPage).isSelected, isFalse);
      expect(toggle(messages(tester).comicFitWidth).isSelected, isTrue);
    });

    testWidgets(
      'GivenASkippedPageInAComic_WhenDrawn_ThenItIsThePageViewersWarningNotice',
      (tester) async {
        await open(tester, comics: FakeComicGateway()..undecodable.add(2));
        await tester.tap(find.byIcon(Icons.chevron_right));
        await tester.pumpAndSettle();

        // A comic with a page skipped is still being read: the line is the
        // page viewer's warning notice, one form for both viewers.
        final screen = tester.element(find.byType(ComicViewerScreen));
        final theme = Theme.of(screen);
        final message = messages(tester).comicPagesSkipped('2');
        final line = tester.inPage(
          ComicViewerScreen,
          find.widgetWithText(IconBesideText, message),
        );
        expect(line, findsOneWidget);
        expect(
          find.ancestor(of: line, matching: find.byType(ViewerNotice)),
          findsOneWidget,
          reason: "the page viewer's notice, shared",
        );
        final drawn = tester.widget<IconBesideText>(line);
        expect(drawn.icon, Icons.broken_image_outlined);
        expect(drawn.colour, BifrostColors.of(screen).warning);
        expect(
          tester.wordsColourOf(
            find.descendant(of: line, matching: find.text(message)),
          ),
          theme.colorScheme.onSecondaryContainer,
        );
        expect(
          tester.surfaceAround(line),
          theme.colorScheme.secondaryContainer,
          reason: "the notice's container",
        );
      },
    );

    // Review Focus 5, as it was before: the page's own focus is outside its
    // Scaffold, so Escape reaches the route.
    testWidgets('GivenTheComicViewerOpen_WhenEscapeIsPressed_ThenItCloses', (
      tester,
    ) async {
      await open(tester);

      await tester.expectLeftBy(
        ComicViewerScreen,
        escape: true,
        closeTooltip: messages(tester).viewerClose,
      );
    });

    // The plan's global constraint: every bar at 1.5× and at 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, comics) in [
        ('WithAPageSkipped', () => FakeComicGateway()..undecodable.add(2)),
        (
          'AndItFailed',
          () =>
              FakeComicGateway()..archiveFailure = ViewerFailure.missingOnDisk,
        ),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenTheComicViewerIsOpen${state}_ThenNothingOverflows', (
          tester,
        ) async {
          scaleTheText(tester, scale);
          final gateway = comics();
          await open(tester, size: const Size(1024, 640), comics: gateway);
          if (gateway.archiveFailure == null) {
            await tester.tap(find.byIcon(Icons.chevron_right));
            await tester.pumpAndSettle();
          }

          expect(tester.takeException(), isNull);
          expect(find.byType(ComicViewerScreen), findsOneWidget);
        });
      }
    }
  });
}
