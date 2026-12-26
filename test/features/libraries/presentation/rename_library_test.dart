import 'dart:async';

import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/domain/library_gateway.dart';
import 'package:alexandria_ui/core/failures/failure_messages.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/libraries/presentation/libraries_view.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_name_dialog.dart';
import 'package:alexandria_ui/features/libraries/presentation/rename_library.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/dialog_ways_out.dart';
import '../../../support/fake_index_gateway.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/in_memory_settings_store.dart';
import '../../../support/shell_harness.dart';

/// Renaming a library from anywhere that lists one.
void main() {
  const course = Library(uuid: 'lib-1', name: 'Course', rootPath: '/course');

  Future<FakeLibraryGateway> open(
    WidgetTester tester, {
    List<LibraryWrite> writeOutcomes = const [],
    FakeIndexGateway? indexGateway,
  }) async {
    final gateway = FakeLibraryGateway(libraries: const [course])
      ..writeOutcomes.addAll(writeOutcomes);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryGatewayProvider.overrideWithValue(gateway),
          if (indexGateway != null)
            indexGatewayProvider.overrideWithValue(indexGateway),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: const [Locale('en'), Locale('pt', 'BR')],
          home: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => unawaited(renameLibrary(context, ref, course)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    return gateway;
  }

  Finder confirm() => find.widgetWithText(FilledButton, 'Rename');

  testWidgets(
    'GivenALibrary_WhenRenameOpens_ThenItsNameIsPrefilledAndSelected',
    (tester) async {
      await open(tester);

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'Course');
      expect(
        field.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 6),
      );
    },
  );

  testWidgets('GivenABlankName_ThenConfirmIsDisabled', (tester) async {
    await open(tester);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();

    expect(tester.widget<FilledButton>(confirm()).onPressed, isNull);
  });

  testWidgets(
    'GivenANewName_WhenConfirmed_ThenTheRenameIsSentAndTheDialogCloses',
    (tester) async {
      final gateway = await open(tester);

      await tester.enterText(find.byType(TextField), '  Rust course ');
      await tester.pump();
      await tester.tap(confirm());
      await tester.pumpAndSettle();

      expect(gateway.renamedCalls.single, (uuid: 'lib-1', name: 'Rust course'));
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'GivenTheCoreRefuses_WhenConfirmed_ThenTheDialogStaysOpenShowingTheMessage',
    (tester) async {
      await open(
        tester,
        writeOutcomes: const [
          LibraryWrite.failed(
            failure: Failure.conflict(
              family: CoreStatusFamily.library,
              code: 6,
            ),
          ),
        ],
      );

      await tester.enterText(find.byType(TextField), 'Taken');
      await tester.pump();
      await tester.tap(confirm());
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(AlertDialog)),
      );
      expect(find.text(l10n.failureConflict), findsOneWidget);
    },
  );

  testWidgets('GivenARunInProgress_WhenRenamed_ThenTheRenameIsSent', (
    tester,
  ) async {
    // A rename touches the library's name, not its files, so a run walking
    // them is no reason to refuse it.
    final gateway = await open(
      tester,
      indexGateway: FakeIndexGateway()..readOutcomes = [runningRun()],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AlertDialog)),
    );
    await container
        .read(indexRunsControllerProvider.notifier)
        .follow('lib-1', 'run-1');

    await tester.enterText(find.byType(TextField), 'Renamed');
    await tester.pump();
    await tester.tap(confirm());
    await tester.pumpAndSettle();

    expect(gateway.renamedCalls, [(uuid: 'lib-1', name: 'Renamed')]);

    // Ends the poller the run started, so nothing is left ticking.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Through the application, from Manage libraries' row, as the owner does.
  group("drawn as Bifrost's dialog", () {
    const refusal = Failure.conflict(family: CoreStatusFamily.library, code: 6);
    const conflict = LibraryWrite.failed(failure: refusal);

    /// Opens the shell at [size], Manage libraries over it, and the rename
    /// dialog from [course]'s row.
    Future<FakeLibraryGateway> openFromTheShell(
      WidgetTester tester, {
      Size size = const Size(1280, 800),
      List<LibraryWrite> writeOutcomes = const [],
    }) async {
      final gateway = FakeLibraryGateway(libraries: const [course])
        ..writeOutcomes.addAll(writeOutcomes);
      await tester.pumpShell(
        surfaceSize: size,
        settings: InMemorySettingsStore(rechecksAtStartup: false),
        extraOverrides: <Override>[
          libraryGatewayProvider.overrideWithValue(gateway),
          indexGatewayProvider.overrideWithValue(FakeIndexGateway()),
        ],
      );
      await tester.openLibrariesPage();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(LibrariesView)),
      );
      await tester.tap(
        find.descendant(
          of: find.byType(LibrariesView),
          matching: find.byTooltip(l10n.libraryRenameEntry),
        ),
      );
      await tester.pumpAndSettle();

      return gateway;
    }

    AppLocalizations messages(WidgetTester tester) =>
        AppLocalizations.of(tester.element(find.byType(LibraryNameDialog)));

    Finder theDialog() => find.descendant(
      of: find.byType(LibraryNameDialog),
      matching: find.byType(AlertDialog),
    );

    Finder surface() =>
        find.descendant(of: theDialog(), matching: find.byType(Material)).first;

    Finder inDialog(Finder finder) =>
        find.descendant(of: find.byType(LibraryNameDialog), matching: finder);

    testWidgets('GivenTheLibraryNameDialogFromRename_WhenOpened'
        '_ThenItIsAnAlertDialog560WideWithItsFieldFocused', (tester) async {
      await openFromTheShell(tester);

      expect(theDialog(), findsOneWidget);
      expect(
        (tester.widget<AlertDialog>(theDialog()).title! as Text).data,
        messages(tester).libraryRename,
      );
      expect(tester.getSize(surface()).width, BifrostSizes.dialogMax);
      expect(
        fieldHasTheFocus(tester, inDialog(find.byType(TextField))),
        isTrue,
      );
    });

    testWidgets('GivenTheCoreRefuses_WhenConfirmed'
        '_ThenTheRefusalIsAFailuresLine', (tester) async {
      await openFromTheShell(tester, writeOutcomes: const [conflict]);

      await tester.enterText(inDialog(find.byType(TextField)), 'Taken');
      await tester.pump();
      await tester.tap(inDialog(find.widgetWithText(FilledButton, 'Rename')));
      await tester.pumpAndSettle();

      tester.expectAFailuresLine(
        LibraryNameDialog,
        refusal.localizedMessage(messages(tester)),
      );
    });

    // The plan's global constraint: the minimum window, text at 1.5× and 2×,
    // with the refusal showing.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
          '_WhenTheLibraryNameDialogIsOpen_ThenNothingOverflows', (
        tester,
      ) async {
        scaleTheText(tester, scale);
        await openFromTheShell(
          tester,
          size: Breakpoint.minimumWindowSize,
          writeOutcomes: const [conflict],
        );
        await tester.enterText(inDialog(find.byType(TextField)), 'Taken');
        await tester.pump();
        await tester.tap(inDialog(find.widgetWithText(FilledButton, 'Rename')));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final window = Offset.zero & Breakpoint.minimumWindowSize;
        final dialog = tester.getRect(surface());
        expect(dialog.top, greaterThanOrEqualTo(window.top));
        expect(dialog.bottom, lessThanOrEqualTo(window.bottom));
        for (final action in [
          inDialog(find.widgetWithText(TextButton, messages(tester).cancel)),
          inDialog(find.widgetWithText(FilledButton, 'Rename')),
        ]) {
          final rect = tester.getRect(action);
          expect(rect.bottom, lessThanOrEqualTo(window.bottom));
          expect(rect.right, lessThanOrEqualTo(window.right));
        }
      });
    }

    // Review Focus 5: every way out renames nothing, as before.
    for (final way in [...WayOut.values, null]) {
      final by = way?.label ?? 'Cancel';
      testWidgets('GivenTheRenameDialog_WhenLeftBy$by'
          '_ThenItClosesAndNothingIsRenamed', (tester) async {
        final gateway = await openFromTheShell(tester);
        await tester.enterText(inDialog(find.byType(TextField)), 'Lectures');
        await tester.pump();

        if (way == null) {
          await tester.tap(
            inDialog(find.widgetWithText(TextButton, messages(tester).cancel)),
          );
          await tester.pumpAndSettle();
        } else {
          await leaveBy(tester, way);
        }

        expect(find.byType(LibraryNameDialog), findsNothing);
        expect(gateway.renamedCalls, isEmpty);
        // Back on Manage libraries, which stays open.
        expect(find.byType(LibrariesView), findsOneWidget);
      });
    }
  });
}
