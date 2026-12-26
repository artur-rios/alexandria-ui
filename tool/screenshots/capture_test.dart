// Captures the application's screens, in both themes and three window sizes,
// as PNG files:
//
//   flutter test tool/screenshots/capture_test.dart --dart-define=SHOTS=before
//
// On the DevOps Server, through the container wrapper
// (`/home/dev/repositories/.superpowers/pilot/alexandria/in-container.sh`),
// since `flutter test` builds native code against GTK there. The files are
// written to `build/screenshots/<SHOTS>/<state>_<light|dark>_<width>.png`
// (see `capture`). A screen laid out wider than its window is drawn as it
// overflows and listed in `overflows.txt`; anything else a capture throws is
// listed in `exceptions.txt` and fails its test (see
// `screenshot_support.dart`), as does a screen whose window does not show the
// texts its state is known by; a capture that fails leaves no picture. The
// state `playing-and-indexing` also writes `measures.txt`: the heights of the
// shell's bars and content area, and the listing's width, at each size.
//
// The windows are the three the plan compares: 1024 x 640 (the smallest the
// application allows, NFR-07), 1280 x 800 and 1440 x 900 (the first launch).
// Every screen is drawn as Linux, at one pixel per logical pixel, with
// reduced motion, in English.
//
// What the pictures cannot show:
// - Pages drawn by the browser engine (CEF): there is none in a test binding,
//   so `pageEngineEnabledProvider` is false and an HTML page shows the markup
//   renderer's fallback, as an owner whose engine does not start sees it.
// - PDF pages: pdfrx draws them with its native PDFium, and under
//   `flutter test` it draws nothing at all: opening one throws a
//   MissingPluginException (path_provider's getTemporaryDirectory has no
//   implementation in a test binding). No state opens a PDF; the document
//   state is an EPUB chapter, drawn by the HTML renderer.
// - Real video frames: the video surface is an empty box over the black
//   surround, and the engine is the suite's fake player.
// - Fonts the application does not bundle: text is Bifrost's Geist (with
//   JetBrains Mono as its fallback), as the application ships it; the
//   editor's `monospace` is DejaVu Sans Mono from the image until it takes
//   Bifrost's mono; a glyph none of them has is a box (see
//   `loadScreenshotFonts`).
//
// The harness lives outside `test/` on purpose: `ci/unit-suite.sh` reads
// `test/` only, so the suite never runs it, and it asserts nothing about the
// look.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'screens.dart';
import 'screenshot_support.dart';

const List<Size> _sizes = <Size>[
  Size(1024, 640),
  Size(1280, 800),
  Size(1440, 900),
];

const List<(ThemeMode, Brightness)> _themes = <(ThemeMode, Brightness)>[
  (ThemeMode.light, Brightness.light),
  (ThemeMode.dark, Brightness.dark),
];

void main() {
  setUpAll(() async {
    requireRepositoryRoot();
    await loadScreenshotFonts();
    clearRecordedFaults();
    clearMeasures();
  });
  tearDownAll(reportRecordedFaults);

  for (final screen in screens) {
    for (final (mode, brightness) in _themes) {
      for (final size in _sizes) {
        _shoot(screen, mode, brightness, size);
      }
    }
  }
}

/// Draws [screen] in the theme [mode] and window [size], and writes it to the
/// set's folder.
void _shoot(Screen screen, ThemeMode mode, Brightness brightness, Size size) {
  final width = size.width.round();
  final shot = captureName(screen.name, brightness, width);

  testWidgets(shot, (tester) async {
    // flutter_test paints every elevation shadow as a solid black outline;
    // the application draws a soft one. Put back before the framework checks
    // its debug variables.
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The platform says the other brightness, so the theme drawn is the one
    // the stored preference chose and nothing else; except before startup
    // has read the preferences, when the theme is the platform's.
    tester.platformDispatcher.platformBrightnessTestValue =
        screen.platformTheme == (brightness == Brightness.dark)
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    // Reduced motion: the strip's size animation and the dialogs' transitions
    // come to rest at once, so every screen is drawn the same way every run.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    // The application ships for Linux and Windows only; a widget test's
    // default platform is Android.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    discardCapture(screen.name, brightness, width);

    // What the framework reports while the screen is drawn is kept here and
    // sorted below, rather than failing the test at the first overflow.
    final reported = <FlutterErrorDetails>[];
    final faults = <String>[];
    final handler = FlutterError.onError;
    FlutterError.onError = reported.add;

    try {
      await openScreen(tester, screen, mode);
      // Looked for in the window as it is about to be drawn: a text built
      // below the fold, or under a clip, is not in the picture.
      final missing = missingFromWindow(tester, screen);
      for (final text in missing) {
        faults.add('Expected the window to show "$text", and it does not.');
      }
      if (screen.measure case final measure?
          when brightness == Brightness.light) {
        recordMeasures(measure(tester, size));
      }
      if (missing.isEmpty) {
        await capture(tester, screen.name, brightness);
      }
    } on Object catch (error) {
      faults.add(describeFault(error));
    } finally {
      FlutterError.onError = handler;
    }

    // Sorted and described while the tree they name is still there.
    recordOverflows(shot, [
      for (final details in reported)
        if (isOverflow(details)) details,
    ]);
    for (final details in reported) {
      if (!isOverflow(details)) {
        faults.add(describeFault(details.exception, details: details));
      }
    }
    for (final fault in faults) {
      recordException(shot, fault);
    }

    // The tree goes before the test ends, and with it what the screens keep
    // (an open dialog, a player). The container goes in the tear-down the
    // screen registered.
    await tester.pumpWidget(const SizedBox.shrink());

    if (faults.isNotEmpty) {
      // A picture of a capture that failed is not left to be mistaken for
      // the screen: it may have been written before the fault was reported.
      discardCapture(screen.name, brightness, width);
      fail('$shot: ${faults.join('\n')}');
    }
  });
}
