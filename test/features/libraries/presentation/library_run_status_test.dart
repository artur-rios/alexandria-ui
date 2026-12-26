import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/indexing/domain/index_gateway.dart';
import 'package:alexandria_ui/features/indexing/domain/index_run.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_run_status.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_index_gateway.dart';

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
}
