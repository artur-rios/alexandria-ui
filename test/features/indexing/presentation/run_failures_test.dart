import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/indexing/domain/index_gateway.dart';
import 'package:alexandria_ui/features/indexing/domain/index_run.dart';
import 'package:alexandria_ui/features/indexing/presentation/run_failures_screen.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/presentation/libraries_view.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_index_gateway.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/shell_harness.dart';

/// Naming the files a run could not record (UC-06 AF-08 / core FR-FC-42).
///
/// The count under the library's row says how many; this says which. Without it
/// the owner is told a number about files that are on disk, in no listing, in
/// no search, and named nowhere they can reach.
void main() {
  const root = '/home/owner/books';
  const runId = 'a-recorded-run';
  const library = Library(uuid: 'lib-1', name: 'Books', rootPath: root);

  IndexRunOutcome finishedWith(int failed) => IndexRunOutcome.read(
    run: IndexRun(
      runId: runId,
      root: root,
      kind: IndexRunKind.scan,
      status: IndexRunStatus.complete,
      counts: IndexRunCounts(scanned: 40, indexed: 40 - failed, failed: failed),
    ),
  );

  Future<FakeIndexGateway> openScreen(
    WidgetTester tester, {
    int failed = 2,
    RunFailuresOutcome? failures,
    Size size = const Size(1440, 1000),
  }) async {
    final gateway = FakeIndexGateway()..readOutcomes = [finishedWith(failed)];
    if (failures != null) gateway.failures[runId] = failures;

    final container = await tester.pumpShell(
      surfaceSize: size,
      extraOverrides: <Override>[
        indexGatewayProvider.overrideWithValue(gateway),
        libraryGatewayProvider.overrideWithValue(
          FakeLibraryGateway(libraries: [library]),
        ),
        runPollIntervalProvider.overrideWithValue(const Duration(hours: 1)),
      ],
    );

    await tester.openLibrariesPage();

    // The run this session followed for the library, read once and settled.
    await tester.runAsync(
      () => container
          .read(indexRunsControllerProvider.notifier)
          .follow(library.uuid, runId),
    );
    await tester.pumpAndSettle();

    return gateway;
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(LibrariesView)));

  testWidgets(
    'GivenARunDroppedFiles_WhenTheReportIsRead_ThenTheListIsOffered',
    (tester) async {
      await openScreen(tester);

      expect(find.text(messages(tester).runFailuresOpen), findsOneWidget);
    },
  );

  testWidgets(
    'GivenARunDroppedNothing_WhenTheReportIsRead_ThenNoListIsOffered',
    (tester) async {
      // The half that makes the test above mean something: a clean run has no
      // list worth opening.
      await openScreen(tester, failed: 0);

      expect(find.text(messages(tester).runFailuresOpen), findsNothing);
    },
  );

  testWidgets(
    'GivenTheListIsOpened_WhenItLoads_ThenEachFileIsNamedWithItsReason',
    (tester) async {
      // The whole point: a path the owner can go and look at, and the reason
      // in the core's own words.
      await openScreen(
        tester,
        failures: const RunFailuresOutcome.read(
          failures: [
            RunFailure(
              path: '/home/owner/books/locked.epub',
              reason: 'permission denied',
            ),
            RunFailure(
              path: '/home/owner/books/odd.epub',
              reason: 'database is locked',
            ),
          ],
        ),
      );

      await tester.tap(find.text(messages(tester).runFailuresOpen));
      await tester.pumpAndSettle();

      expect(find.byType(RunFailuresScreen), findsOneWidget);
      expect(find.text('/home/owner/books/locked.epub'), findsOneWidget);
      expect(find.text('permission denied'), findsOneWidget);
      expect(find.text('/home/owner/books/odd.epub'), findsOneWidget);
    },
  );

  testWidgets('GivenTheListIsOpened_WhenItIsAskedFor_ThenItIsThatRunsList', (
    tester,
  ) async {
    // Keyed by run: a list read for the wrong run would send the owner to
    // files that are perfectly fine.
    final gateway = await openScreen(
      tester,
      failures: const RunFailuresOutcome.read(failures: []),
    );

    await tester.tap(find.text(messages(tester).runFailuresOpen));
    await tester.pumpAndSettle();

    expect(gateway.failuresRequested, [runId]);
  });

  testWidgets(
    'GivenTheCoreRecordedFewerThanItCounted_WhenTheListIsOpened_ThenTheGapIsNamed',
    (tester) async {
      // The core bounds how many paths one run records and keeps counting past
      // the bound, so the list is allowed to be shorter than the tally. Said
      // out loud, or the owner reads a report of four dropped files, counts two
      // in the list, and has no way to tell a limit from a lost file.
      await openScreen(
        tester,
        failed: 4,
        failures: const RunFailuresOutcome.read(
          failures: [
            RunFailure(
              path: '/home/owner/books/one.epub',
              reason: 'permission denied',
            ),
            RunFailure(
              path: '/home/owner/books/two.epub',
              reason: 'permission denied',
            ),
          ],
        ),
      );

      await tester.tap(find.text(messages(tester).runFailuresOpen));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(RunFailuresScreen)),
      );
      expect(find.text(l10n.runFailuresTruncated(2, 4)), findsOneWidget);
    },
  );

  testWidgets(
    'GivenEveryDroppedFileIsNamed_WhenTheListIsOpened_ThenNoGapIsClaimed',
    (tester) async {
      // The half that makes the test above mean something. Saying "the first 2
      // of 2" on a complete list would train the owner to skip the line on the
      // one occasion it matters.
      await openScreen(
        tester,
        failed: 2,
        failures: const RunFailuresOutcome.read(
          failures: [
            RunFailure(
              path: '/home/owner/books/one.epub',
              reason: 'permission denied',
            ),
            RunFailure(
              path: '/home/owner/books/two.epub',
              reason: 'permission denied',
            ),
          ],
        ),
      );

      await tester.tap(find.text(messages(tester).runFailuresOpen));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(RunFailuresScreen)),
      );
      expect(find.text(l10n.runFailuresTruncated(2, 2)), findsNothing);
    },
  );

  testWidgets(
    'GivenTheCoreCannotAnswer_WhenTheListIsOpened_ThenItSaysSoNotEmpty',
    (tester) async {
      // "Could not ask" and "nothing to show" are answers the owner would act
      // on differently — an empty list here would say the scan was clean.
      await openScreen(
        tester,
        failures: const RunFailuresOutcome.failed(
          failure: Failure.unexpected(family: CoreStatusFamily.run, code: 9),
        ),
      );

      await tester.tap(find.text(messages(tester).runFailuresOpen));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(RunFailuresScreen)),
      );
      expect(find.text(l10n.runFailuresNone), findsNothing);
      expect(find.text(l10n.retry), findsOneWidget);
    },
  );

  group('drawn from Bifrost', () {
    /// [count] failures, the odd ones with a path and a reason too long for
    /// one line.
    List<RunFailure> failing(int count) => [
      for (var i = 0; i < count; i++)
        RunFailure(
          path: i.isEven
              ? '/home/owner/books/file-$i.epub'
              : '/home/owner/books/a/folder/deep/enough/that/its/path/runs/'
                    'past/the/end/of/the/row/at/the/minimum/window/file-$i.epub',
          reason: i.isEven
              ? 'permission denied'
              : 'the file ended before its last page, and the reader could '
                    'not find the table it needed to go on',
        ),
    ];

    Future<void> openTheList(
      WidgetTester tester, {
      required List<RunFailure> failures,
      Size size = const Size(1440, 1000),
    }) async {
      await openScreen(
        tester,
        failed: failures.isEmpty ? 2 : failures.length,
        failures: RunFailuresOutcome.read(failures: failures),
        size: size,
      );
      // At large text the run's line may sit below the dialog's fold.
      final open = find.text(messages(tester).runFailuresOpen);
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pumpAndSettle();
    }

    String closeTooltip(WidgetTester tester) => AppLocalizations.of(
      tester.element(find.byType(RunFailuresScreen)),
    ).preferencesClose;

    Finder inScreen(Finder finder) =>
        find.descendant(of: find.byType(RunFailuresScreen), matching: finder);

    testWidgets(
      'GivenRunFailures_WhenOpened_ThenItIsAFullScreenDialogShowingADialogPageWithItsCloseButton',
      (tester) async {
        await openTheList(tester, failures: failing(2));

        tester.expectAFullScreenDialogPage(
          RunFailuresScreen,
          closeTooltip: closeTooltip(tester),
        );
      },
    );

    for (final escape in [true, false]) {
      testWidgets(
        'GivenRunFailures_WhenLeftBy${escape ? 'Escape' : 'ItsCloseButton'}'
        '_ThenItClosesAsBeforeOnManageLibraries',
        (tester) async {
          await openTheList(tester, failures: failing(2));

          await tester.expectLeftBy(
            RunFailuresScreen,
            escape: escape,
            closeTooltip: closeTooltip(tester),
          );
          expect(find.byType(LibrariesView), findsOneWidget);
        },
      );
    }

    testWidgets(
      'GivenALongPathAndReason_WhenListed_ThenBothAreWholeAndTheRowIsAsTallAsItsText',
      (tester) async {
        // The named exception to one height per list: a path is read and
        // selected whole, so its row grows with it.
        await openTheList(
          tester,
          failures: failing(2),
          size: const Size(1024, 640),
        );

        final rows = inScreen(find.byType(ListTile));
        expect(rows, findsNWidgets(2));
        final long = failing(2).last;
        final path = tester.widget<SelectableText>(
          inScreen(find.byType(SelectableText)).last,
        );
        expect(path.data, long.path);
        expect(path.maxLines, isNull);
        final reason = tester.widget<Text>(inScreen(find.text(long.reason)));
        expect(reason.maxLines, isNull);
        expect(reason.overflow, isNot(TextOverflow.ellipsis));
        expect(
          tester.getSize(rows.at(1)).height,
          greaterThan(tester.getSize(rows.at(0)).height),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'GivenAFailedFile_WhenListed_ThenItsIconAndReasonAreDrawnFromBifrost',
      (tester) async {
        await openTheList(tester, failures: failing(1));

        final colors = BifrostColors.of(
          tester.element(find.byType(RunFailuresScreen)),
        );
        expect(
          tester
              .widget<Icon>(inScreen(find.byIcon(Icons.description_outlined)))
              .color,
          colors.error,
        );
        expect(
          tester
              .widget<Text>(inScreen(find.text('permission denied')))
              .style
              ?.color,
          colors.muted,
        );
      },
    );

    testWidgets('GivenNoFailures_WhenDrawn_ThenItIsTheOneSentenceEmptyView', (
      tester,
    ) async {
      await openTheList(tester, failures: const []);

      tester.expectTheOneSentenceEmptyView(
        RunFailuresScreen,
        AppLocalizations.of(
          tester.element(find.byType(RunFailuresScreen)),
        ).runFailuresNone,
      );
    });

    testWidgets(
      'GivenFailuresScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveTheBodysEdge',
      (tester) async {
        await openTheList(
          tester,
          failures: failing(20),
          size: const Size(1024, 640),
        );

        await tester.expectTheLastRowEnds24PixelsAboveTheBody(
          RunFailuresScreen,
          inScreen(find.byType(ListTile)).last,
        );
      },
    );

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, failures) in [
        ('Listed', failing(20)),
        ('None', const <RunFailure>[]),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenRunFailuresAre${state}_ThenNothingOverflows', (tester) async {
          scaleTheText(tester, scale);
          await openTheList(
            tester,
            failures: failures,
            size: const Size(1024, 640),
          );

          expect(find.byType(RunFailuresScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
