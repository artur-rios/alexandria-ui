import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/failures/failure_messages.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/domain/video_metadata.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
import 'package:alexandria_ui/features/catalog/presentation/video_metadata_form.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/dialog_ways_out.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_library_gateway.dart';
import '../../../support/keyboard.dart';
import '../../../support/fake_watch_progress_gateway.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';

/// Editing a video file's metadata (UC-16, FR-ME-02, FR-ME-03, FR-ME-05).
void main() {
  const uuid = '9b7c1d20-3a4e-4f51-8c02-7d6e5f4a3b2c';

  /// The details the form opens on: a film with every field filled.
  FileDetails aVideo({
    MediaKind kind = MediaKind.movie,
    bool isDeleted = false,
  }) => FileDetails(
    file: aFile(uuid: uuid, name: 'Stalker.mkv', type: FileType.video),
    metadata: {
      'title': 'Stalker',
      'year': '1979',
      'resolution': '1920x1080',
      'mediaKind': kind.wireName,
    },
    isDeleted: isDeleted,
  );

  /// Opens a library folder holding the video, and opens the metadata form
  /// on it.
  Future<(ProviderContainer, FakeCatalogGateway)> openForm(
    WidgetTester tester, {
    FileDetails? details,
    List<VideoMetadataEditOutcome> outcomes = const [],
    bool recordsEpisodes = false,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size surfaceSize = const Size(1440, 1000),
  }) async {
    final loaded = details ?? aVideo();
    final gateway = FakeCatalogGateway(
      listings: {
        FileType.video: loadedDetails([loaded.file]),
      },
    );
    gateway.details[loaded.file.uuid] = FileDetailsOutcome.read(
      details: loaded,
    );
    gateway.videoEditOutcomes.addAll(outcomes);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: surfaceSize,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(gateway),
        watchProgressGatewayProvider.overrideWithValue(
          FakeWatchProgressGateway(recordsEpisodes: recordsEpisodes),
        ),
      ],
    );

    await tester.openFolderHolding(FileType.video);

    // Main flow step 1: the form is opened from the file's detail view.
    await openDetailsOf(tester, 'Stalker.mkv');
    await tester.pumpAndSettle();
    // Scrolled to first: in a small window it is below the details' fold.
    await tester.ensureVisible(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    return (container, gateway);
  }

  /// Types [value] into the field labelled [label], replacing what is there.
  Future<void> enter(WidgetTester tester, String label, String value) async {
    await tester.enterText(
      find.ancestor(of: find.text(label), matching: find.byType(TextField)),
      value,
    );
    await tester.pump();
  }

  /// The localizations the shell is showing.
  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  /// Presses the form's save action.
  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text(messages(tester).videoMetadataSave));
    await tester.pumpAndSettle();
  }

  group('reaching the form from the keyboard (FR-UX-11)', () {
    testWidgets('GivenTheForm_WhenItOpens_ThenTheFirstFieldHasFocus', (
      tester,
    ) async {
      await openForm(tester);

      // Scoped to the form: the shell's search field sits behind the dialog.
      final field = tester.widget<TextField>(
        find
            .descendant(
              of: find.byType(VideoMetadataForm),
              matching: find.byType(TextField),
            )
            .first,
      );
      expect(field.autofocus, isTrue);
    });
  });

  testWidgets('GivenAField_WhenReturnIsPressed_ThenTheFormIsSaved', (
    tester,
  ) async {
    // FR-UX-11: Return sends the form from wherever the owner is in it.
    final (_, gateway) = await openForm(tester);
    final l10n = messages(tester);
    await enter(tester, l10n.videoMetadataFieldYear, '1980');

    await tester.pressReturnIn(
      find.ancestor(
        of: find.text(l10n.videoMetadataFieldTitle),
        matching: find.byType(TextField),
      ),
    );

    expect(gateway.videoEdits, hasLength(1));
    expect(gateway.videoEdits.single.metadata.year, 1980);
  });

  group('the main flow', () {
    testWidgets('GivenAVideoFile_WhenItsDetailsOpen_ThenEditingIsOffered', (
      tester,
    ) async {
      await openForm(tester);

      expect(find.text(messages(tester).videoMetadataTitle), findsOneWidget);
    });

    testWidgets('GivenTheFormOpens_WhenItIsShown_ThenItHoldsTheCurrentValues', (
      tester,
    ) async {
      // Step 2: the current values, not an empty form — the owner is
      // correcting a record, not writing one.
      await openForm(tester);

      Finder inForm(String text) => find.descendant(
        of: find.byType(VideoMetadataForm),
        matching: find.text(text),
      );

      expect(inForm('Stalker'), findsOneWidget);
      expect(inForm('1979'), findsOneWidget);
      expect(inForm('1920x1080'), findsOneWidget);
    });

    // FR-ME-02: the marking is part of the form, not something the owner has
    // to go elsewhere for.
    testWidgets('GivenAMovie_WhenTheFormOpens_ThenTheMarkingIsShownAsMovie', (
      tester,
    ) async {
      await openForm(tester);

      final selected = tester
          .widgetList<RadioListTile<String>>(find.byType(RadioListTile<String>))
          .map((tile) => tile.value)
          .toList();

      expect(selected, ['movie', 'series']);
      expect(find.text(messages(tester).videoMetadataMovie), findsOneWidget);
    });

    testWidgets('GivenAnEdit_WhenSaved_ThenTheWholeRecordGoesToTheCore', (
      tester,
    ) async {
      // Steps 3 to 5. The whole record is sent rather than the one field that
      // changed, because the core's patch is a full replace.
      final (_, gateway) = await openForm(tester);

      await enter(tester, messages(tester).videoMetadataFieldYear, '1980');
      await save(tester);

      expect(gateway.videoEdits, hasLength(1));
      expect(
        gateway.videoEdits.single.metadata,
        const VideoMetadata(
          title: 'Stalker',
          year: 1980,
          resolution: '1920x1080',
          mediaKind: MediaKind.movie,
        ),
      );
    });

    testWidgets('GivenTheMarkingIsChanged_WhenSaved_ThenItGoesToTheCore', (
      tester,
    ) async {
      final (_, gateway) = await openForm(tester);

      await tester.tap(find.text(messages(tester).videoMetadataSeries));
      await tester.pumpAndSettle();
      await save(tester);

      expect(gateway.videoEdits.single.metadata.mediaKind, MediaKind.series);
    });

    testWidgets('GivenASavedEdit_WhenTheCoreAccepts_ThenTheFormCloses', (
      tester,
    ) async {
      await openForm(tester);

      await enter(tester, messages(tester).videoMetadataFieldTitle, 'Сталкер');
      await save(tester);

      expect(find.byType(VideoMetadataForm), findsNothing);
    });

    // FR-ME-05: the listing and the detail view read the core again, so the
    // edit shows up without the owner refreshing anything.
    testWidgets('GivenASavedEdit_WhenItIsStored_ThenTheFolderIsReadAgain', (
      tester,
    ) async {
      final (container, _) = await openForm(tester);
      final libraries =
          container.read(libraryGatewayProvider) as FakeLibraryGateway;
      final before = libraries.readsMade.length;

      await enter(tester, messages(tester).videoMetadataFieldTitle, 'Сталкер');
      await save(tester);

      expect(libraries.readsMade.length, greaterThan(before));
    });

    testWidgets('GivenNothingWasChanged_WhenSaved_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final (_, gateway) = await openForm(tester);

      await save(tester);

      expect(gateway.videoEdits, isEmpty);
      expect(find.byType(VideoMetadataForm), findsNothing);
    });

    testWidgets(
      'GivenADeletedRecord_WhenItsDetailsOpen_ThenEditingIsNotOffered',
      (tester) async {
        // The core refuses to edit a deleted record until it is restored, so
        // the action is not offered for one.
        final gateway = FakeCatalogGateway(
          listings: {
            FileType.video: loadedDetails([aVideo().file]),
          },
        );
        gateway.details[uuid] = FileDetailsOutcome.read(
          details: aVideo(isDeleted: true),
        );

        await tester.pumpShell(
          surfaceSize: const Size(1440, 1000),
          extraOverrides: <Override>[
            catalogGatewayProvider.overrideWithValue(gateway),
          ],
        );
        await tester.openFolderHolding(FileType.video);
        await openDetailsOf(tester, 'Stalker.mkv');

        expect(find.byIcon(Icons.edit_outlined), findsNothing);
      },
    );
  });

  // AF-01: local validation fails.
  group('a value the form refuses', () {
    testWidgets('GivenAYearThatIsNotANumber_WhenSaved_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final (_, gateway) = await openForm(tester);

      await enter(tester, messages(tester).videoMetadataFieldYear, 'soon');
      await save(tester);

      expect(gateway.videoEdits, isEmpty);
      expect(find.byType(VideoMetadataForm), findsOneWidget);
    });

    testWidgets('GivenAYearThatIsNotANumber_WhenSaved_ThenTheFieldIsMarked', (
      tester,
    ) async {
      await openForm(tester);

      await enter(tester, messages(tester).videoMetadataFieldYear, 'soon');
      await save(tester);

      expect(
        find.text(messages(tester).videoMetadataErrorNotANumber),
        findsOneWidget,
      );
    });

    testWidgets('GivenAMarkedField_WhenItIsEditedAgain_ThenTheMarkIsDropped', (
      tester,
    ) async {
      await openForm(tester);

      await enter(tester, messages(tester).videoMetadataFieldYear, 'soon');
      await save(tester);
      await enter(tester, messages(tester).videoMetadataFieldYear, '1979');

      expect(
        find.text(messages(tester).videoMetadataErrorNotANumber),
        findsNothing,
      );
    });
  });

  // AF-02: the core rejects the change.
  group('a change the core refuses', () {
    const rejection = VideoMetadataEditOutcome.failed(
      failure: Failure.unexpected(
        family: CoreStatusFamily.file,
        code: FILE_ERR_INVALID_INPUT,
      ),
    );

    testWidgets('GivenTheCoreRefuses_WhenItAnswers_ThenTheFormStaysOpen', (
      tester,
    ) async {
      await openForm(tester, outcomes: const [rejection]);

      await enter(tester, messages(tester).videoMetadataFieldTitle, 'Solaris');
      await save(tester);

      expect(find.byType(VideoMetadataForm), findsOneWidget);
    });

    testWidgets('GivenTheCoreRefuses_WhenItAnswers_ThenWhatWasTypedIsKept', (
      tester,
    ) async {
      await openForm(tester, outcomes: const [rejection]);

      await enter(tester, messages(tester).videoMetadataFieldTitle, 'Solaris');
      await save(tester);

      expect(
        find.descendant(
          of: find.byType(VideoMetadataForm),
          matching: find.text('Solaris'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('GivenTheCoreRefusesOnce_WhenTheOwnerRetries_ThenItIsSent', (
      tester,
    ) async {
      final (_, gateway) = await openForm(tester, outcomes: const [rejection]);

      await enter(tester, messages(tester).videoMetadataFieldTitle, 'Solaris');
      await save(tester);
      await save(tester);

      expect(gateway.videoEdits, hasLength(2));
      expect(find.byType(VideoMetadataForm), findsNothing);
    });
  });

  // AF-03: series to movie, with per-episode progress recorded.
  group('turning a series into a movie', () {
    testWidgets(
      'GivenEpisodesAreRecorded_WhenTheMarkingBecomesMovie_ThenTheOwnerIsWarned',
      (tester) async {
        await openForm(
          tester,
          details: aVideo(kind: MediaKind.series),
          recordsEpisodes: true,
        );

        await tester.tap(find.text(messages(tester).videoMetadataMovie));
        await tester.pumpAndSettle();
        await save(tester);

        expect(
          find.text(messages(tester).videoMetadataMarkingWarning),
          findsOneWidget,
        );
      },
    );

    testWidgets('GivenTheWarning_WhenItIsShown_ThenTheCoreHasNotBeenCalled', (
      tester,
    ) async {
      final (_, gateway) = await openForm(
        tester,
        details: aVideo(kind: MediaKind.series),
        recordsEpisodes: true,
      );

      await tester.tap(find.text(messages(tester).videoMetadataMovie));
      await tester.pumpAndSettle();
      await save(tester);

      expect(gateway.videoEdits, isEmpty);
    });

    testWidgets('GivenTheWarning_WhenTheOwnerConfirms_ThenTheChangeIsSent', (
      tester,
    ) async {
      final (_, gateway) = await openForm(
        tester,
        details: aVideo(kind: MediaKind.series),
        recordsEpisodes: true,
      );

      await tester.tap(find.text(messages(tester).videoMetadataMovie));
      await tester.pumpAndSettle();
      await save(tester);
      await tester.tap(find.text(messages(tester).videoMetadataMarkingConfirm));
      await tester.pumpAndSettle();

      expect(gateway.videoEdits.single.metadata.mediaKind, MediaKind.movie);
    });

    testWidgets('GivenTheWarning_WhenTheOwnerCancels_ThenNothingIsSent', (
      tester,
    ) async {
      final (_, gateway) = await openForm(
        tester,
        details: aVideo(kind: MediaKind.series),
        recordsEpisodes: true,
      );

      await tester.tap(find.text(messages(tester).videoMetadataMovie));
      await tester.pumpAndSettle();
      await save(tester);
      await tester.tap(find.text(messages(tester).videoMetadataMarkingCancel));
      await tester.pumpAndSettle();

      expect(gateway.videoEdits, isEmpty);
      expect(find.byType(VideoMetadataForm), findsOneWidget);
    });

    // Nothing is lost, so nothing is warned about.
    testWidgets(
      'GivenNoEpisodesAreRecorded_WhenTheMarkingBecomesMovie_ThenItIsSentStraightAway',
      (tester) async {
        final (_, gateway) = await openForm(
          tester,
          details: aVideo(kind: MediaKind.series),
        );

        await tester.tap(find.text(messages(tester).videoMetadataMovie));
        await tester.pumpAndSettle();
        await save(tester);

        expect(gateway.videoEdits, hasLength(1));
      },
    );

    // The warning is about what the change costs, and going the other way
    // costs nothing.
    testWidgets(
      'GivenAMovie_WhenTheMarkingBecomesSeries_ThenNoWarningIsShown',
      (tester) async {
        final (_, gateway) = await openForm(tester, recordsEpisodes: true);

        await tester.tap(find.text(messages(tester).videoMetadataSeries));
        await tester.pumpAndSettle();
        await save(tester);

        expect(gateway.videoEdits, hasLength(1));
      },
    );
  });

  // AF-04: the core reports the file as not found.
  group('a file the core no longer has', () {
    const gone = VideoMetadataEditOutcome.failed(
      failure: Failure.notFound(
        family: CoreStatusFamily.file,
        code: FILE_ERR_NOT_FOUND,
      ),
    );

    testWidgets('GivenTheRecordIsGone_WhenSaved_ThenTheFormCloses', (
      tester,
    ) async {
      await openForm(tester, outcomes: const [gone]);

      await enter(tester, messages(tester).videoMetadataFieldTitle, 'Solaris');
      await save(tester);

      expect(find.byType(VideoMetadataForm), findsNothing);
    });

    testWidgets('GivenTheRecordIsGone_WhenSaved_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openForm(tester, outcomes: const [gone]);

      await enter(tester, messages(tester).videoMetadataFieldTitle, 'Solaris');
      await save(tester);

      expect(find.text(messages(tester).detailsNotFound), findsOneWidget);
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenTheFormOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openForm(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(VideoMetadataForm))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenTheFormOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openForm(
            tester,
            locale: locale,
            details: aVideo(kind: MediaKind.series),
            recordsEpisodes: true,
          );

          await tester.tap(find.text(messages(tester).videoMetadataMovie));
          await tester.pumpAndSettle();
          await save(tester);

          expect(
            find.textContaining('videoMetadata', findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });

  /// The form's dialog: the `AlertDialog` it is drawn in.
  Finder theDialog() => find.descendant(
    of: find.byType(VideoMetadataForm),
    matching: find.byType(AlertDialog),
  );

  /// The dialog's own surface, as wide and as tall as it is drawn.
  Finder surface() =>
      find.descendant(of: theDialog(), matching: find.byType(Material)).first;

  group("drawn as Bifrost's dialog", () {
    const refusal = VideoMetadataEditOutcome.failed(
      failure: Failure.unexpected(
        family: CoreStatusFamily.file,
        code: FILE_ERR_INVALID_INPUT,
      ),
    );

    testWidgets('GivenVideoMetadataFormAt1280_WhenOpened'
        '_ThenItIsAnAlertDialog560WideWithTodaysTitle', (tester) async {
      await openForm(tester, surfaceSize: const Size(1280, 800));

      expect(theDialog(), findsOneWidget);
      expect(
        (tester.widget<AlertDialog>(theDialog()).title! as Text).data,
        messages(tester).videoMetadataTitle,
      );
      expect(tester.getSize(surface()).width, BifrostSizes.dialogMax);
    });

    // The plan's global constraint: the minimum window, text at 1.5× and 2×,
    // with the most the form can show.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
          '_WhenVideoMetadataFormIsOpen_ThenItScrollsAndNothingOverflows', (
        tester,
      ) async {
        scaleTheText(tester, scale);
        await openForm(
          tester,
          surfaceSize: const Size(1024, 640),
          details: aVideo(kind: MediaKind.series),
          recordsEpisodes: true,
        );
        await tester.tap(find.text(messages(tester).videoMetadataMovie));
        await tester.pumpAndSettle();
        await save(tester);

        expect(tester.takeException(), isNull);
        final dialog = tester.getRect(surface());
        expect(dialog.top, greaterThanOrEqualTo(0));
        expect(dialog.bottom, lessThanOrEqualTo(640));
        final lastPart = find.text(
          messages(tester).videoMetadataMarkingConfirm,
        );
        final scrollable = find.ancestor(
          of: lastPart,
          matching: find.byType(Scrollable),
        );
        expect(scrollable, findsWidgets);
        expect(
          tester
              .state<ScrollableState>(scrollable.first)
              .position
              .maxScrollExtent,
          greaterThan(0),
        );
        await tester.ensureVisible(lastPart);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(lastPart).bottom,
          lessThanOrEqualTo(tester.getRect(surface()).bottom),
        );
      });
    }

    testWidgets('GivenTheCoreRefuses_WhenItAnswers'
        '_ThenTheRefusalIsAnErrorIconBesideItsWords', (tester) async {
      await openForm(tester, outcomes: const [refusal]);

      await enter(tester, messages(tester).videoMetadataFieldTitle, 'Solaris');
      await save(tester);

      tester.expectAFailuresLine(
        VideoMetadataForm,
        const Failure.unexpected(
          family: CoreStatusFamily.file,
          code: FILE_ERR_INVALID_INPUT,
        ).localizedMessage(messages(tester)),
      );
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final name = mode == ThemeMode.light ? 'Light' : 'Dark';
      testWidgets(
        'GivenAChangeOfMarking_WhenTheWarningIsDrawn'
        '_ThenItIsAnIconBesideItsWordsOnTheErrorContainerAndItsConfirmIsDestructive ($name)',
        (tester) async {
          await openForm(
            tester,
            themeMode: mode,
            details: aVideo(kind: MediaKind.series),
            recordsEpisodes: true,
          );
          await tester.tap(find.text(messages(tester).videoMetadataMovie));
          await tester.pumpAndSettle();
          await save(tester);

          final line = find.widgetWithText(
            IconBesideText,
            messages(tester).videoMetadataMarkingWarning,
          );
          expect(line, findsOneWidget);
          final theme = Theme.of(tester.element(line));
          final icon = tester.widget<Icon>(
            find.descendant(of: line, matching: find.byType(Icon)),
          );
          // A warning: its icon in the warning colour, its words in the
          // container's own text colour (both pairs in contrast_test.dart).
          expect(icon.icon, Icons.warning_amber);
          expect(icon.color, BifrostColors.of(tester.element(line)).warning);
          expect(icon.size, BifrostSpace.s20);
          final words = tester.widget<RichText>(
            find.descendant(of: line, matching: find.byType(RichText)).last,
          );
          expect(words.text.style?.color, theme.colorScheme.onErrorContainer);
          final box = find.ancestor(
            of: line,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  (widget.decoration as BoxDecoration?)?.color ==
                      theme.colorScheme.errorContainer,
            ),
          );
          expect(box, findsOneWidget);
          // Its two answers stay in the box, with their types, declining
          // first and asking for the focus as before.
          final decline = find.descendant(
            of: box,
            matching: find.widgetWithText(
              TextButton,
              messages(tester).videoMetadataMarkingCancel,
            ),
          );
          expect(decline, findsOneWidget);
          expect(tester.widget<TextButton>(decline).autofocus, isTrue);
          // Marking it a movie replaces the per-episode progress for good: the
          // destructive look (Decision 19), as every such confirming button.
          final confirm = find.descendant(
            of: box,
            matching: find.widgetWithText(
              FilledButton,
              messages(tester).videoMetadataMarkingConfirm,
            ),
          );
          expect(confirm, findsOneWidget);
          final colours = BifrostColors.of(tester.element(line));
          expect(
            tester
                .widget<Material>(
                  find
                      .descendant(of: confirm, matching: find.byType(Material))
                      .first,
                )
                .color,
            colours.error,
          );
          expect(
            tester
                .widget<RichText>(
                  find.descendant(of: confirm, matching: find.byType(RichText)),
                )
                .text
                .style
                ?.color,
            colours.onError,
          );
          // Declining keeps the theme's text button.
          expect(tester.widget<TextButton>(decline).style, isNull);
        },
      );
    }
  });

  // Review Focus 5: every way out of the form is what it was, and the
  // keyboard starts in its first field.
  group('the ways out', () {
    testWidgets(
      'GivenVideoMetadataForm_WhenOpened_ThenItsFirstFieldHasTheFocus',
      (tester) async {
        await openForm(tester, surfaceSize: const Size(1440, 1000));

        expect(
          fieldHasTheFocus(
            tester,
            find.descendant(
              of: find.byType(VideoMetadataForm),
              matching: find.byType(TextField),
            ),
          ),
          isTrue,
        );
      },
    );

    for (final way in [...WayOut.values, null]) {
      final by = way?.label ?? 'Cancel';
      testWidgets('GivenVideoMetadataForm_WhenLeftBy$by'
          '_ThenItClosesAndNothingIsWritten', (tester) async {
        final (_, gateway) = await openForm(
          tester,
          surfaceSize: const Size(1440, 1000),
        );

        if (way == null) {
          await tester.tap(
            find.descendant(
              of: find.byType(VideoMetadataForm),
              matching: find.widgetWithText(
                TextButton,
                messages(tester).videoMetadataCancel,
              ),
            ),
          );
          await tester.pumpAndSettle();
        } else {
          await leaveBy(tester, way);
        }

        expect(find.byType(VideoMetadataForm), findsNothing);
        expect(gateway.videoEdits, isEmpty);
        // Back on the file's details, which stay open.
        expect(find.byType(FileDetailsView), findsOneWidget);
      });
    }
  });
}
