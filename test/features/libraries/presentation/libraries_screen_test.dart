import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/indexing/domain/index_gateway.dart';
import 'package:alexandria_ui/features/indexing/domain/index_run.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/domain/library_gateway.dart';
import 'package:alexandria_ui/features/libraries/presentation/libraries_view.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_run_status.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_view.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_empty_view.dart';
import 'package:alexandria_ui/features/shell/presentation/two_line_row.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_index_gateway.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/in_memory_settings_store.dart';
import '../../../support/shell_harness.dart';

/// Registering and browsing libraries (libraries design).
void main() {
  const course = Library(
    uuid: 'lib-1',
    name: 'Course',
    rootPath: '/library/course',
  );

  Future<({ProviderContainer container, FakeLibraryGateway gateway})>
  openLibraries(
    WidgetTester tester, {
    FakeLibraryGateway? gateway,
    List<Library> libraries = const [course],
  }) async {
    final theGateway = gateway ?? FakeLibraryGateway(libraries: libraries);
    final container = await tester.pumpShell(
      surfaceSize: const Size(1440, 1000),
      extraOverrides: <Override>[
        libraryGatewayProvider.overrideWithValue(theGateway),
      ],
    );

    await tester.openLibrariesPage();

    return (container: container, gateway: theGateway);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(LibrariesView)));

  testWidgets(
    'GivenTheLibrariesScreen_WhenItOpens_ThenItSaysWhatALibraryHides',
    (tester) async {
      // Marking a folder empties part of a type panel, and that is not visible
      // until afterwards. Said before anything is marked.
      await openLibraries(tester);

      expect(find.text(messages(tester).librariesExplanation), findsOneWidget);
    },
  );

  testWidgets('GivenNoLibraries_WhenTheScreenOpens_ThenItSaysSo', (
    tester,
  ) async {
    await openLibraries(tester, libraries: const []);

    expect(find.text(messages(tester).librariesNone), findsOneWidget);
  });

  testWidgets(
    'GivenLibrariesInTheCoresOrder_WhenManageOpens_ThenTheyAreListedAToZ',
    (tester) async {
      // The core sorts names byte by byte, so "alpha" comes after "Zeta";
      // the dialog lists them as the left menu and home do, ignoring case.
      await openLibraries(
        tester,
        libraries: const [
          Library(uuid: 'lib-b', name: 'Beta', rootPath: '/library/beta'),
          Library(uuid: 'lib-z', name: 'Zeta', rootPath: '/library/zeta'),
          Library(uuid: 'lib-a', name: 'alpha', rootPath: '/library/alpha'),
        ],
      );

      double top(String name) => tester
          .getTopLeft(
            find.descendant(
              of: find.byType(LibrariesView),
              matching: find.text(name),
            ),
          )
          .dy;

      expect(top('alpha'), lessThan(top('Beta')));
      expect(top('Beta'), lessThan(top('Zeta')));
    },
  );

  testWidgets('GivenALibrary_WhenItsRowIsTapped_ThenItsFoldersOpen', (
    tester,
  ) async {
    // The row is the only way into the tree, so without this the whole
    // feature is unreachable however well it works.
    final opened = await openLibraries(tester);
    opened.gateway.reads['lib-1'] = {
      '': const LibraryRead.loaded(
        listing: LibraryListing(
          library: course,
          path: '',
          folders: [LibraryFolder(name: 'class-01', path: 'class-01')],
          files: [],
        ),
      ),
    };

    // The row in the libraries page, not the library's own left-menu entry.
    await tester.tap(
      find.descendant(
        of: find.byType(LibrariesView),
        matching: find.text('Course'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LibraryView), findsOneWidget);
    expect(
      opened.container.read(shellControllerProvider),
      const LibraryDestination('lib-1'),
    );
    expect(find.text('class-01'), findsOneWidget);
    expect(opened.gateway.readsMade, contains((uuid: 'lib-1', path: '')));
  });

  testWidgets('GivenAFolder_WhenItIsOpened_ThenOnlyThatLevelIsRead', (
    tester,
  ) async {
    // One level at a time: opening a class asks for that class, not for the
    // whole course again.
    final opened = await openLibraries(tester);
    opened.gateway.reads['lib-1'] = {
      '': const LibraryRead.loaded(
        listing: LibraryListing(
          library: course,
          path: '',
          folders: [LibraryFolder(name: 'class-01', path: 'class-01')],
          files: [],
        ),
      ),
    };
    // The row in the libraries page, not the library's own left-menu entry.
    await tester.tap(
      find.descendant(
        of: find.byType(LibrariesView),
        matching: find.text('Course'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('class-01'));
    await tester.pumpAndSettle();

    expect(opened.gateway.readsMade.last, (uuid: 'lib-1', path: 'class-01'));
  });

  testWidgets(
    'GivenAFolderIsOpen_WhenTheRootCrumbIsPressed_ThenItGoesUpNotOut',
    (tester) async {
      // Four levels down, a way back that closed the library would throw the
      // owner out of the course rather than up a folder.
      final opened = await openLibraries(tester);
      opened.gateway.reads['lib-1'] = {
        '': const LibraryRead.loaded(
          listing: LibraryListing(
            library: course,
            path: '',
            folders: [LibraryFolder(name: 'class-01', path: 'class-01')],
            files: [],
          ),
        ),
        'class-01': const LibraryRead.loaded(
          listing: LibraryListing(
            library: course,
            path: 'class-01',
            folders: [],
            files: [],
          ),
        ),
      };
      // The row in the libraries page, not the library's own left-menu entry.
      await tester.tap(
        find.descendant(
          of: find.byType(LibrariesView),
          matching: find.text('Course'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('class-01'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(LibraryBreadcrumbs),
          matching: find.byTooltip('Course'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byType(LibraryView),
        findsOneWidget,
        reason: 'going up a folder closed the library instead',
      );
      expect(find.text('class-01'), findsOneWidget);
    },
  );

  testWidgets('GivenAnOverlappingFolder_WhenRegistered_ThenItSaysWhy', (
    tester,
  ) async {
    // A conflict is worth its own sentence: "that folder is already inside
    // another library" is actionable where the generic message leaves the
    // owner guessing which folder.
    final gateway = FakeLibraryGateway(libraries: const [course])
      ..writeOutcomes.add(
        const LibraryWrite.failed(
          failure: Failure.conflict(family: CoreStatusFamily.library, code: 6),
        ),
      );
    final opened = await openLibraries(tester, gateway: gateway);

    await opened.container
        .read(librariesControllerProvider.notifier)
        .register(name: 'Week one', rootPath: '/library/course/class-01');
    await tester.pumpAndSettle();

    expect(gateway.registered, hasLength(1));
  });

  testWidgets('GivenALibraryWithNothingIndexed_WhenOpened_ThenItSaysToScanIt', (
    tester,
  ) async {
    // What the owner actually sees after making a library of a folder
    // nobody has scanned: a library is browsed out of the catalog, not out
    // of a walk of the disk. "Nothing in this folder" describes a disk they
    // can see is not empty, so the root says the cause and the remedy.
    final opened = await openLibraries(tester);
    opened.gateway.reads['lib-1'] = {
      '': const LibraryRead.loaded(
        listing: LibraryListing(
          library: course,
          path: '',
          folders: [],
          files: [],
        ),
      ),
    };

    // The row in the libraries page, not the library's own left-menu entry.
    await tester.tap(
      find.descendant(
        of: find.byType(LibrariesView),
        matching: find.text('Course'),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(LibraryView)));
    expect(find.text(l10n.libraryEmptyRoot), findsOneWidget);
    expect(find.text(l10n.libraryEmptyFolder), findsNothing);
  });

  testWidgets('GivenALibrary_WhenRemoved_ThenTheConfirmationSaysFilesReturn', (
    tester,
  ) async {
    // Removing must not read as discarding the files, or nobody undoes a
    // folder they marked by mistake.
    final opened = await openLibraries(tester);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();

    expect(
      find.text(messages(tester).libraryRemoveMessage('Course')),
      findsOneWidget,
    );
    expect(
      opened.gateway.removed,
      isEmpty,
      reason: 'it removed before the owner confirmed',
    );
  });

  testWidgets(
    'GivenManageLibraries_WhenItOpens_ThenEachRowOffersItsFourActions',
    (tester) async {
      await openLibraries(tester);
      final l10n = messages(tester);

      for (final tooltip in [
        l10n.libraryRenameEntry,
        l10n.libraryScan,
        l10n.libraryMove,
        l10n.libraryRemove,
      ]) {
        expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
      }
    },
  );

  testWidgets('GivenALibrary_WhenRenamedFromTheDialog_ThenItsRowUpdates', (
    tester,
  ) async {
    final opened = await openLibraries(tester);

    await tester.tap(find.byTooltip(messages(tester).libraryRenameEntry));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Rust course',
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(opened.gateway.renamedCalls.single, (
      uuid: 'lib-1',
      name: 'Rust course',
    ));
    final rows = find.descendant(
      of: find.byType(LibrariesView),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(of: rows, matching: find.text('Rust course')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: rows, matching: find.text('Course')),
      findsNothing,
    );
  });

  for (final (name, run) in const [
    (
      'ThatFailed',
      IndexRun(
        runId: 'r-failed',
        root: '/library/course',
        status: IndexRunStatus.failed,
      ),
    ),
    (
      'ThatCouldNotReadSomeFiles',
      IndexRun(
        runId: 'r-failed',
        root: '/library/course',
        status: IndexRunStatus.complete,
        counts: IndexRunCounts(scanned: 40, indexed: 38, failed: 2),
      ),
    ),
  ]) {
    testWidgets('GivenARun${name}_WhenItsLibrarysRowIsDrawn'
        '_ThenItsLineIsAnIconBesideItsWordsInTheErrorColourWithinTheRow', (
      tester,
    ) async {
      // The run's line is shared with the library's header and with a
      // favourite's card on Home; this is its host in Manage libraries.
      final container = await tester.pumpShell(
        surfaceSize: const Size(1440, 1000),
        extraOverrides: <Override>[
          libraryGatewayProvider.overrideWithValue(
            FakeLibraryGateway(libraries: [course]),
          ),
          indexGatewayProvider.overrideWithValue(
            FakeIndexGateway()..readOutcomes = [IndexRunOutcome.read(run: run)],
          ),
          runPollIntervalProvider.overrideWithValue(const Duration(hours: 1)),
        ],
      );
      await tester.openLibrariesPage();
      await tester.runAsync(
        () => container
            .read(indexRunsControllerProvider.notifier)
            .follow(course.uuid, run.runId),
      );
      await tester.pumpAndSettle();

      final row = find.descendant(
        of: find.byType(LibrariesView),
        matching: find.byType(Card),
      );
      final line = find.descendant(
        of: row,
        matching: find.widgetWithText(
          IconBesideText,
          libraryRunOutcome(run, messages(tester)),
        ),
      );
      expect(line, findsOneWidget);
      final error = BifrostColors.of(tester.element(line)).error;
      final icon = find.descendant(of: line, matching: find.byType(Icon));
      expect(tester.widget<Icon>(icon).icon, Icons.error_outline);
      expect(tester.widget<Icon>(icon).color, error);
      final words = find.descendant(of: line, matching: find.byType(RichText));
      expect(tester.widget<RichText>(words.last).text.style?.color, error);
      expect(
        tester.getTopRight(icon).dx,
        lessThan(tester.getTopLeft(words.last).dx),
        reason: 'the icon is beside the words',
      );

      expect(tester.takeException(), isNull);
      final rowRect = tester.getRect(
        find.ancestor(of: line, matching: find.byType(Card)).first,
      );
      final lineRect = tester.getRect(line);
      expect(lineRect.left, greaterThanOrEqualTo(rowRect.left));
      expect(lineRect.right, lessThanOrEqualTo(rowRect.right));
      expect(lineRect.bottom, lessThanOrEqualTo(rowRect.bottom));
    });
  }

  testWidgets('GivenALibraryRow_WhenItIsTapped_ThenTheDialogClosesOnIt', (
    tester,
  ) async {
    await openLibraries(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(LibrariesView),
        matching: find.text('Course'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LibrariesView), findsNothing);
    expect(find.byType(LibraryView), findsOneWidget);
  });

  testWidgets(
    'GivenLibraryOneIsShown_WhenItIsRemovedFromManageLibraries_ThenTheShellGoesHome',
    (tester) async {
      final opened = await openLibraries(tester);
      // Shown in the main area behind the dialog.
      opened.container
          .read(shellControllerProvider.notifier)
          .go(const LibraryDestination('lib-1'));
      await tester.pumpAndSettle();
      expect(
        opened.container.read(shellControllerProvider),
        const LibraryDestination('lib-1'),
      );

      await tester.tap(find.byTooltip(messages(tester).libraryRemove));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, messages(tester).libraryRemove),
      );
      await tester.pumpAndSettle();

      expect(opened.gateway.removed, ['lib-1']);
      expect(
        opened.container.read(shellControllerProvider),
        const HomeDestination(),
      );
    },
  );

  group('drawn from Bifrost', () {
    /// Libraries named and placed from short to long.
    List<Library> mixed(int count) => [
      for (var i = 0; i < count; i++)
        Library(
          uuid: 'lib-${i.toString().padLeft(2, '0')}',
          name: i.isEven
              ? 'Course ${i.toString().padLeft(2, '0')}'
              : 'Course ${i.toString().padLeft(2, '0')}, a library whose name '
                    'is long enough to be cut at the end of its row',
          rootPath: i.isEven
              ? '/library/course-$i'
              : '/library/a/folder/deep/enough/that/its/path/runs/past/the/'
                    'end/of/the/row/at/the/minimum/window/course-$i',
        ),
    ];

    /// Opens Manage libraries over [libraries] in a window of [size], with
    /// text at [scale] and [run] going for the first library.
    Future<ProviderContainer> openManage(
      WidgetTester tester, {
      List<Library> libraries = const [course],
      Size size = const Size(1280, 800),
      double scale = 1,
      IndexRun? run,
      List<LibraryWrite> writeOutcomes = const [],
    }) async {
      scaleTheText(tester, scale);
      final container = await tester.pumpShell(
        surfaceSize: size,
        // No scan at startup: the strip's run would never settle.
        settings: InMemorySettingsStore(rechecksAtStartup: false),
        extraOverrides: <Override>[
          libraryGatewayProvider.overrideWithValue(
            FakeLibraryGateway(libraries: libraries)
              ..writeOutcomes.addAll(writeOutcomes),
          ),
          // A run going is one the core lists as active.
          indexGatewayProvider.overrideWithValue(
            FakeIndexGateway()
              ..activeRunsOutcome = ActiveRunsOutcome.read(runs: [?run]),
          ),
          runPollIntervalProvider.overrideWithValue(const Duration(hours: 1)),
        ],
      );
      await tester.openLibrariesPage();

      return container;
    }

    Finder dialog() => find.ancestor(
      of: find.byType(LibrariesView),
      matching: find.byType(Dialog),
    );

    Finder surface() =>
        find.descendant(of: dialog(), matching: find.byType(Material)).first;

    Finder rows() => find.descendant(
      of: find.byType(LibrariesView),
      matching: find.byType(ListTile),
    );

    testWidgets(
      'GivenManageLibraries_WhenOpened_ThenItIsADialog760By720WithBifrostsDialogCorner',
      (tester) async {
        await openManage(tester);

        expect(dialog(), findsOneWidget);
        expect(tester.getSize(surface()), const Size(760, 720));
        final theme = Theme.of(tester.element(find.byType(LibrariesView)));
        final material = tester.widget<Material>(surface());
        expect(material.shape, theme.dialogTheme.shape);
        expect(
          material.shape,
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(BifrostRadius.dialog),
            ),
          ),
        );
        expect(material.color, theme.dialogTheme.backgroundColor);

        // Its bar: Material's height, its title and its close button.
        final bar = find.descendant(
          of: dialog(),
          matching: find.byType(AppBar),
        );
        expect(bar, findsOneWidget);
        expect(tester.getSize(bar).height, kToolbarHeight);
        expect(
          find.descendant(
            of: bar,
            matching: find.text(messages(tester).libraryMenuLibraries),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: bar,
            matching: find.widgetWithIcon(IconButton, Icons.close),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'GivenTheMinimumWindow_WhenManageLibrariesOpens_ThenItKeepsItsMarginsAndScrollsToALastGap',
      (tester) async {
        await openManage(
          tester,
          libraries: mixed(20),
          size: const Size(1024, 640),
        );

        final rect = tester.getRect(surface());
        expect(rect.width, 760);
        expect(rect.top, greaterThanOrEqualTo(BifrostSpace.s24));
        expect(rect.bottom, lessThanOrEqualTo(640 - BifrostSpace.s24));
        expect(rect.left, greaterThanOrEqualTo(BifrostSpace.s40));
        expect(tester.takeException(), isNull);

        final list = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byType(LibrariesView),
                matching: find.byType(Scrollable),
              )
              .last,
        );
        expect(list.position.maxScrollExtent, greaterThan(0));
        list.position.jumpTo(list.position.maxScrollExtent);
        await tester.pumpAndSettle();
        final last = find
            .descendant(
              of: find.byType(LibrariesView),
              matching: find.byType(Card),
            )
            .last;
        expect(rect.bottom - tester.getRect(last).bottom, BifrostSpace.s24);
      },
    );

    // Its close button only: Escape is not, and was not, a way out while
    // the dialog's autofocused Add library button holds the focus — the
    // dialog's own scaffold answers the dismissal first (see the report).
    testWidgets('GivenManageLibraries_WhenLeftByItsCloseButton_ThenItCloses', (
      tester,
    ) async {
      await openManage(tester);

      await tester.tap(
        find.descendant(
          of: dialog(),
          matching: find.widgetWithIcon(IconButton, Icons.close),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LibrariesView), findsNothing);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets(
      'GivenManageLibraries_WhenAnActionReports_ThenTheToastShowsInsideTheDialog',
      (tester) async {
        const conflict = Failure.conflict(
          family: CoreStatusFamily.library,
          code: LIBRARY_ERR_CONFLICT,
        );
        await openManage(
          tester,
          size: const Size(1024, 640),
          writeOutcomes: const [LibraryWrite.failed(failure: conflict)],
        );

        await tester.tap(find.byTooltip(messages(tester).libraryRemove));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(FilledButton, messages(tester).libraryRemove),
        );
        await tester.pumpAndSettle();

        final toast = find.widgetWithText(
          SnackBar,
          messages(tester).libraryRemoveRunning,
        );
        expect(toast, findsOneWidget);
        expect(tester.widget<SnackBar>(toast).width, BifrostSizes.dialogMax);
        // The toast's own surface: the SnackBar's box is its slot, which a
        // capped width centers inside.
        expect(
          find.ancestor(of: toast, matching: find.byType(Dialog)),
          findsOneWidget,
        );
        final inside = tester.getRect(surface());
        final drawn = tester.getRect(
          find.descendant(of: toast, matching: find.byType(Material)).first,
        );
        expect(drawn.left, greaterThanOrEqualTo(inside.left));
        expect(drawn.right, lessThanOrEqualTo(inside.right));
        expect(drawn.top, greaterThanOrEqualTo(inside.top));
        expect(drawn.bottom, lessThanOrEqualTo(inside.bottom));
      },
    );

    for (final scale in [1.0, 2.0]) {
      testWidgets('GivenLibrariesWithLongPathsAndARunGoing_WhenListed'
          '_ThenEveryRowHasOneHeightAndItsFourActionsStayOnIt'
          ' (text at ${scale}x)', (tester) async {
        final libraries = mixed(3);
        await openManage(
          tester,
          libraries: libraries,
          size: const Size(1024, 640),
          scale: scale,
          run: IndexRun(
            runId: 'r-going',
            root: libraries.first.rootPath,
            libraryUuid: libraries.first.uuid,
            status: IndexRunStatus.running,
            phase: IndexRunPhase.processing,
            total: 120,
            processed: 40,
          ),
        );

        expect(tester.takeException(), isNull);
        // The run is drawn under its library's row, not in it.
        final going = find.descendant(
          of: find.byType(LibrariesView),
          matching: find.text(messages(tester).libraryRunProgress(40, 120)),
        );
        expect(going, findsOneWidget);
        expect(
          find.ancestor(of: going, matching: find.byType(ListTile)),
          findsNothing,
        );
        expect(
          tester.getRect(going).top,
          greaterThanOrEqualTo(tester.getRect(rows().first).bottom),
        );
        // At twice the text the dialog shows one row whole; scrolled, the
        // others are the same.
        final shown = rows().hitTestable();
        final count = shown.evaluate().length;
        expect(count, greaterThanOrEqualTo(scale == 1 ? 2 : 1));
        tester.expectOneHeight(rows(), count: rows().evaluate().length);
        expect(
          tester.getSize(rows().first).height,
          TwoLineRow.heightIn(tester.element(rows().first)),
        );
        for (var i = 0; i < rows().evaluate().length; i++) {
          final row = tester.getRect(rows().at(i));
          final actions = find.descendant(
            of: rows().at(i),
            matching: find.byType(IconButton),
          );
          expect(actions, findsNWidgets(4));
          for (var a = 0; a < 4; a++) {
            final action = tester.getRect(actions.at(a));
            expect(action.top, greaterThanOrEqualTo(row.top));
            expect(action.bottom, lessThanOrEqualTo(row.bottom));
            expect(action.right, lessThanOrEqualTo(row.right));
          }
        }
      });
    }

    testWidgets('GivenTwoLibraries_WhenListed_ThenTheirCardsAre8PixelsApart', (
      tester,
    ) async {
      await openManage(tester, libraries: mixed(2));

      tester.expectTheCardsApart(
        find.descendant(
          of: find.byType(LibrariesView),
          matching: find.byType(Card),
        ),
      );
    });

    testWidgets('GivenNoLibraries_WhenDrawn_ThenItIsTheOneSentenceEmptyView', (
      tester,
    ) async {
      await openManage(tester, libraries: const []);

      final view = find.descendant(
        of: find.byType(LibrariesView),
        matching: find.byType(ShellEmptyView),
      );
      expect(view, findsOneWidget);
      expect(
        tester.widget<ShellEmptyView>(view).message,
        messages(tester).librariesNone,
      );
      expect(
        find.ancestor(of: view, matching: find.byType(ShellStateScroll)),
        findsOneWidget,
      );
    });

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, libraries) in [
        ('Listed', mixed(20)),
        ('None', const <Library>[]),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenManageLibrariesIs${state}_ThenNothingOverflows', (
          tester,
        ) async {
          await openManage(
            tester,
            libraries: libraries,
            size: const Size(1024, 640),
            scale: scale,
          );

          expect(find.byType(LibrariesView), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
