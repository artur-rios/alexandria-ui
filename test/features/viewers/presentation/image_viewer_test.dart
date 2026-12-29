import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/playback_colors.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_file.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/viewers/presentation/image_viewer_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';
import '../../../support/viewer_checks.dart';

/// Looking at an image (UC-24, FR-VW-04, FR-VW-07).
void main() {
  final first = aFile(
    uuid: 'img-1',
    name: 'Beach.jpg',
    path: '/home/owner/images/Beach.jpg',
    type: FileType.image,
  );
  final second = aFile(
    uuid: 'img-2',
    name: 'Forest.jpg',
    path: '/home/owner/images/Forest.jpg',
    type: FileType.image,
  );

  /// Opens a library folder holding the images, and opens [file].
  Future<ProviderContainer> open(
    WidgetTester tester, {
    CatalogFile? file,
    List<CatalogFile>? listing,
    Set<String> missing = const {},
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(1440, 1000),
    bool openIt = true,
  }) async {
    final files = listing ?? [first, second];
    final target = file ?? first;

    final catalog = FakeCatalogGateway(
      listings: {FileType.image: loadedDetails(files)},
    );
    for (final entry in files) {
      catalog.details[entry.uuid] = FileDetailsOutcome.read(
        details: FileDetails(file: entry, metadata: const {}),
      );
    }

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        // A file "on disk" is whatever this says it is, so AF-01 is reachable
        // without a disk.
        fileProbeProvider.overrideWithValue((path) => !missing.contains(path)),
      ],
    );

    await tester.openFolderHolding(FileType.image);
    // The row opens the file itself now, so a test that wants it open taps
    // the row, and one that wants the details taps the button beside it —
    // where the Open action still is, for a file that cannot just be opened.
    if (openIt) {
      await tester.tap(find.text(target.name).first);
      await tester.pumpAndSettle();
    } else {
      await openDetailsOf(tester, target.name);
    }

    return container;
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  group('the main flow', () {
    testWidgets('GivenAnImage_WhenItsDetailsOpen_ThenViewingIsOffered', (
      tester,
    ) async {
      await open(tester, openIt: false);

      expect(find.text(messages(tester).viewerOpen), findsOneWidget);
    });

    // Step 3: fitted to the window, zoomable from there (FR-VW-04).
    testWidgets('GivenAnImage_WhenItIsOpened_ThenItIsFittedAndZoomable', (
      tester,
    ) async {
      await open(tester);

      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byType(ImageViewerScreen), findsOneWidget);
    });

    // Step 5: the folder is what "next" means.
    testWidgets('GivenAListing_WhenTheOwnerMovesOn_ThenTheNextImageIsShown', (
      tester,
    ) async {
      final container = await open(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(ImageViewerScreen),
          matching: find.byIcon(Icons.chevron_right),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(imageViewerControllerProvider).current?.uuid,
        'img-2',
      );
      expect(find.text(messages(tester).imageOf(2, 2)), findsOneWidget);
    });

    testWidgets('GivenTheFirstImage_WhenItIsShown_ThenBackIsNotOffered', (
      tester,
    ) async {
      await open(tester);

      expect(
        tester
            .widget<IconButton>(
              find.descendant(
                of: find.byType(ImageViewerScreen),
                matching: find.widgetWithIcon(IconButton, Icons.chevron_left),
              ),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('GivenTheLastImage_WhenItIsShown_ThenOnwardIsNotOffered', (
      tester,
    ) async {
      await open(tester, file: second);

      expect(
        tester
            .widget<IconButton>(
              find.descendant(
                of: find.byType(ImageViewerScreen),
                matching: find.widgetWithIcon(IconButton, Icons.chevron_right),
              ),
            )
            .onPressed,
        isNull,
      );
    });

    // Step 4's "returns to fit".
    testWidgets('GivenAZoomedImage_WhenFitIsPressed_ThenItIsFittedAgain', (
      tester,
    ) async {
      await open(tester);

      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      viewer.transformationController!.value = Matrix4.identity()
        ..scaleByDouble(3, 3, 3, 1);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.fit_screen_outlined));
      await tester.pumpAndSettle();

      expect(viewer.transformationController!.value, Matrix4.identity());
    });

    // A zoom does not follow the owner to the next picture.
    testWidgets('GivenAZoomedImage_WhenTheOwnerMovesOn_ThenTheNextIsFitted', (
      tester,
    ) async {
      await open(tester);

      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      viewer.transformationController!.value = Matrix4.identity()
        ..scaleByDouble(3, 3, 3, 1);
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(ImageViewerScreen),
          matching: find.byIcon(Icons.chevron_right),
        ),
      );
      await tester.pumpAndSettle();

      expect(viewer.transformationController!.value, Matrix4.identity());
    });
  });

  // AF-01: the file is absent from disk.
  group('an image that is not there', () {
    testWidgets('GivenTheFileIsGone_WhenItIsOpened_ThenItIsReportedAsMissing', (
      tester,
    ) async {
      await open(tester, missing: {first.path});

      expect(find.text(messages(tester).viewerFileMissing), findsOneWidget);
      expect(find.text(messages(tester).detailsRescan), findsOneWidget);
    });

    // The folder is still there, so the owner is not stuck on the gap.
    testWidgets('GivenTheFileIsGone_WhenReported_ThenTheOwnerCanMoveOn', (
      tester,
    ) async {
      final container = await open(tester, missing: {first.path});

      await tester.tap(
        find.descendant(
          of: find.byType(ImageViewerScreen),
          matching: find.byIcon(Icons.chevron_right),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(imageViewerControllerProvider).current?.uuid,
        'img-2',
      );
    });

    testWidgets('GivenAPresentFile_WhenItIsOpened_ThenNothingIsReported', (
      tester,
    ) async {
      await open(tester);

      expect(find.text(messages(tester).viewerFileMissing), findsNothing);
    });
  });

  // AF-02: the image cannot be decoded.
  group('an image that will not decode', () {
    testWidgets('GivenADecodeFailure_WhenItIsReported_ThenTheOwnerIsTold', (
      tester,
    ) async {
      final container = await open(tester);

      // The decoder is Flutter's, so the failure is raised the way the widget
      // raises it.
      container
          .read(imageViewerControllerProvider.notifier)
          .reportUndecodable();
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).viewerUnreadable), findsOneWidget);
    });

    // The one answer a viewer with a folder behind it can offer.
    testWidgets('GivenADecodeFailure_WhenItIsReported_ThenTheNextIsOffered', (
      tester,
    ) async {
      final container = await open(tester);

      container
          .read(imageViewerControllerProvider.notifier)
          .reportUndecodable();
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(FilledButton, messages(tester).imageNext),
        findsOneWidget,
      );
    });

    testWidgets('GivenTheOffer_WhenItIsTaken_ThenTheNextImageIsShown', (
      tester,
    ) async {
      final container = await open(tester);

      container
          .read(imageViewerControllerProvider.notifier)
          .reportUndecodable();
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, messages(tester).imageNext),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(imageViewerControllerProvider).current?.uuid,
        'img-2',
      );
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheViewerOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await open(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(ImageViewerScreen))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheViewerOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await open(tester, locale: locale, missing: {first.path});

          expect(
            find.textContaining(RegExp('image[A-Z]'), findRichText: true),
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
      testWidgets('GivenThe${name}Theme_WhenTheImageViewerFailsToOpen'
          '_ThenItsFailureViewReachesAAOnTheSurround', (tester) async {
        await open(tester, themeMode: themeMode, missing: {first.path});

        expectAAOnTheSurround(
          tester.measureTheFailureViewOnTheSurround(
            ImageViewerScreen,
            message: messages(tester).viewerFileMissing,
            rescan: messages(tester).detailsRescan,
          ),
        );
        expect(
          tester.groundOf(ImageViewerScreen),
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
        '_WhenTheImageViewerIsOpen_ThenTheSurroundIsBlackAndTheBarsFollowTheApp',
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
            tester.groundOf(ImageViewerScreen),
            PlaybackColors.standard.surround,
          );
          for (final tooltip in [
            messages(tester).imageFit,
            messages(tester).imageNext,
          ]) {
            final bar = tester.surfaceAround(
              tester.inPage(ImageViewerScreen, find.byTooltip(tooltip)),
            );
            expect(ThemeData.estimateBrightnessForColor(bar), expected);
          }
        },
      );
    }

    // The bars under the black surround are one tone, the theme's surface,
    // as the video's controls are.
    for (final (name, themeMode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      testWidgets('GivenThe${name}Theme_WhenTheImageViewerIsOpen'
          '_ThenItsImageBarIsTheThemesSurface', (tester) async {
        await open(tester, themeMode: themeMode);

        final bar = tester.surfaceAround(
          tester.inPage(
            ImageViewerScreen,
            find.byTooltip(messages(tester).imageNext),
          ),
        );
        expect(
          bar,
          BifrostColors.of(
            tester.element(find.byType(ImageViewerScreen)),
          ).surface,
        );
      });
    }

    // Decision 21.
    testWidgets('GivenTheImageViewer_WhenOpened'
        '_ThenItsBarIsMaterialsHeightWithTheFilesNameAndItsCloseButton', (
      tester,
    ) async {
      await open(tester);

      tester.expectACompactViewerBar(
        ImageViewerScreen,
        title: 'Beach.jpg',
        closeTooltip: messages(tester).viewerClose,
      );
      expect(
        find.descendant(
          of: tester.inPage(ImageViewerScreen, find.byType(AppBar)),
          matching: find.byTooltip(messages(tester).imageFit),
        ),
        findsOneWidget,
      );
    });

    // Review Focus 5, as it was before: the page's own focus is outside its
    // Scaffold, so Escape reaches the route.
    testWidgets('GivenTheImageViewerOpen_WhenEscapeIsPressed_ThenItCloses', (
      tester,
    ) async {
      await open(tester);

      await tester.expectLeftBy(
        ImageViewerScreen,
        escape: true,
        closeTooltip: messages(tester).viewerClose,
      );
    });

    // The plan's global constraint: every bar at 1.5× and at 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, missing, undecodable) in [
        ('', <String>{}, false),
        ('AndTheFileIsGone', {first.path}, false),
        ('AndItWillNotDecode', <String>{}, true),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenTheImageViewerIsOpen${state}_ThenNothingOverflows', (
          tester,
        ) async {
          scaleTheText(tester, scale);
          final container = await open(
            tester,
            size: const Size(1024, 640),
            missing: missing,
          );
          if (undecodable) {
            container
                .read(imageViewerControllerProvider.notifier)
                .reportUndecodable();
            await tester.pumpAndSettle();
            expect(
              find.widgetWithText(FilledButton, messages(tester).imageNext),
              findsOneWidget,
            );
          }

          expect(tester.takeException(), isNull);
          expect(find.byType(ImageViewerScreen), findsOneWidget);
        });
      }
    }
  });
}
