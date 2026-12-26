import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/indexing/domain/index_gateway.dart';
import 'package:alexandria_ui/features/indexing/domain/index_run.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/presentation/libraries_view.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_run_status.dart';
import 'package:alexandria_ui/features/shell/presentation/confirmation_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/dialog_ways_out.dart';
import '../../../support/fake_index_gateway.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/in_memory_settings_store.dart';
import '../../../support/shell_harness.dart';

/// The line a library's last run leaves, on its own: the library's header,
/// a favourite's card on Home and a row of Manage libraries all draw it.
void main() {
  const library = Library(
    uuid: 'lib-1',
    name: 'Course',
    rootPath: '/media/course',
  );

  const unreadable = IndexRun(
    runId: 'r-unreadable',
    root: '/media/course',
    status: IndexRunStatus.complete,
    counts: IndexRunCounts(scanned: 40, indexed: 38, failed: 2),
  );

  final l10n = lookupAppLocalizations(const Locale('en'));

  /// Draws [run]'s line [width] pixels wide, the way a host lays it out.
  Future<void> pumpLine(
    WidgetTester tester, {
    required IndexRun run,
    required double width,
  }) async {
    final container = ProviderContainer(
      overrides: [
        indexGatewayProvider.overrideWithValue(
          FakeIndexGateway()..readOutcomes = [IndexRunOutcome.read(run: run)],
        ),
        runPollIntervalProvider.overrideWithValue(const Duration(hours: 1)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: const LibraryRunStatus(library: library),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => container
          .read(indexRunsControllerProvider.notifier)
          .follow(library.uuid, run.runId),
    );
    await tester.pumpAndSettle();
  }

  Finder words(IndexRun run) => find.text(libraryRunOutcome(run, l10n));
  final showWhichFiles = find.text(l10n.runFailuresOpen);
  final dismiss = find.byTooltip(l10n.dismiss);
  // Inside the button, where its focus node is an ancestor; the tooltip
  // wraps the button from outside.
  final dismissIcon = find.descendant(
    of: dismiss,
    matching: find.byIcon(Icons.close),
  );

  /// Whether the focus is on the button [inside] is drawn in.
  bool focused(WidgetTester tester, Finder inside) =>
      Focus.of(tester.element(inside)).hasPrimaryFocus;

  testWidgets('GivenARunThatHasNotYetListed_WhenItsLineIsDrawn'
      '_ThenItIsTheSyncIconBesideItsSmallWordsAsEveryStateLineIs', (
    tester,
  ) async {
    const starting = IndexRun(
      runId: 'r-starting',
      root: '/media/course',
      status: IndexRunStatus.running,
    );
    await pumpLine(tester, run: starting, width: 900);

    final line = find.widgetWithText(IconBesideText, l10n.libraryRunStarting);
    expect(line, findsOneWidget);
    final drawn = tester.widget<IconBesideText>(line);
    final context = tester.element(find.byType(LibraryRunStatus));
    expect(drawn.icon, Icons.sync);
    expect(drawn.iconSize, BifrostSpace.s16);
    expect(
      drawn.colour,
      IconTheme.of(context).color,
      reason: "the colour the icon had: the theme's for an icon",
    );
    expect(drawn.style, Theme.of(context).textTheme.bodySmall);
  });

  for (final width in [280.0, 900.0]) {
    final at = '${width.toInt()}';

    testWidgets('GivenARunWithUnreadableFiles_WhenItsLineIsDrawn'
        '_ThenTheWordsKeepAtLeastHalfTheLinesWidth ($at px)', (tester) async {
      await pumpLine(tester, run: unreadable, width: width);

      expect(tester.takeException(), isNull);
      final line = tester.getSize(find.byType(LibraryRunStatus)).width;
      final sentence = find.ancestor(
        of: words(unreadable),
        matching: find.byType(Row),
      );
      expect(
        tester.getSize(sentence.first).width,
        greaterThanOrEqualTo(line / 2),
      );
    });

    testWidgets('GivenARunWithUnreadableFiles_WhenItsLineIsDrawn'
        '_ThenShowWhichFilesIsUnderTheWordsAndStartsWhereTheyStart ($at px)', (
      tester,
    ) async {
      await pumpLine(tester, run: unreadable, width: width);

      final sentence = tester.getRect(words(unreadable));
      final label = tester.getRect(showWhichFiles);
      expect(label.top, greaterThanOrEqualTo(sentence.bottom));
      expect(label.left, moreOrLessEquals(sentence.left, epsilon: 1));
    });

    testWidgets('GivenARunWithUnreadableFiles_WhenTabIsPressedFromTheWords'
        '_ThenShowWhichFilesIsReachedBeforeDismiss ($at px)', (tester) async {
      await pumpLine(tester, run: unreadable, width: width);

      // The words take no focus: the first Tab leaves them for the line's
      // first action.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focused(tester, showWhichFiles), isTrue);
      expect(focused(tester, dismissIcon), isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focused(tester, dismissIcon), isTrue);
    });

    testWidgets('GivenARunWithUnreadableFiles_WhenAScreenReaderWalksTheLine'
        '_ThenItReadsTheWordsThenShowWhichFilesThenDismiss ($at px)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpLine(tester, run: unreadable, width: width);

      final order = tester.semantics.simulatedAccessibilityTraversal().toList();
      final sentence = order.indexWhere(
        (node) => node.label == libraryRunOutcome(unreadable, l10n),
      );
      final button = order.indexWhere(
        (node) => node.label == l10n.runFailuresOpen,
      );
      final close = order.indexWhere((node) => node.tooltip == l10n.dismiss);
      expect([sentence, button, close], everyElement(isNonNegative));
      expect(sentence, lessThan(button));
      expect(button, lessThan(close));
      semantics.dispose();
    });

    for (final (name, run) in const [
      (
        'ACleanFinish',
        IndexRun(
          runId: 'r-clean',
          root: '/media/course',
          status: IndexRunStatus.complete,
          counts: IndexRunCounts(scanned: 40, indexed: 40),
        ),
      ),
      (
        'AFailureWithoutCounts',
        IndexRun(
          runId: 'r-failed',
          root: '/media/course',
          status: IndexRunStatus.failed,
        ),
      ),
    ]) {
      testWidgets('Given${name}_WhenTheLineIsDrawn'
          '_ThenDismissIsAtTheRowsEndBesideTheWords ($at px)', (tester) async {
        await pumpLine(tester, run: run, width: width);

        expect(showWhichFiles, findsNothing);
        final line = tester.getRect(find.byType(LibraryRunStatus));
        final sentence = tester.getRect(words(run));
        final close = tester.getRect(
          find.ancestor(of: dismiss, matching: find.byType(IconButton)),
        );
        // The line's end padding, then the button: as it was.
        expect(close.right, line.right - BifrostSpace.s8);
        expect(close.left, greaterThanOrEqualTo(sentence.right));
        expect(close.top, lessThan(sentence.bottom));
        expect(close.bottom, greaterThan(sentence.top));
      });
    }
  }

  // Cancelling a run cannot be undone: the line asks first.
  group('cancelling a scan', () {
    const running = IndexRun(
      runId: 'r-running',
      root: '/media/course',
      libraryUuid: 'lib-1',
      status: IndexRunStatus.running,
      // Counted, so the strip's bar holds still and the shell settles.
      phase: IndexRunPhase.processing,
      processed: 10,
      total: 100,
    );

    /// Opens Manage libraries on [library] with [running] going, and asks to
    /// cancel it from the library's row.
    Future<FakeIndexGateway> askToCancel(WidgetTester tester) async {
      final index = FakeIndexGateway()
        ..activeRunsOutcome = const ActiveRunsOutcome.read(runs: [running]);
      await tester.pumpShell(
        surfaceSize: const Size(1440, 1000),
        settings: InMemorySettingsStore(rechecksAtStartup: false),
        extraOverrides: [
          libraryGatewayProvider.overrideWithValue(
            FakeLibraryGateway(libraries: const [library]),
          ),
          indexGatewayProvider.overrideWithValue(index),
          runPollIntervalProvider.overrideWithValue(const Duration(hours: 1)),
        ],
      );
      await tester.openLibrariesPage();

      await tester.tap(
        find.descendant(
          of: find.byType(LibrariesView),
          matching: find.byTooltip(l10n.libraryRunCancel),
        ),
      );
      await tester.pumpAndSettle();

      return index;
    }

    testWidgets(
      'GivenARunningScan_WhenItsCancelIsAsked_ThenTheConfirmationIsDestructive',
      (tester) async {
        // Decision 19: cancelling stops the scan for good.
        await askToCancel(tester);

        expect(
          tester
              .widget<ConfirmationDialog>(find.byType(ConfirmationDialog))
              .destructive,
          isTrue,
        );
      },
    );

    // Review Focus 5: a question left without an answer is a no.
    for (final way in WayOut.values) {
      testWidgets('GivenAConfirmationOfACancel_WhenLeftByThe${way.label}'
          '_ThenTheAnswerIsNo', (tester) async {
        final index = await askToCancel(tester);
        expect(find.byType(ConfirmationDialog), findsOneWidget);

        await leaveBy(tester, way);

        expect(find.byType(ConfirmationDialog), findsNothing);
        expect(index.cancels, isEmpty);
        // The scan is still there, with its controls.
        expect(
          find.descendant(
            of: find.byType(LibrariesView),
            matching: find.byTooltip(l10n.libraryRunCancel),
          ),
          findsOneWidget,
        );
      });
    }
  });
}
