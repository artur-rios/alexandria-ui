import 'dart:async';

import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/viewers/domain/document_gateway.dart';
import 'package:alexandria_ui/features/viewers/domain/viewer_registry.dart';
import 'package:alexandria_ui/features/viewers/presentation/document_viewer_screen.dart';
import 'package:alexandria_ui/features/viewers/presentation/viewer_failure_view.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_document_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';
import '../../../support/viewer_checks.dart';

/// Reading a PDF or an e-book (UC-22, FR-VW-01, FR-VW-02, FR-VW-07, FR-VW-08).
void main() {
  const uuid = 'd3f1a920-6c48-4b7e-9a25-8f4c1e0b7d63';

  FileDetails aBook({bool isDeleted = false}) => FileDetails(
    file: aFile(
      uuid: uuid,
      name: 'Solaris.epub',
      path: '/home/owner/books/Solaris.epub',
      type: FileType.document,
    ),
    metadata: const {},
    isDeleted: isDeleted,
  );

  /// Opens a library folder holding the book, and opens it.
  Future<({ProviderContainer container, FakeDocumentGateway documents})> open(
    WidgetTester tester, {
    DocumentOutcome? outcome,
    FakeReadingPositionStore? positions,
    ViewerRegistry? registry,
    FileType type = FileType.document,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(1440, 1000),
    FakeDocumentGateway? gateway,
    bool openIt = true,
    bool settle = true,
  }) async {
    final details = aBook();
    final catalog = FakeCatalogGateway(
      listings: {
        type: loadedDetails([details.file]),
      },
    );
    catalog.details[uuid] = FileDetailsOutcome.read(details: details);

    final documents = gateway ?? FakeDocumentGateway(outcome: outcome);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        documentGatewayProvider.overrideWithValue(documents),
        readingPositionsProvider.overrideWithValue(
          positions ?? FakeReadingPositionStore(),
        ),
        if (registry != null)
          viewerRegistryProvider.overrideWithValue(registry),
      ],
    );

    await tester.openFolderHolding(type);
    // The row opens the file itself now, so a test that wants it open taps
    // the row, and one that wants the details taps the button beside it —
    // where the Open action still is, for a file that cannot just be opened.
    if (openIt) {
      await tester.tap(find.text('Solaris.epub').first);
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        // A viewer still opening shows a spinner, which never settles.
        await tester.pump();
      }
    } else {
      await openDetailsOf(tester, 'Solaris.epub');
    }

    return (container: container, documents: documents);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  group('the registry', () {
    // FR-VW-01 / main flow step 2.
    testWidgets(
      'GivenARegisteredType_WhenItsDetailsOpen_ThenOpeningIsOffered',
      (tester) async {
        await open(tester, openIt: false);

        expect(find.text(messages(tester).viewerOpen), findsOneWidget);
      },
    );

    // AF-04 / FR-VW-08: the type has no viewer, and every other action stays.
    testWidgets('GivenAnUnregisteredType_WhenItsDetailsOpen_ThenItSaysSo', (
      tester,
    ) async {
      await open(tester, registry: ViewerRegistry.empty, openIt: false);

      expect(find.text(messages(tester).viewerOpen), findsNothing);
      expect(find.text(messages(tester).detailsNoViewer), findsOneWidget);
      // The other actions are still there.
      expect(find.text(messages(tester).renameOpen), findsOneWidget);
    });
  });

  group('the main flow', () {
    // Step 3: the bytes are read when the file is opened, and not before
    // (FR-VW-07).
    testWidgets('GivenADocument_WhenItsDetailsOpen_ThenNothingIsReadYet', (
      tester,
    ) async {
      final opened = await open(tester, openIt: false);

      expect(opened.documents.opened, isEmpty);
    });

    testWidgets('GivenADocument_WhenItIsOpened_ThenItsPathIsRead', (
      tester,
    ) async {
      final opened = await open(tester);

      expect(opened.documents.opened, ['/home/owner/books/Solaris.epub']);
    });

    // Step 4: chapter navigation.
    testWidgets('GivenAnEbook_WhenItIsOpened_ThenItsFirstChapterIsShown', (
      tester,
    ) async {
      await open(tester);

      expect(
        find.textContaining('The first chapter.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text(messages(tester).viewerChapterOf(1, 2)), findsOneWidget);
    });

    testWidgets('GivenAnEbook_WhenTheOwnerMovesOn_ThenTheNextChapterIsShown', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('The second chapter.', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('GivenTheFirstChapter_WhenItIsShown_ThenBackIsNotOffered', (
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

    // Step 5 / FR-VW-02: the position is remembered.
    testWidgets('GivenTheOwnerMovesOn_WhenTheyDo_ThenThePositionIsRemembered', (
      tester,
    ) async {
      final positions = FakeReadingPositionStore();
      await open(tester, positions: positions);

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(positions.recorded, hasLength(1));
      expect(positions.recorded.single.uuid, uuid);
      expect(positions.recorded.single.position, 1);
    });

    testWidgets('GivenARememberedPosition_WhenItIsOpened_ThenItResumesThere', (
      tester,
    ) async {
      await open(tester, positions: FakeReadingPositionStore({uuid: 1}));

      expect(
        find.textContaining('The second chapter.', findRichText: true),
        findsOneWidget,
      );
    });

    // Step 6: nothing is retained (FR-VW-07).
    testWidgets('GivenAnOpenDocument_WhenItIsClosed_ThenNothingIsRetained', (
      tester,
    ) async {
      final opened = await open(tester);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentViewerScreen), findsNothing);
      expect(
        opened.container.read(documentViewerControllerProvider).document,
        isNull,
      );
    });
  });

  // AF-01, AF-02, AF-03.
  group('a document that cannot be presented', () {
    testWidgets('GivenTheFileIsGone_WhenItIsOpened_ThenItIsReportedAsMissing', (
      tester,
    ) async {
      await open(tester, outcome: FakeDocumentGateway.missing);

      expect(find.text(messages(tester).viewerFileMissing), findsOneWidget);
    });

    testWidgets('GivenTheFileIsGone_WhenItIsReported_ThenARescanIsOffered', (
      tester,
    ) async {
      await open(tester, outcome: FakeDocumentGateway.missing);

      expect(find.text(messages(tester).detailsRescan), findsOneWidget);
    });

    testWidgets('GivenDamagedBytes_WhenOpened_ThenItIsReportedAsUnreadable', (
      tester,
    ) async {
      await open(tester, outcome: FakeDocumentGateway.unreadable);

      expect(find.text(messages(tester).viewerUnreadable), findsOneWidget);
    });

    // Indexing again will not repair a damaged file.
    testWidgets('GivenDamagedBytes_WhenReported_ThenNoRescanIsOffered', (
      tester,
    ) async {
      await open(tester, outcome: FakeDocumentGateway.unreadable);

      expect(find.text(messages(tester).detailsRescan), findsNothing);
    });

    testWidgets('GivenAnEncryptedDocument_WhenOpened_ThenItIsReported', (
      tester,
    ) async {
      await open(tester, outcome: FakeDocumentGateway.encrypted);

      expect(find.text(messages(tester).viewerEncrypted), findsOneWidget);
    });

    // AF-03: no password is prompted for, so there is nowhere to type one.
    testWidgets('GivenAnEncryptedDocument_WhenReported_ThenNoPasswordIsAsked', (
      tester,
    ) async {
      await open(tester, outcome: FakeDocumentGateway.encrypted);

      expect(
        find.descendant(
          of: find.byType(ViewerFailureView),
          matching: find.byType(TextField),
        ),
        findsNothing,
      );
    });

    // The viewer is left, and the file's other actions are where they always
    // are: a press away, on the row it was opened from. It closes back to the
    // listing rather than to a dialog now, because that is where the owner
    // opened it.
    testWidgets('GivenAFailure_WhenTheViewerIsClosed_ThenTheListingIsBack', (
      tester,
    ) async {
      await open(tester, outcome: FakeDocumentGateway.unreadable);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentViewerScreen), findsNothing);

      await openDetailsOf(tester, 'Solaris.epub');
      expect(find.text(messages(tester).renameOpen), findsOneWidget);
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheViewerOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await open(tester, themeMode: themeMode);

          expect(
            Theme.of(
              tester.element(find.byType(DocumentViewerScreen)),
            ).brightness,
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
            outcome: FakeDocumentGateway.encrypted,
          );

          expect(
            find.textContaining(RegExp('viewer[A-Z]'), findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    // Decision 21.
    testWidgets('GivenTheDocumentViewer_WhenOpened'
        '_ThenItsBarIsMaterialsHeightWithTheFilesNameAndItsCloseButton', (
      tester,
    ) async {
      await open(tester);

      tester.expectACompactViewerBar(
        DocumentViewerScreen,
        title: 'Solaris.epub',
        closeTooltip: messages(tester).viewerClose,
      );
      expect(
        tester.groundOf(DocumentViewerScreen),
        BifrostColors.of(
          tester.element(find.byType(DocumentViewerScreen)),
        ).background,
      );
    });

    testWidgets('GivenAnEpub_WhenAChapterIsDrawn'
        '_ThenItsColumnIs720WideAndItsChapterBarKeepsItsTwoChevrons', (
      tester,
    ) async {
      await open(tester);

      final column = tester.getRect(
        tester.inPage(DocumentViewerScreen, find.byType(HtmlWidget)),
      );
      expect(column.width, 720);
      expect(column.center.dx, 1440 / 2);

      final bar = find.ancestor(
        of: tester.inPage(
          DocumentViewerScreen,
          find.text(messages(tester).viewerChapterOf(1, 2)),
        ),
        matching: find.byType(Row),
      );
      for (final (icon, tooltip) in [
        (Icons.chevron_left, messages(tester).viewerPrevious),
        (Icons.chevron_right, messages(tester).viewerNext),
      ]) {
        final chevron = find.descendant(
          of: bar.first,
          matching: find.widgetWithIcon(IconButton, icon),
        );
        expect(chevron, findsOneWidget);
        expect(tester.widget<IconButton>(chevron).tooltip, tooltip);
      }
    });

    testWidgets(
      'GivenADocumentStillOpening_WhenTheViewerIsShown_ThenItIsTheSharedLoadingState',
      (tester) async {
        final pending = _PendingDocuments();
        await open(tester, gateway: pending, settle: false);

        expect(
          tester.inPage(DocumentViewerScreen, find.byType(ShellLoadingView)),
          findsOneWidget,
        );

        pending.answer.complete(FakeDocumentGateway.unreadable);
        await tester.pumpAndSettle();
        expect(
          tester.inPage(DocumentViewerScreen, find.byType(ViewerFailureView)),
          findsOneWidget,
        );
      },
    );

    // Review Focus 5, as it was before: nothing in the page takes the focus
    // when it opens, so Escape reaches the route.
    testWidgets('GivenTheDocumentViewerOpen_WhenEscapeIsPressed_ThenItCloses', (
      tester,
    ) async {
      await open(tester);

      await tester.expectLeftBy(
        DocumentViewerScreen,
        escape: true,
        closeTooltip: messages(tester).viewerClose,
      );
    });

    // The plan's global constraint: every bar at 1.5× and at 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, outcome) in [
        ('', null),
        ('AndItFailed', FakeDocumentGateway.missing),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenTheDocumentViewerIsOpen${state}_ThenNothingOverflows', (
          tester,
        ) async {
          scaleTheText(tester, scale);
          await open(tester, size: const Size(1024, 640), outcome: outcome);

          expect(tester.takeException(), isNull);
          expect(find.byType(DocumentViewerScreen), findsOneWidget);
        });
      }
    }
  });
}

/// A gateway whose answer waits for the test to give it.
class _PendingDocuments extends FakeDocumentGateway {
  /// What [open] answers, once the test completes it.
  final Completer<DocumentOutcome> answer = Completer<DocumentOutcome>();

  @override
  Future<DocumentOutcome> open(String path) {
    opened.add(path);
    return answer.future;
  }
}
