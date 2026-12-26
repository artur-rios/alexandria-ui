import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
import 'package:alexandria_ui/features/lifecycle/domain/file_hold.dart';
import 'package:alexandria_ui/features/lifecycle/domain/lifecycle_gateway.dart';
import 'package:alexandria_ui/features/lifecycle/presentation/delete_record_button.dart';
import 'package:alexandria_ui/features/organization/domain/bookmark.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/confirmation_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/dialog_ways_out.dart';
import '../../../support/fake_bookmarks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_lifecycle_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';

/// A [FileHold] a test can put on a file (UC-33 AF-04).
class _StubHold implements FileHold {
  _StubHold(this._uuid);

  final String _uuid;

  /// Whether it was let go of.
  bool released = false;

  @override
  bool holds(String uuid) => uuid == _uuid;

  @override
  Future<void> release() async => released = true;
}

/// Deleting an item (UC-33, FR-LC-01, FR-LC-02, FR-LC-09).
void main() {
  const bookUuid = 'b1a2b3c4-5d6e-4f70-8912-a3b4c5d6e7f8';

  final book = aFile(
    uuid: bookUuid,
    name: 'Solaris.epub',
    type: FileType.document,
  );

  const bookmark = Bookmark(
    uuid: 'bm-1',
    url: 'https://example.org/notes',
    title: 'Notes',
  );

  /// Signs in and opens the book's detail view (main flow step 1).
  Future<({ProviderContainer container, FakeLifecycleGateway lifecycle})>
  openDetails(
    WidgetTester tester, {
    List<LifecycleWrite> outcomes = const [],
    List<FileHold>? holds,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    final catalog = FakeCatalogGateway(
      listings: {
        FileType.document: loadedDetails([book]),
      },
    );
    catalog.details[bookUuid] = FileDetailsOutcome.read(
      details: FileDetails(file: book, metadata: const {}),
    );

    final lifecycle = FakeLifecycleGateway()..outcomes.addAll(outcomes);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: const Size(1440, 1000),
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        lifecycleGatewayProvider.overrideWithValue(lifecycle),
        if (holds != null) fileHoldsProvider.overrideWithValue(holds),
      ],
    );

    await tester.openFolderHolding(FileType.document);
    await openDetailsOf(tester, 'Solaris.epub');
    await tester.pumpAndSettle();

    return (container: container, lifecycle: lifecycle);
  }

  /// Signs in and opens the bookmarks area.
  Future<({ProviderContainer container, FakeLifecycleGateway lifecycle})>
  openBookmarks(WidgetTester tester) async {
    final lifecycle = FakeLifecycleGateway();

    final container = await tester.pumpShell(
      surfaceSize: const Size(1440, 1000),
      extraOverrides: <Override>[
        bookmarkGatewayProvider.overrideWithValue(
          FakeBookmarkGateway(bookmarks: const [bookmark]),
        ),
        lifecycleGatewayProvider.overrideWithValue(lifecycle),
      ],
    );

    await tester.goTo(const BookmarksDestination());

    return (container: container, lifecycle: lifecycle);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(ConfirmationDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('the main flow', () {
    // Steps 1 and 2.
    testWidgets('GivenAFile_WhenADeleteIsAsked_ThenTheOwnerIsAskedFirst', (
      tester,
    ) async {
      final opened = await openDetails(tester);

      await tester.tap(find.text(messages(tester).deleteFile).last);
      await tester.pumpAndSettle();

      expect(find.byType(ConfirmationDialog), findsOneWidget);
      expect(
        find.text(messages(tester).deleteFileMessage('Solaris.epub')),
        findsOneWidget,
      );
      // FR-LC-01: the on-disk promise is stated, not implied.
      expect(find.text(messages(tester).deleteFileOnDisk), findsOneWidget);
      expect(opened.lifecycle.deletedFiles, isEmpty);
    });

    // Steps 3 to 6.
    testWidgets('GivenTheConfirmation_WhenItIsAccepted_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openDetails(tester);

      await tester.tap(find.text(messages(tester).deleteFile).last);
      await tester.pumpAndSettle();
      await confirm(tester);

      expect(opened.lifecycle.deletedFiles, [bookUuid]);
    });

    testWidgets('GivenABookmark_WhenItIsDeleted_ThenTheCoreIsCalled', (
      tester,
    ) async {
      final opened = await openBookmarks(tester);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();

      expect(
        find.text(messages(tester).deleteBookmarkMessage('Notes')),
        findsOneWidget,
      );
      // A bookmark has no file on disk, so the dialog says nothing about one.
      expect(find.text(messages(tester).deleteFileOnDisk), findsNothing);

      await confirm(tester);

      expect(opened.lifecycle.deletedBookmarks, ['bm-1']);
    });
  });

  // Decision 19: both delete something, so both confirm in the error colours.
  group('the confirmation', () {
    bool isDestructive(WidgetTester tester) => tester
        .widget<ConfirmationDialog>(find.byType(ConfirmationDialog))
        .destructive;

    testWidgets(
      'GivenAFile_WhenItsDeleteIsAsked_ThenTheConfirmationIsDestructive',
      (tester) async {
        await openDetails(tester);

        await tester.tap(find.text(messages(tester).deleteFile).last);
        await tester.pumpAndSettle();

        expect(isDestructive(tester), isTrue);
      },
    );

    testWidgets(
      'GivenAFile_WhenItsDeleteIsAsked_ThenTheNoticeOnDiskIsAReassurance',
      (tester) async {
        // The file on disk is not affected: said as a reassurance, not a failure.
        await openDetails(tester);

        await tester.tap(find.text(messages(tester).deleteFile).last);
        await tester.pumpAndSettle();

        final notice = tester
            .widget<ConfirmationDialog>(find.byType(ConfirmationDialog))
            .fileOnDiskNotice!;
        expect(notice.words, messages(tester).deleteFileOnDisk);
        expect(notice.kind, NoticeKind.reassurance);
      },
    );

    testWidgets(
      'GivenABookmark_WhenItsDeleteIsAsked_ThenTheConfirmationIsDestructive',
      (tester) async {
        await openBookmarks(tester);

        await tester.tap(find.byIcon(Icons.delete_outline));
        await tester.pumpAndSettle();

        expect(isDestructive(tester), isTrue);
      },
    );
  });

  // AF-01: the owner cancels.
  group('a deletion the owner changes their mind about', () {
    // Review Focus 5: a question left without an answer is a no.
    for (final way in WayOut.values) {
      testWidgets('GivenAConfirmationOfAFilesDeletion_WhenLeftByThe${way.label}'
          '_ThenTheAnswerIsNo', (tester) async {
        final opened = await openDetails(tester);

        await tester.tap(find.text(messages(tester).deleteFile).last);
        await tester.pumpAndSettle();
        await leaveBy(tester, way);

        expect(find.byType(ConfirmationDialog), findsNothing);
        expect(opened.lifecycle.deletedFiles, isEmpty);
        // The file is still there, its details still open on it.
        expect(find.byType(FileDetailsView), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(FileDetailsView),
            matching: find.text(messages(tester).deleteFile),
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('GivenTheConfirmation_WhenItIsDeclined_ThenNothingChanges', (
      tester,
    ) async {
      final opened = await openDetails(tester);

      await tester.tap(find.text(messages(tester).deleteFile).last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(TextButton),
        ),
      );
      await tester.pumpAndSettle();

      expect(opened.lifecycle.deletedFiles, isEmpty);
    });
  });

  // AF-02 and AF-03: the core has it deleted already, or not at all.
  group('a record the core will not delete', () {
    for (final (label, failure, message) in [
      (
        'AlreadyDeleted',
        const Failure.invalidState(
          family: CoreStatusFamily.file,
          code: FILE_ERR_INVALID_STATE,
        ),
        'deleteAlreadyDeleted',
      ),
      (
        'Gone',
        const Failure.notFound(
          family: CoreStatusFamily.file,
          code: FILE_ERR_NOT_FOUND,
        ),
        'deleteNotFound',
      ),
    ]) {
      testWidgets('GivenItIs${label}_WhenItIsDeleted_ThenTheOwnerIsTold', (
        tester,
      ) async {
        await openDetails(
          tester,
          outcomes: [LifecycleWrite.failed(failure: failure)],
        );

        await tester.tap(find.text(messages(tester).deleteFile).last);
        await tester.pumpAndSettle();
        await confirm(tester);

        expect(
          find.text(switch (message) {
            'deleteAlreadyDeleted' => messages(tester).deleteAlreadyDeleted,
            _ => messages(tester).deleteNotFound,
          }),
          findsOneWidget,
        );
      });

      testWidgets('GivenItIs${label}_WhenItIsDeleted'
          '_ThenTheAnswerIsAnErrorIconBesideItsWords', (tester) async {
        await openDetails(
          tester,
          outcomes: [LifecycleWrite.failed(failure: failure)],
        );

        await tester.tap(find.text(messages(tester).deleteFile).last);
        await tester.pumpAndSettle();
        await confirm(tester);

        tester.expectAFailuresLine(
          DeletionNoticeBar,
          message == 'deleteAlreadyDeleted'
              ? messages(tester).deleteAlreadyDeleted
              : messages(tester).deleteNotFound,
        );
      });
    }
  });

  // AF-04: something has the file open.
  group('a file something has open', () {
    testWidgets('GivenItIsOpen_WhenADeleteIsAsked_ThenTheOwnerIsWarned', (
      tester,
    ) async {
      await openDetails(tester, holds: [_StubHold(bookUuid)]);

      await tester.tap(find.text(messages(tester).deleteFile).last);
      await tester.pumpAndSettle();

      expect(
        find.textContaining(messages(tester).deleteFileInUse),
        findsOneWidget,
      );
    });

    testWidgets('GivenItIsOpen_WhenTheDeleteIsConfirmed_ThenItIsLetGoOf', (
      tester,
    ) async {
      final hold = _StubHold(bookUuid);
      final opened = await openDetails(tester, holds: [hold]);

      await tester.tap(find.text(messages(tester).deleteFile).last);
      await tester.pumpAndSettle();
      await confirm(tester);

      expect(hold.released, isTrue);
      expect(opened.lifecycle.deletedFiles, [bookUuid]);
    });

    testWidgets('GivenNothingHasIt_WhenADeleteIsAsked_ThenNoWarningIsShown', (
      tester,
    ) async {
      await openDetails(tester, holds: [_StubHold('another-uuid')]);

      await tester.tap(find.text(messages(tester).deleteFile).last);
      await tester.pumpAndSettle();

      expect(
        find.textContaining(messages(tester).deleteFileInUse),
        findsNothing,
      );
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheConfirmationOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openDetails(tester, themeMode: themeMode);

          await tester.tap(find.text(messages(tester).deleteFile).last);
          await tester.pumpAndSettle();

          expect(
            Theme.of(
              tester.element(find.byType(ConfirmationDialog)),
            ).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenADeleteFails_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openDetails(
            tester,
            locale: locale,
            outcomes: const [
              LifecycleWrite.failed(
                failure: Failure.notFound(
                  family: CoreStatusFamily.file,
                  code: FILE_ERR_NOT_FOUND,
                ),
              ),
            ],
            holds: [_StubHold(bookUuid)],
          );

          await tester.tap(find.text(messages(tester).deleteFile).last);
          await tester.pumpAndSettle();
          await confirm(tester);

          expect(
            find.textContaining(RegExp('delete[A-Z]'), findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });
}
