import 'dart:async';

import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/editing/presentation/text_editor_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/viewers/domain/page_content.dart';
import 'package:alexandria_ui/features/viewers/presentation/page_viewer_screen.dart';
import 'package:alexandria_ui/features/viewers/presentation/viewer_failure_view.dart';
import 'package:alexandria_ui/features/viewers/presentation/viewer_notice.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_page_gateway.dart';
import '../../../support/fake_text_content_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';
import '../../../support/viewer_checks.dart';

/// Reading a saved page, or a Markdown file rendered (UC-25, FR-VW-05,
/// FR-VW-06, FR-VW-07).
void main() {
  const uuid = 'p1a2b3c4-5d6e-4f70-8912-a3b4c5d6e7f8';

  /// Opens a library folder holding one file of [type], and opens it.
  Future<({ProviderContainer container, FakePageGateway pages})> open(
    WidgetTester tester, {
    PageOutcome? outcome,
    bool engine = false,
    FileType type = FileType.html,
    String name = 'Article.html',
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(1440, 1000),
    FakePageGateway? gateway,
    bool openIt = true,
    bool settle = true,
  }) async {
    final file = aFile(
      uuid: uuid,
      name: name,
      path: '/home/owner/pages/$name',
      type: type,
    );
    final catalog = FakeCatalogGateway(
      listings: {
        type: loadedDetails([file]),
      },
    );
    catalog.details[uuid] = FileDetailsOutcome.read(
      details: FileDetails(file: file, metadata: const {}),
    );

    final pages = gateway ?? FakePageGateway(outcome: outcome);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        pageGatewayProvider.overrideWithValue(pages),
        textContentGatewayProvider.overrideWithValue(FakeTextContentGateway()),
        // Off for every case but the one about the engine itself: see
        // `pageEngineEnabledProvider` and `pumpShell`.
        pageEngineEnabledProvider.overrideWithValue(engine),
      ],
    );

    await tester.openFolderHolding(type);
    // The row opens the file itself now, so a test that wants it open taps
    // the row, and one that wants the details taps the button beside it —
    // where the Open action still is, for a file that cannot just be opened.
    if (openIt) {
      await tester.tap(find.text(name).first);
      if (engine) {
        // Never settled with the engine switched on: the page waits behind a
        // spinner while Chromium starts, and a spinner never idles. Pumped
        // past the startup budget instead, which is what an owner on a
        // machine without a working engine actually waits out.
        await tester.pump();
        await tester.pump(const Duration(seconds: 11));
        await tester.pump();
      } else if (settle) {
        await tester.pumpAndSettle();
      } else {
        // A viewer still opening shows a spinner, which never settles.
        await tester.pump();
      }
    } else {
      await openDetailsOf(tester, name);
    }

    return (container: container, pages: pages);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  group('the main flow', () {
    testWidgets('GivenASavedPage_WhenItsDetailsOpen_ThenReadingIsOffered', (
      tester,
    ) async {
      await open(tester, openIt: false);

      expect(find.text(messages(tester).viewerOpen), findsOneWidget);
    });

    // Step 2: the bytes are read when the page is opened.
    testWidgets('GivenASavedPage_WhenItIsOpened_ThenItsPathIsRead', (
      tester,
    ) async {
      final opened = await open(tester);

      expect(opened.pages.paths, ['/home/owner/pages/Article.html']);
    });

    // Step 3: rendered as widgets.
    testWidgets('GivenASavedPage_WhenItIsOpened_ThenItsContentIsRendered', (
      tester,
    ) async {
      await open(tester);

      expect(
        find.textContaining('A saved article.', findRichText: true),
        findsOneWidget,
      );
    });

    // FR-VW-06: a Markdown file is rendered rather than edited.
    testWidgets('GivenAMarkdownFile_WhenItIsOpened_ThenItIsRendered', (
      tester,
    ) async {
      await open(
        tester,
        type: FileType.text,
        name: 'Notes.md',
        outcome: FakePageGateway.markdown,
      );

      expect(
        find.textContaining('Rendered heading', findRichText: true),
        findsOneWidget,
      );
    });

    // Step 4: a Markdown file may be switched into the editor.
    testWidgets('GivenAMarkdownFile_WhenItIsRead_ThenTheEditorIsOffered', (
      tester,
    ) async {
      await open(
        tester,
        type: FileType.text,
        name: 'Notes.md',
        outcome: FakePageGateway.markdown,
      );

      expect(find.text(messages(tester).editorOpen), findsWidgets);
    });

    testWidgets('GivenTheOffer_WhenItIsTaken_ThenTheEditorOpens', (
      tester,
    ) async {
      await open(
        tester,
        type: FileType.text,
        name: 'Notes.md',
        outcome: FakePageGateway.markdown,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(PageViewerScreen),
          matching: find.text(messages(tester).editorOpen),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextEditorScreen), findsOneWidget);
      expect(find.byType(PageViewerScreen), findsNothing);
    });

    // An HTML page is not something this application edits (BR-06).
    testWidgets('GivenAnHtmlPage_WhenItIsRead_ThenTheEditorIsNotOffered', (
      tester,
    ) async {
      await open(tester);

      expect(
        find.descendant(
          of: find.byType(PageViewerScreen),
          matching: find.text(messages(tester).editorOpen),
        ),
        findsNothing,
      );
    });

    testWidgets('GivenAnOpenPage_WhenItIsClosed_ThenNothingIsRetained', (
      tester,
    ) async {
      final opened = await open(tester);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(PageViewerScreen), findsNothing);
      expect(
        opened.container.read(pageViewerControllerProvider).content,
        isNull,
      );
    });
  });

  // AF-01: the file is absent from disk.
  group('a page that is not there', () {
    testWidgets('GivenTheFileIsGone_WhenItIsOpened_ThenItIsReportedAsMissing', (
      tester,
    ) async {
      await open(tester, outcome: FakePageGateway.missing);

      expect(find.text(messages(tester).viewerFileMissing), findsOneWidget);
      expect(find.text(messages(tester).detailsRescan), findsOneWidget);
    });
  });

  // AF-02: the page references assets that are absent.
  group('assets the page could not load', () {
    testWidgets('GivenMissingAssets_WhenThePageIsRead_ThenTheyAreNamed', (
      tester,
    ) async {
      await open(
        tester,
        outcome: const PageRead(
          content: PageContent(
            html: '<p>A saved article.</p>',
            missingAssets: ['photo.png', 'site.css'],
          ),
        ),
      );

      expect(
        find.text(messages(tester).pageMissingAssets('photo.png, site.css')),
        findsOneWidget,
      );
    });

    // The page renders without them.
    testWidgets('GivenMissingAssets_WhenThePageIsRead_ThenItStillRenders', (
      tester,
    ) async {
      await open(
        tester,
        outcome: const PageRead(
          content: PageContent(
            html: '<p>A saved article.</p>',
            missingAssets: ['photo.png'],
          ),
        ),
      );

      expect(
        find.textContaining('A saved article.', findRichText: true),
        findsOneWidget,
      );
    });
  });

  // AF-03: the page contains script.
  group('script in the page', () {
    testWidgets('GivenAPageWithScript_WhenItIsRead_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await open(
        tester,
        outcome: const PageRead(
          content: PageContent(
            html: '<p>A saved article.</p>',
            hasScript: true,
          ),
        ),
      );

      expect(find.text(messages(tester).pageScriptsNotRun), findsOneWidget);
    });

    testWidgets('GivenAPageWithoutScript_WhenItIsRead_ThenNothingIsSaid', (
      tester,
    ) async {
      await open(tester);

      expect(find.text(messages(tester).pageScriptsNotRun), findsNothing);
    });
  });

  // AF-04: the markup is malformed.
  group('markup that does not parse', () {
    testWidgets('GivenMalformedMarkup_WhenItIsRead_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await open(
        tester,
        outcome: const PageRead(
          content: PageContent(
            html: '<p>A saved article.</p>',
            isMalformed: true,
          ),
        ),
      );

      expect(find.text(messages(tester).pageMalformed), findsOneWidget);
    });

    // What could be parsed is still drawn.
    testWidgets('GivenMalformedMarkup_WhenItIsRead_ThenWhatItCanIsRendered', (
      tester,
    ) async {
      await open(
        tester,
        outcome: const PageRead(
          content: PageContent(
            html: '<p>A saved article.</p>',
            isMalformed: true,
          ),
        ),
      );

      expect(
        find.textContaining('A saved article.', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group('the browser engine (AF-07)', () {
    testWidgets(
      'GivenTheEngineWillNotStart_WhenAPageOpens_ThenItIsStillDrawn',
      (tester) async {
        // There is no Chromium in a test binding, so switching the engine on
        // here is the real thing an owner meets on a machine where it cannot
        // start: the plugin channel answers nothing, and the viewer draws the
        // markup itself rather than showing an empty frame over a file that is
        // sitting right there.
        await open(
          tester,
          engine: true,
          outcome: const PageRead(
            content: PageContent(html: '<p>A saved article.</p>'),
          ),
        );

        expect(
          find.textContaining('A saved article.', findRichText: true),
          findsOneWidget,
        );
        // Not the sandbox: nothing here says it was, so nothing blames it.
        expect(
          find.text(messages(tester).pageEngineSandboxUnavailable),
          findsNothing,
        );
      },
    );

    testWidgets(
      'GivenNoChromiumSandbox_WhenAPageOpens_ThenItIsDrawnAndTheOwnerIsToldWhy',
      (tester) async {
        // The plugin refuses to start Chromium without its sandbox (NFR-12)
        // and says so with its own code. The page is still drawn, and the
        // owner learns why it is drawn without its engine — on every page,
        // until the machine has a sandbox to offer.
        const channel = MethodChannel('webview_cef');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async => call.method == 'init'
              ? throw PlatformException(
                  code: 'sandbox-unavailable',
                  message: "Chromium's sandbox does not run as root",
                )
              : null,
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );

        await open(
          tester,
          engine: true,
          outcome: const PageRead(
            content: PageContent(html: '<p>A saved article.</p>'),
          ),
        );

        expect(
          find.textContaining('A saved article.', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text(messages(tester).pageEngineSandboxUnavailable),
          findsOneWidget,
        );
      },
    );
  });

  group("the page's own look (main flow step 3)", () {
    testWidgets('GivenStyledMarkup_WhenItIsShown_ThenTheStylingIsDrawn', (
      tester,
    ) async {
      // The gateway folds a page's stylesheets onto its elements
      // (`page_styles.dart`); this is the other half of that — the renderer
      // reading them. Asserted on the painted text rather than on the markup,
      // because an attribute nobody draws is not styling.
      await open(
        tester,
        outcome: const PageRead(
          content: PageContent(
            html: '<p style="color: #ff0000; font-style: italic">Words</p>',
          ),
        ),
      );

      final text = tester.widget<RichText>(
        find
            .descendant(
              of: find.byType(PageViewerScreen),
              matching: find.byType(RichText),
            )
            .first,
      );
      expect(text.text.style?.color, const Color(0xFFFF0000));
      expect(text.text.style?.fontStyle, FontStyle.italic);
    });

    testWidgets('GivenAnEmbeddedFrame_WhenThePageIsShown_ThenItDoesNotFail', (
      tester,
    ) async {
      // An `<iframe>` used to be given a web view, and `webview_flutter` has
      // no Linux or Windows implementation: building one raised
      // `LateInitializationError` and left an error box in the middle of the
      // article. A saved page with an embedded video or map is ordinary, so
      // this is ordinary too — the frame becomes a link to where it pointed.
      await open(
        tester,
        outcome: const PageRead(
          content: PageContent(
            html:
                '<p>Before</p>'
                '<iframe src="https://example.com/embed" width="560" '
                'height="315"></iframe>'
                '<p>After</p>',
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
      expect(
        find.textContaining('After', findRichText: true),
        findsOneWidget,
        reason: 'the rest of the page draws around the embed',
      );
      expect(
        find.textContaining('example.com/embed', findRichText: true),
        findsOneWidget,
        reason: 'the frame is shown as where it pointed',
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
            Theme.of(tester.element(find.byType(PageViewerScreen))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheViewerOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await open(
            tester,
            locale: locale,
            outcome: const PageRead(
              content: PageContent(
                html: '<p>A saved article.</p>',
                hasScript: true,
                isMalformed: true,
                missingAssets: ['photo.png'],
              ),
            ),
          );

          expect(
            find.textContaining(RegExp('page[A-Z]'), findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    /// Makes the page engine refuse to start for want of Chromium's sandbox,
    /// as the plugin says it on such a machine.
    void refuseTheSandbox(WidgetTester tester) {
      const channel = MethodChannel('webview_cef');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'init'
            ? throw PlatformException(
                code: 'sandbox-unavailable',
                message: "Chromium's sandbox does not run as root",
              )
            : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
    }

    /// Every notice at once: the sandbox's, the script's, the markup's and
    /// the missing picture's.
    const everything = PageRead(
      content: PageContent(
        html: '<p>A saved article.</p>',
        hasScript: true,
        isMalformed: true,
        missingAssets: ['photo.png'],
      ),
    );

    // Decision 21.
    testWidgets('GivenThePageViewer_WhenOpened'
        '_ThenItsBarIsMaterialsHeightWithTheFilesNameAndItsCloseButton', (
      tester,
    ) async {
      await open(tester);

      tester.expectACompactViewerBar(
        PageViewerScreen,
        title: 'Article.html',
        closeTooltip: messages(tester).viewerClose,
      );
    });

    testWidgets('GivenAMarkdownFile_WhenOpened'
        '_ThenItsBarIsMaterialsHeightAndStillCarriesTheEditAction', (
      tester,
    ) async {
      await open(
        tester,
        type: FileType.text,
        name: 'Notes.md',
        outcome: FakePageGateway.markdown,
      );

      tester.expectACompactViewerBar(
        PageViewerScreen,
        title: 'Notes.md',
        closeTooltip: messages(tester).viewerClose,
      );
      expect(
        find.descendant(
          of: tester.inPage(PageViewerScreen, find.byType(AppBar)),
          matching: find.widgetWithText(
            TextButton,
            messages(tester).editorOpen,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'GivenEachOfThePageViewersFourNotices_WhenDrawn_ThenItIsAnIconBesideItsWords',
      (tester) async {
        refuseTheSandbox(tester);
        await open(tester, engine: true, outcome: everything);

        final theme = Theme.of(tester.element(find.byType(PageViewerScreen)));
        final colours = BifrostColors.of(
          tester.element(find.byType(PageViewerScreen)),
        );
        final l10n = messages(tester);
        for (final (message, icon, colour) in [
          (
            l10n.pageEngineSandboxUnavailable,
            Icons.shield_outlined,
            colours.info,
          ),
          (l10n.pageScriptsNotRun, Icons.code_off_outlined, colours.info),
          (l10n.pageMalformed, Icons.warning_amber_outlined, colours.warning),
          (
            l10n.pageMissingAssets('photo.png'),
            Icons.image_not_supported_outlined,
            colours.warning,
          ),
        ]) {
          final line = tester.inPage(
            PageViewerScreen,
            find.widgetWithText(IconBesideText, message),
          );
          expect(line, findsOneWidget, reason: message);
          expect(
            find.ancestor(of: line, matching: find.byType(ViewerNotice)),
            findsOneWidget,
            reason: "the viewers' shared notice: $message",
          );
          final drawn = tester.widget<IconBesideText>(line);
          expect(drawn.icon, icon, reason: message);
          expect(drawn.colour, colour, reason: message);
          expect(
            tester.wordsColourOf(
              find.descendant(of: line, matching: find.text(message)),
            ),
            theme.colorScheme.onSecondaryContainer,
            reason: message,
          );
          expect(
            tester.surfaceAround(line),
            theme.colorScheme.secondaryContainer,
            reason: 'the strip keeps its container: $message',
          );
        }
      },
    );

    testWidgets(
      'GivenASavedPage_WhenTheMarkupRendererDrawsIt_ThenItsColumnIs800Wide',
      (tester) async {
        await open(tester);

        final column = tester.getRect(
          tester.inPage(PageViewerScreen, find.byType(HtmlWidget)),
        );
        expect(column.width, 800);
        expect(column.center.dx, 1440 / 2);
      },
    );

    testWidgets(
      'GivenAPageStillOpening_WhenTheViewerIsShown_ThenItIsTheSharedLoadingState',
      (tester) async {
        final pending = _PendingPages();
        await open(tester, gateway: pending, settle: false);

        expect(
          tester.inPage(PageViewerScreen, find.byType(ShellLoadingView)),
          findsOneWidget,
        );

        pending.answer.complete(FakePageGateway.missing);
        await tester.pumpAndSettle();
        expect(
          tester.inPage(PageViewerScreen, find.byType(ViewerFailureView)),
          findsOneWidget,
        );
      },
    );

    // Review Focus 5, as it was before: nothing in the page takes the focus
    // when it opens, so Escape reaches the route.
    testWidgets('GivenThePageViewerOpen_WhenEscapeIsPressed_ThenItCloses', (
      tester,
    ) async {
      await open(tester);

      await tester.expectLeftBy(
        PageViewerScreen,
        escape: true,
        closeTooltip: messages(tester).viewerClose,
      );
    });

    // The plan's global constraint: every bar at 1.5× and at 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, engine, type, name, outcome) in [
        ('WithEveryNotice', true, FileType.html, 'Article.html', everything),
        (
          'OnAMarkdownFile',
          false,
          FileType.text,
          'Notes.md',
          FakePageGateway.markdown,
        ),
        (
          'AndItFailed',
          false,
          FileType.html,
          'Article.html',
          FakePageGateway.missing,
        ),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenThePageViewerIsOpen${state}_ThenNothingOverflows', (
          tester,
        ) async {
          scaleTheText(tester, scale);
          if (engine) refuseTheSandbox(tester);
          await open(
            tester,
            size: const Size(1024, 640),
            engine: engine,
            type: type,
            name: name,
            outcome: outcome,
          );

          expect(tester.takeException(), isNull);
          expect(find.byType(PageViewerScreen), findsOneWidget);
        });
      }
    }
  });
}

/// A gateway whose answer waits for the test to give it.
class _PendingPages extends FakePageGateway {
  /// What [read] answers, once the test completes it.
  final Completer<PageOutcome> answer = Completer<PageOutcome>();

  @override
  Future<PageOutcome> read(String path, {required bool isMarkdown}) {
    paths.add(path);
    asMarkdown.add(isMarkdown);
    return answer.future;
  }
}
