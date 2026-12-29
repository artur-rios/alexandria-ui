import 'dart:async';

import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/features/shell/domain/app_activity.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/failures/failure_messages.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
import 'package:alexandria_ui/features/editing/domain/text_content_gateway.dart';
import 'package:alexandria_ui/features/editing/presentation/text_editor_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_text_content_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';
import '../../../support/viewer_checks.dart';

/// Editing a Markdown or text file (UC-18, FR-ME-06 … FR-ME-10).
void main() {
  const uuid = '4c2b9e10-7d3a-4b62-8e15-2f6a9c0d3b41';
  const originalContent = '# Notes\n\nSomething.';

  // No content hash, which is what indexing leaves on a file nobody has
  // edited: what says whether it changed on disk is its size and mtime.
  FileDetails aNote({int sizeBytes = 120, bool isDeleted = false}) =>
      FileDetails(
        file: aFile(
          uuid: uuid,
          name: 'Notes.md',
          type: FileType.text,
          contentHash: '',
          sizeBytes: sizeBytes,
          mtime: DateTime.utc(2026, 8, 23, 9),
        ),
        metadata: const {},
        isDeleted: isDeleted,
      );

  /// Opens a library folder holding the note, and opens the editor on it.
  Future<(ProviderContainer, FakeTextContentGateway, FakeCatalogGateway)>
  openEditor(
    WidgetTester tester, {
    FileDetails? details,
    List<TextContentWrite> writeOutcomes = const [],
    List<TextContentRead> readOutcomes = const [],
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size surfaceSize = const Size(1440, 1000),
    FakeTextContentGateway? gateway,
    bool openIt = true,
    bool settle = true,
  }) async {
    final loaded = details ?? aNote();
    final catalog = FakeCatalogGateway(
      listings: {
        FileType.text: loadedDetails([loaded.file]),
      },
    );
    catalog.details[uuid] = FileDetailsOutcome.read(details: loaded);

    final content = (gateway ?? FakeTextContentGateway())
      ..writeOutcomes.addAll(writeOutcomes)
      ..readOutcomes.addAll(readOutcomes);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: surfaceSize,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        textContentGatewayProvider.overrideWithValue(content),
      ],
    );

    await tester.openFolderHolding(FileType.text);
    await openDetailsOf(tester, 'Notes.md');
    await tester.pumpAndSettle();

    if (openIt && !loaded.isDeleted) {
      // Below the details' fold in a small window with large text.
      await tester.ensureVisible(find.byIcon(Icons.edit_note_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.edit_note_outlined));
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        // An editor still reading shows a spinner, which never settles.
        await tester.pump();
      }
    }

    return (container, content, catalog);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  /// The editor's own field. Scoped, because the shell behind the full-screen
  /// dialog still holds the catalog search.
  final editorField = find.descendant(
    of: find.byType(TextEditorScreen),
    matching: find.byType(TextField),
  );

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.byType(TextEditorScreen),
        matching: find.byType(TextField),
      ),
      text,
    );
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(
      find.widgetWithText(FilledButton, messages(tester).editorSave).first,
    );
    await tester.pumpAndSettle();
  }

  group('saving from the keyboard (FR-UX-11)', () {
    testWidgets('GivenEditedContent_WhenControlSIsPressed_ThenItIsWritten', (
      tester,
    ) async {
      // Save is the editor's primary action, and the owner's hands are on the
      // keyboard: reaching it meant tabbing out of the field they were typing
      // in.
      final (_, content, _) = await openEditor(tester);
      await type(tester, 'edited');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      expect(content.writes.map((write) => write.content), ['edited']);
    });

    testWidgets(
      'GivenUnchangedContent_WhenControlSIsPressed_ThenNothingIsWritten',
      (tester) async {
        // AF-01 holds for the shortcut exactly as it holds for the button.
        final (_, content, _) = await openEditor(tester);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
        await tester.pumpAndSettle();

        expect(content.writes, isEmpty);
      },
    );
  });

  group('the main flow', () {
    testWidgets('GivenATextFile_WhenItsDetailsOpen_ThenEditingIsOffered', (
      tester,
    ) async {
      await openEditor(tester, openIt: false);

      expect(find.byIcon(Icons.edit_note_outlined), findsOneWidget);
    });

    testWidgets('GivenAnImageFile_WhenItsDetailsOpen_ThenEditingIsNotOffered', (
      tester,
    ) async {
      // BR-06 and BR-09: this application writes text content, not media.
      // The dialog is opened directly, the same way the application's own
      // `FileDetailsView.show` is called.
      final image = aFile(
        uuid: 'cover',
        name: 'cover.png',
        type: FileType.image,
      );
      final catalog = FakeCatalogGateway(
        listings: {
          FileType.image: loadedDetails([image]),
        },
      );
      catalog.details[image.uuid] = FileDetailsOutcome.read(
        details: FileDetails(file: image),
      );

      await tester.pumpShell(
        surfaceSize: const Size(1440, 1000),
        extraOverrides: <Override>[
          catalogGatewayProvider.overrideWithValue(catalog),
        ],
      );
      final element = tester.element(find.byType(ShellScreen));
      unawaited(
        FileDetailsView.show(element, element as WidgetRef, image.uuid),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.edit_note_outlined), findsNothing);
    });

    // Step 2: the content comes through the core (FR-ME-06).
    testWidgets(
      'GivenTheEditorOpens_WhenItLoads_ThenTheContentIsReadThroughTheCore',
      (tester) async {
        final (_, content, _) = await openEditor(tester);

        expect(content.reads, [uuid]);
        expect(
          find.descendant(
            of: find.byType(TextEditorScreen),
            matching: find.text(originalContent),
          ),
          findsWidgets,
        );
      },
    );

    // Step 3: the source alongside a rendered preview (FR-ME-07).
    testWidgets(
      'GivenTheEditorIsOpen_WhenItIsShown_ThenThePreviewIsBesideTheSource',
      (tester) async {
        await openEditor(tester);

        expect(editorField, findsOneWidget);
        expect(find.byType(Markdown), findsOneWidget);
      },
    );

    // Step 4: the preview follows as they type.
    testWidgets(
      'GivenTheOwnerTypes_WhenTheContentChanges_ThenThePreviewFollows',
      (tester) async {
        await openEditor(tester);

        await type(tester, '# Changed');

        expect(
          tester.widget<Markdown>(find.byType(Markdown)).data,
          '# Changed',
        );
      },
    );

    testWidgets('GivenAnEdit_WhenItIsSaved_ThenItGoesThroughTheCore', (
      tester,
    ) async {
      final (_, content, _) = await openEditor(tester);

      await type(tester, '# Changed');
      await save(tester);

      expect(content.writes, hasLength(1));
      expect(content.writes.single.content, '# Changed');
      expect(content.writes.single.uuid, uuid);
    });

    testWidgets('GivenASavedEdit_WhenTheCoreWritesIt_ThenNothingIsUnsaved', (
      tester,
    ) async {
      final (container, _, _) = await openEditor(tester);

      await type(tester, '# Changed');
      await save(tester);

      expect(container.read(textEditorControllerProvider).isDirty, isFalse);
      expect(find.text(messages(tester).editorUnsaved), findsNothing);
    });

    testWidgets('GivenAnEdit_WhenItIsUnsaved_ThenTheEditorSaysSo', (
      tester,
    ) async {
      await openEditor(tester);

      await type(tester, '# Changed');

      expect(find.text(messages(tester).editorUnsaved), findsOneWidget);
    });

    testWidgets('GivenACleanEditor_WhenItIsClosed_ThenItClosesWithoutAsking', (
      tester,
    ) async {
      await openEditor(tester);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(TextEditorScreen), findsNothing);
    });
  });

  // AF-01: the content is unchanged.
  group('nothing to save', () {
    testWidgets('GivenUnchangedContent_WhenSaved_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final (_, content, _) = await openEditor(tester);

      await save(tester);

      expect(content.writes, isEmpty);
    });

    testWidgets('GivenUnchangedContent_WhenSaved_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openEditor(tester);

      await save(tester);

      expect(find.text(messages(tester).editorNothingToSave), findsOneWidget);
    });

    // Typing and undoing is not a change either.
    testWidgets('GivenAnEditThatWasUndone_WhenSaved_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final (_, content, _) = await openEditor(tester);

      await type(tester, '# Changed');
      await type(tester, originalContent);
      await save(tester);

      expect(content.writes, isEmpty);
    });
  });

  // AF-02: leaving with unsaved changes.
  group('leaving with unsaved changes', () {
    testWidgets('GivenUnsavedChanges_WhenTheEditorIsClosed_ThenItAsksFirst', (
      tester,
    ) async {
      await openEditor(tester);

      await type(tester, '# Changed');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(TextEditorScreen), findsOneWidget);
      expect(find.text(messages(tester).editorLeaveUnsaved), findsOneWidget);
    });

    testWidgets('GivenTheWarning_WhenTheOwnerCancels_ThenTheEditorStaysOpen', (
      tester,
    ) async {
      await openEditor(tester);

      await type(tester, '# Changed');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      await tester.tap(find.text(messages(tester).cancel));
      await tester.pumpAndSettle();

      expect(find.byType(TextEditorScreen), findsOneWidget);
      expect(find.text(messages(tester).editorLeaveUnsaved), findsNothing);
    });

    testWidgets(
      'GivenTheWarning_WhenTheOwnerDiscards_ThenTheEditorClosesUnsaved',
      (tester) async {
        final (_, content, _) = await openEditor(tester);

        await type(tester, '# Changed');
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        await tester.tap(find.text(messages(tester).editorDiscard));
        await tester.pumpAndSettle();

        expect(find.byType(TextEditorScreen), findsNothing);
        expect(content.writes, isEmpty);
      },
    );

    testWidgets('GivenTheWarning_WhenTheOwnerSaves_ThenItIsWrittenAndClosed', (
      tester,
    ) async {
      final (_, content, _) = await openEditor(tester);

      await type(tester, '# Changed');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      await tester.tap(find.text(messages(tester).editorSaveAndClose));
      await tester.pumpAndSettle();

      expect(content.writes.single.content, '# Changed');
      expect(find.byType(TextEditorScreen), findsNothing);
    });
  });

  // AF-03 and FR-ME-10: a disk failure on write.
  group('a write the disk refused', () {
    const diskFailure = TextContentWrite.failed(
      failure: Failure.disk(family: CoreStatusFamily.file, code: FILE_ERR_DISK),
    );

    testWidgets(
      'GivenADiskFailure_WhenItIsReported_ThenTheContentIsUntouched',
      (tester) async {
        final (container, _, _) = await openEditor(
          tester,
          writeOutcomes: const [diskFailure],
        );

        await type(tester, '# Changed');
        await save(tester);

        expect(
          container.read(textEditorControllerProvider).content,
          '# Changed',
        );
        expect(
          tester.widget<Markdown>(find.byType(Markdown)).data,
          '# Changed',
        );
      },
    );

    testWidgets('GivenADiskFailure_WhenItIsReported_ThenItIsStillUnsaved', (
      tester,
    ) async {
      final (container, _, _) = await openEditor(
        tester,
        writeOutcomes: const [diskFailure],
      );

      await type(tester, '# Changed');
      await save(tester);

      expect(container.read(textEditorControllerProvider).isDirty, isTrue);
      expect(find.text(messages(tester).editorUnsaved), findsOneWidget);
    });

    testWidgets('GivenADiskFailure_WhenTheOwnerRetries_ThenItIsWritten', (
      tester,
    ) async {
      final (_, content, _) = await openEditor(
        tester,
        writeOutcomes: const [diskFailure],
      );

      await type(tester, '# Changed');
      await save(tester);
      await save(tester);

      expect(content.writes, hasLength(2));
    });
  });

  // AF-04: the core reports the file as not found.
  group('a record the core no longer has', () {
    const gone = TextContentWrite.failed(
      failure: Failure.notFound(
        family: CoreStatusFamily.file,
        code: FILE_ERR_NOT_FOUND,
      ),
    );

    testWidgets('GivenTheRecordIsGone_WhenSaving_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openEditor(tester, writeOutcomes: const [gone]);

      await type(tester, '# Changed');
      await save(tester);

      expect(find.text(messages(tester).editorRecordGone), findsOneWidget);
    });

    // Nothing typed is lost silently.
    testWidgets('GivenTheRecordIsGone_WhenSaving_ThenTheContentStaysOnScreen', (
      tester,
    ) async {
      final (container, _, _) = await openEditor(
        tester,
        writeOutcomes: const [gone],
      );

      await type(tester, '# Changed');
      await save(tester);

      expect(find.byType(TextEditorScreen), findsOneWidget);
      expect(container.read(textEditorControllerProvider).content, '# Changed');
    });

    testWidgets(
      'GivenTheMessage_WhenItIsDismissed_ThenTheContentIsStillThere',
      (tester) async {
        final (container, _, _) = await openEditor(
          tester,
          writeOutcomes: const [gone],
        );

        await type(tester, '# Changed');
        await save(tester);
        await tester.tap(find.text(messages(tester).editorDismiss));
        await tester.pumpAndSettle();

        expect(
          container.read(textEditorControllerProvider).content,
          '# Changed',
        );
        expect(find.byType(TextEditorScreen), findsOneWidget);
      },
    );
  });

  // AF-05: the file changed on disk since it was loaded.
  group('a file that changed underneath', () {
    /// Opens the editor, then has the catalog report a different size — which
    /// is what somebody else writing the file looks like from here.
    Future<(ProviderContainer, FakeTextContentGateway)> withDiskChange(
      WidgetTester tester,
    ) async {
      final (container, content, catalog) = await openEditor(tester);

      catalog.details[uuid] = FileDetailsOutcome.read(
        details: aNote(sizeBytes: 340),
      );

      return (container, content);
    }

    testWidgets('GivenTheFileChangedOnDisk_WhenSaving_ThenTheOwnerIsWarned', (
      tester,
    ) async {
      await withDiskChange(tester);

      await type(tester, '# Mine');
      await save(tester);

      expect(find.text(messages(tester).editorChangedOnDisk), findsOneWidget);
    });

    testWidgets('GivenTheWarning_WhenItIsShown_ThenNothingWasWritten', (
      tester,
    ) async {
      final (_, content) = await withDiskChange(tester);

      await type(tester, '# Mine');
      await save(tester);

      expect(content.writes, isEmpty);
    });

    testWidgets(
      'GivenTheWarning_WhenTheOwnerOverwrites_ThenTheirContentIsWritten',
      (tester) async {
        final (_, content) = await withDiskChange(tester);

        await type(tester, '# Mine');
        await save(tester);
        await tester.tap(find.text(messages(tester).editorOverwrite));
        await tester.pumpAndSettle();

        expect(content.writes.single.content, '# Mine');
      },
    );

    testWidgets(
      'GivenTheWarning_WhenTheOwnerReloads_ThenTheDisksContentIsShown',
      (tester) async {
        final (container, content) = await withDiskChange(tester);
        content.content = '# Theirs';

        await type(tester, '# Mine');
        await save(tester);
        await tester.tap(find.text(messages(tester).editorReload));
        await tester.pumpAndSettle();

        expect(
          container.read(textEditorControllerProvider).content,
          '# Theirs',
        );
        expect(container.read(textEditorControllerProvider).isDirty, isFalse);
      },
    );

    // An unchanged stamp is not a conflict, so nothing stands in the way.
    testWidgets('GivenTheFileIsUntouched_WhenSaving_ThenNoWarningIsShown', (
      tester,
    ) async {
      final (_, content, _) = await openEditor(tester);

      await type(tester, '# Mine');
      await save(tester);

      expect(content.writes, hasLength(1));
    });
  });

  // The editor is the one activity that can hold unsaved changes, and closing
  // for an update asks about them.
  group('closing for an update with the editor open', () {
    testWidgets(
      'GivenUnsavedChanges_WhenTheActivitiesAreAsked_ThenTheyAreReported',
      (tester) async {
        final (container, _, _) = await openEditor(tester);

        await type(tester, '# Changed');

        expect(
          container.read(appActivitiesProvider).holdUnsavedChanges,
          isTrue,
        );
      },
    );

    testWidgets(
      'GivenACleanEditor_WhenTheActivitiesAreAsked_ThenNothingIsReported',
      (tester) async {
        final (container, _, _) = await openEditor(tester);

        expect(
          container.read(appActivitiesProvider).holdUnsavedChanges,
          isFalse,
        );
      },
    );
  });

  group('the content could not be read', () {
    testWidgets('GivenTheCoreRefusesTheRead_WhenTheEditorOpens_ThenItSaysSo', (
      tester,
    ) async {
      await openEditor(
        tester,
        readOutcomes: const [
          TextContentRead.failed(
            failure: Failure.disk(
              family: CoreStatusFamily.file,
              code: FILE_ERR_DISK,
            ),
          ),
        ],
      );

      expect(find.text(messages(tester).editorCouldNotRead), findsOneWidget);
      expect(editorField, findsNothing);
    });
  });

  group('breakpoints, themes, and languages', () {
    // FR-UX-02: the preview is not dropped at the narrow tier, it moves below.
    testWidgets('GivenACompactWindow_WhenTheEditorOpens_ThenBothPanesRemain', (
      tester,
    ) async {
      await openEditor(tester, surfaceSize: const Size(700, 800));

      expect(editorField, findsOneWidget);
      expect(find.byType(Markdown), findsOneWidget);
    });

    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheEditorOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openEditor(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(TextEditorScreen))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheEditorOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openEditor(tester, locale: locale);

          await type(tester, '# Changed');
          await tester.tap(find.byIcon(Icons.close));
          await tester.pumpAndSettle();

          // A key renders as its own camelCase name; an English sentence
          // that happens to contain the word "editor" does not.
          expect(
            find.textContaining(RegExp('editor[A-Z]'), findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    /// Why the disk refused a write (AF-03).
    const writeRefused = Failure.disk(
      family: CoreStatusFamily.file,
      code: FILE_ERR_DISK,
    );

    /// What the disk answers when it refuses a write.
    const diskFailure = TextContentWrite.failed(failure: writeRefused);

    /// What the core answers when the record is gone (AF-04).
    const gone = TextContentWrite.failed(
      failure: Failure.notFound(
        family: CoreStatusFamily.file,
        code: FILE_ERR_NOT_FOUND,
      ),
    );

    Finder inEditor(Finder finder) =>
        find.descendant(of: find.byType(TextEditorScreen), matching: finder);

    /// The colour the label of the button of [type] saying [label] is drawn
    /// in.
    Color labelOf(WidgetTester tester, Type type, String label) =>
        tester.wordsColourOf(
          find.descendant(
            of: inEditor(find.widgetWithText(type, label)),
            matching: find.text(label),
          ),
        );

    /// The colour the button of [type] saying [label] is filled with.
    Color? fillOf(WidgetTester tester, Type type, String label) => tester
        .widget<Material>(
          find
              .descendant(
                of: inEditor(find.widgetWithText(type, label)),
                matching: find.byType(Material),
              )
              .first,
        )
        .color;

    BifrostColors colours(WidgetTester tester) =>
        BifrostColors.of(tester.element(find.byType(TextEditorScreen)));

    /// Opens the editor with the leaving question asked.
    Future<void> leaveUnsaved(WidgetTester tester, {Size? size}) async {
      await openEditor(tester, surfaceSize: size ?? const Size(1440, 1000));
      await type(tester, '# Changed');
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
    }

    /// Opens the editor with the changed-on-disk question asked.
    Future<void> changedOnDisk(WidgetTester tester, {Size? size}) async {
      final (_, _, catalog) = await openEditor(
        tester,
        surfaceSize: size ?? const Size(1440, 1000),
      );
      catalog.details[uuid] = FileDetailsOutcome.read(
        details: aNote(sizeBytes: 340),
      );
      await type(tester, '# Mine');
      await save(tester);
    }

    // The source's text and the preview's content start and end on the page
    // inset, as the bar's close glyph and the banners do: at the window's
    // edges, and on both sides of the divider when the panes stand side by
    // side.
    for (final (width, split) in [
      (1024.0, 'Stacked'),
      (1440.0, 'SideBySide'),
    ]) {
      testWidgets('GivenTheEditorInAWindow${width.toInt()}Wide_WhenDrawn'
          '_ThenItsPanes${split}StartAndEndOnThePageInset', (tester) async {
        await openEditor(tester, surfaceSize: Size(width, 900));

        final inset = tester
            .element(find.byType(TextEditorScreen))
            .bifrostPageInset;
        final closeGlyph = tester.getRect(
          inEditor(
            find.descendant(
              of: find.byType(AppBar),
              matching: find.byIcon(Icons.close),
            ),
          ),
        );
        final text = tester.getRect(
          find.descendant(of: editorField, matching: find.byType(EditableText)),
        );
        // A block of the preview spans its content's width.
        final preview = tester.getRect(
          inEditor(
            find.descendant(
              of: find.byType(Markdown),
              matching: find.byType(Wrap),
            ),
          ).first,
        );

        expect(text.left, closeGlyph.left, reason: "the source's text");
        expect(text.left, inset);
        expect(preview.right, width - inset, reason: "the preview's end");
        if (split == 'Stacked') {
          expect(preview.left, inset, reason: "the preview's start");
          expect(text.right, width - inset, reason: "the source's end");
        } else {
          final divider = tester.getRect(
            inEditor(find.byType(VerticalDivider)),
          );
          expect(text.right, divider.left - inset, reason: "the source's end");
          expect(
            preview.left,
            divider.right + inset,
            reason: "the preview's start",
          );
        }
      });
    }

    testWidgets('GivenTheEditor_WhenDrawn_ThenItsSourceIsSetInBifrostsMono', (
      tester,
    ) async {
      await openEditor(tester);

      final style = tester
          .widget<EditableText>(
            find.descendant(
              of: editorField,
              matching: find.byType(EditableText),
            ),
          )
          .style;
      expect(style.fontFamily, BifrostTextStyles.mono.fontFamily);
      expect(style.fontSize, BifrostTextStyles.mono.fontSize);
      expect(style.height, BifrostTextStyles.mono.height);
      expect(style.color, colours(tester).text);
    });

    // The source pane is the page's content, not a field in a form: it
    // draws no outline, focused or not, enabled or not.
    testWidgets(
      'GivenTheEditorsSourceFocused_WhenDrawn_ThenThePaneDrawsNoOutlineInAnyState',
      (tester) async {
        await openEditor(tester);

        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: editorField,
                  matching: find.byType(EditableText),
                ),
              )
              .focusNode
              .hasFocus,
          isTrue,
          reason: 'the source is focused when the editor opens',
        );
        final decoration = tester
            .widget<InputDecorator>(
              find.descendant(
                of: editorField,
                matching: find.byType(InputDecorator),
              ),
            )
            .decoration;
        for (final (state, border) in [
          ('border', decoration.border),
          ('enabled', decoration.enabledBorder),
          ('focused', decoration.focusedBorder),
          ('disabled', decoration.disabledBorder),
          ('error', decoration.errorBorder),
          ('focused error', decoration.focusedErrorBorder),
        ]) {
          expect(border, InputBorder.none, reason: state);
        }
      },
    );

    // Decision 21.
    testWidgets('GivenTheEditor_WhenOpened'
        '_ThenItsBarIsMaterialsHeightWithTheFilesNameAndItsCloseButton', (
      tester,
    ) async {
      await openEditor(tester);

      tester.expectACompactViewerBar(
        TextEditorScreen,
        title: 'Notes.md',
        closeTooltip: messages(tester).editorClose,
      );
      await type(tester, '# Changed');

      final bar = inEditor(find.byType(AppBar));
      final unsaved = find.descendant(
        of: bar,
        matching: find.text(messages(tester).editorUnsaved),
      );
      final saveButton = find.descendant(
        of: bar,
        matching: find.widgetWithText(
          FilledButton,
          messages(tester).editorSave,
        ),
      );
      expect(unsaved, findsOneWidget);
      expect(saveButton, findsOneWidget);
      expect(
        tester.getRect(unsaved).right,
        lessThan(tester.getRect(saveButton).left),
        reason: '"Unsaved" keeps its place, before Save',
      );
    });

    // Five banners: the four questions the editor asks (nothing to save,
    // leaving unsaved, changed on disk, record gone) and the failure it
    // says when a write is refused.
    for (final (name, ask, message, icon, iconColour, error) in [
      (
        'NothingToSave',
        (WidgetTester tester) async {
          await openEditor(tester);
          await save(tester);
        },
        (AppLocalizations l10n) => l10n.editorNothingToSave,
        Icons.info_outline,
        (BifrostColors c) => c.info,
        false,
      ),
      (
        'LeavingUnsaved',
        (WidgetTester tester) => leaveUnsaved(tester),
        (AppLocalizations l10n) => l10n.editorLeaveUnsaved,
        Icons.warning_amber,
        (BifrostColors c) => c.warning,
        true,
      ),
      (
        'ChangedOnDisk',
        (WidgetTester tester) => changedOnDisk(tester),
        (AppLocalizations l10n) => l10n.editorChangedOnDisk,
        Icons.warning_amber,
        (BifrostColors c) => c.warning,
        true,
      ),
      (
        'RecordGone',
        (WidgetTester tester) async {
          await openEditor(tester, writeOutcomes: const [gone]);
          await type(tester, '# Changed');
          await save(tester);
        },
        (AppLocalizations l10n) => l10n.editorRecordGone,
        Icons.error_outline,
        (BifrostColors c) => c.error,
        true,
      ),
      (
        'AWriteTheDiskRefused',
        (WidgetTester tester) async {
          await openEditor(tester, writeOutcomes: const [diskFailure]);
          await type(tester, '# Changed');
          await save(tester);
        },
        (AppLocalizations l10n) => writeRefused.localizedMessage(l10n),
        Icons.error_outline,
        (BifrostColors c) => c.error,
        true,
      ),
    ]) {
      testWidgets('GivenEachOfTheFiveBanners${name}_WhenDrawn'
          '_ThenItCarriesAnIconBesideItsWords', (tester) async {
        await ask(tester);

        final theme = Theme.of(tester.element(find.byType(TextEditorScreen)));
        final c = colours(tester);
        final line = inEditor(find.byType(IconBesideText));
        expect(line, findsOneWidget);
        final drawn = tester.widget<IconBesideText>(line);
        expect(drawn.text, message(messages(tester)));
        expect(drawn.icon, icon);
        expect(drawn.colour, iconColour(c));
        expect(
          tester.wordsColourOf(
            find.descendant(of: line, matching: find.text(drawn.text)),
          ),
          error
              ? theme.colorScheme.onErrorContainer
              : theme.colorScheme.onSecondaryContainer,
          reason: 'the words keep their container colour',
        );
        expect(
          tester.surfaceAround(line),
          error
              ? theme.colorScheme.errorContainer
              : theme.colorScheme.secondaryContainer,
        );

        // Across the editor, as a banner is: not as wide as its words.
        final banner = find
            .ancestor(of: line, matching: find.byType(Material))
            .first;
        expect(
          tester.getSize(banner).width,
          tester.getSize(find.byType(TextEditorScreen)).width,
        );
      });
    }

    // Decision 19.
    testWidgets(
      'GivenUnsavedText_WhenTheOwnerLeaves_ThenOnlyDiscardTakesTheDestructiveLook',
      (tester) async {
        await leaveUnsaved(tester);

        final l10n = messages(tester);
        final c = colours(tester);
        expect(labelOf(tester, TextButton, l10n.editorDiscard), c.error);
        expect(labelOf(tester, TextButton, l10n.cancel), c.accent);
        expect(fillOf(tester, FilledButton, l10n.editorSaveAndClose), c.accent);
        expect(
          labelOf(tester, FilledButton, l10n.editorSaveAndClose),
          c.onAccent,
        );
      },
    );

    testWidgets(
      'GivenTheFileChangedOnDisk_WhenTheBannerIsDrawn_ThenNeitherReloadNorOverwriteTakesIt',
      (tester) async {
        await changedOnDisk(tester);

        final l10n = messages(tester);
        final c = colours(tester);
        expect(labelOf(tester, TextButton, l10n.editorReload), c.accent);
        expect(fillOf(tester, FilledButton, l10n.editorOverwrite), c.accent);
        expect(labelOf(tester, FilledButton, l10n.editorOverwrite), c.onAccent);
      },
    );

    // Review Focus 5, as it was before.
    testWidgets('GivenTheEditor_WhenItsBarrierIsTapped_ThenItStays', (
      tester,
    ) async {
      await openEditor(tester);
      await type(tester, '# Changed');

      final route = ModalRoute.of(
        tester.element(find.byType(TextEditorScreen)),
      )!;
      // What holds it is the route: its barrier is not dismissible
      // (`barrierDismissible == false`). The full-screen page covers the
      // barrier, so the tap lands on the page, and nothing leaves.
      expect(route.barrierDismissible, isFalse);
      await tester.tapAt(const Offset(1, 999));
      await tester.pumpAndSettle();
      expect(find.byType(TextEditorScreen), findsOneWidget);
      expect(find.text(messages(tester).editorLeaveUnsaved), findsNothing);
    });

    // Escape never reached this route: its barrier is not dismissible, so
    // the route's own dismissal is off, and the source the editor focuses
    // sits inside the page's Scaffold.
    for (final (name, edited) in [('Clean', false), ('Unsaved', true)]) {
      testWidgets('GivenA${name}Editor_WhenEscapeIsPressed'
          '_ThenItStaysOpenAndAsksNothing', (tester) async {
        await openEditor(tester);
        if (edited) await type(tester, '# Changed');

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.byType(TextEditorScreen), findsOneWidget);
        expect(find.text(messages(tester).editorLeaveUnsaved), findsNothing);
      });
    }

    testWidgets(
      'GivenAnEditorStillReading_WhenItIsShown_ThenItIsTheSharedLoadingState',
      (tester) async {
        final pending = _PendingContent();
        await openEditor(tester, gateway: pending, settle: false);

        expect(inEditor(find.byType(ShellLoadingView)), findsOneWidget);

        pending.answer.complete(
          const TextContentRead.loaded(content: originalContent),
        );
        await tester.pumpAndSettle();
        expect(editorField, findsOneWidget);
      },
    );

    testWidgets(
      'GivenTheCoreRefusesTheRead_WhenTheEditorOpens_ThenItIsBifrostsErrorStateWithTheReason',
      (tester) async {
        const refused = Failure.disk(
          family: CoreStatusFamily.file,
          code: FILE_ERR_DISK,
        );
        await openEditor(
          tester,
          readOutcomes: const [TextContentRead.failed(failure: refused)],
        );

        final state = tester.widget<BifrostErrorState>(
          inEditor(find.byType(BifrostErrorState)),
        );
        expect(state.title, messages(tester).editorCouldNotRead);
        expect(state.message, refused.localizedMessage(messages(tester)));
        expect(state.onRetry, isNull, reason: 'nothing to try again');
        expect(state.action, isNull);
      },
    );

    for (final width in [1024.0, 1440.0]) {
      for (final (name, ask, words, lastType, last) in [
        // One answer, beside the words.
        (
          'NothingToSave',
          (WidgetTester tester, {Size? size}) async {
            await openEditor(
              tester,
              surfaceSize: size ?? const Size(1440, 1000),
            );
            await save(tester);
          },
          (AppLocalizations l10n) => l10n.editorNothingToSave,
          TextButton,
          (AppLocalizations l10n) => l10n.editorDismiss,
        ),
        // Several answers, on their own line.
        (
          'TheLeavingQuestion',
          leaveUnsaved,
          (AppLocalizations l10n) => l10n.editorLeaveUnsaved,
          FilledButton,
          (AppLocalizations l10n) => l10n.editorSaveAndClose,
        ),
        (
          'TheChangedOnDiskQuestion',
          changedOnDisk,
          (AppLocalizations l10n) => l10n.editorChangedOnDisk,
          FilledButton,
          (AppLocalizations l10n) => l10n.editorOverwrite,
        ),
      ]) {
        testWidgets('Given${name}InAWindow${width.toInt()}Wide_WhenDrawn'
            '_ThenItsBannerLinesUpWithTheBarOnThePageInset', (tester) async {
          await ask(tester, size: Size(width, 900));

          final inset = tester
              .element(find.byType(TextEditorScreen))
              .bifrostPageInset;
          final l10n = messages(tester);
          final closeGlyph = tester.getRect(
            inEditor(
              find.descendant(
                of: find.byType(AppBar),
                matching: find.byIcon(Icons.close),
              ),
            ),
          );
          final save = tester.getRect(
            inEditor(find.widgetWithText(FilledButton, l10n.editorSave)),
          );
          final start = tester.getRect(
            inEditor(find.widgetWithText(IconBesideText, words(l10n))),
          );
          final lastAnswer = tester.getRect(
            inEditor(find.widgetWithText(lastType, last(l10n))),
          );

          expect(closeGlyph.left, inset, reason: "the bar's close glyph");
          expect(start.left, closeGlyph.left, reason: "the banner's start");
          expect(
            save.right,
            width - inset,
            reason: "the bar's Save ends on the page inset",
          );
          expect(
            lastAnswer.right,
            save.right,
            reason: "the banner's last answer ends where Save does",
          );
        });
      }
    }

    // The plan's global constraint: every bar at 1.5× and at 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (name, ask) in [
        ('WithTheLeavingQuestion', leaveUnsaved),
        ('WithTheChangedOnDiskQuestion', changedOnDisk),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenTheEditorIsOpen${name}_ThenNothingOverflows', (tester) async {
          scaleTheText(tester, scale);
          await ask(tester, size: const Size(1024, 640));

          expect(tester.takeException(), isNull);
          // The split is stacked at the minimum window, and both panes stay.
          expect(editorField, findsOneWidget);
          expect(find.byType(Markdown), findsOneWidget);
          expect(
            tester.getRect(find.byType(Markdown)).top,
            greaterThanOrEqualTo(tester.getRect(editorField).bottom),
          );
        });
      }
    }
  });
}

/// A gateway whose read waits for the test to answer it.
class _PendingContent extends FakeTextContentGateway {
  /// What the read answers, once the test completes it.
  final Completer<TextContentRead> answer = Completer<TextContentRead>();

  @override
  Future<TextContentRead> readContent({required String uuid}) {
    reads.add(uuid);
    return answer.future;
  }
}
