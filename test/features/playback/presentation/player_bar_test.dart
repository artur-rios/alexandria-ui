import 'dart:typed_data';

import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_file.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/domain/music_metadata.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
import 'package:alexandria_ui/features/playback/presentation/player_bar.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_comic_gateway.dart';
import '../../../support/fake_media_player.dart';
import '../../../support/fake_playback.dart';
import '../../../support/in_memory_settings_store.dart';
import '../../../support/shell_harness.dart';
import '../../../support/viewer_checks.dart';

/// The music playing, docked under whatever the owner browses
/// (libraries-only design §6).
void main() {
  final first = aFile(
    uuid: 'first',
    name: '01 - a.flac',
    type: FileType.audio,
    tags: const MusicMetadata(
      title: 'First',
      artist: 'Band',
      album: 'Record',
      track: 1,
    ),
  );
  final second = aFile(
    uuid: 'second',
    name: '02 - b.flac',
    type: FileType.audio,
    tags: const MusicMetadata(
      title: 'Second',
      artist: 'Band',
      album: 'Record',
      track: 2,
    ),
  );

  Future<({ProviderContainer container, FakeMediaPlayer player})> openMusic(
    WidgetTester tester, {
    Size size = const Size(1440, 1000),
    ThemeMode themeMode = ThemeMode.light,
    Set<String> failing = const {},
    Map<String, Uint8List> covers = const {},
    List<CatalogFile>? files,
  }) async {
    final player = FakeMediaPlayer();
    final listed = files ?? [second, first];
    final catalog = FakeCatalogGateway(
      listings: {FileType.audio: loadedDetails(listed)},
    );
    for (final file in listed) {
      catalog.details[file.uuid] = FileDetailsOutcome.read(
        details: FileDetails(file: file),
      );
    }

    final container = await tester.pumpShell(
      surfaceSize: size,
      themeMode: themeMode,
      settings: InMemorySettingsStore(rechecksAtStartup: false),
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        audioPlayerProvider.overrideWithValue(player),
        playbackSourceGatewayProvider.overrideWithValue(
          FakePlaybackSourceGateway()
            ..pathFor = ((uuid) => '/music/$uuid')
            ..failing.addAll(failing),
        ),
        coverGatewayProvider.overrideWithValue(
          FakeCoverGateway()..covers.addAll(covers),
        ),
      ],
    );

    await tester.openFolderHolding(FileType.audio);

    return (container: container, player: player);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  Finder inBar(Finder finder) =>
      find.descendant(of: find.byType(PlayerBar), matching: finder);

  testWidgets('GivenNothingLoaded_WhenTheShellShows_ThenNoBar', (tester) async {
    await openMusic(tester);

    expect(inBar(find.byType(Slider)), findsNothing);
  });

  testWidgets(
    'GivenATrackTapped_WhenItPlays_ThenTheBarShowsTitleAndArtistAndPlaysThroughTheFolder',
    (tester) async {
      final opened = await openMusic(tester);

      await tester.tap(find.text('First'));
      await tester.pumpAndSettle();

      expect(inBar(find.text('First')), findsOneWidget);
      expect(inBar(find.text('Band · Record')), findsOneWidget);
      expect(inBar(find.byIcon(Icons.music_note_outlined)), findsOneWidget);
      expect(opened.player.opened, ['/music/first']);
      expect(
        opened.container
            .read(audioPlaybackControllerProvider)
            .queue
            .map((file) => file.uuid),
        ['first', 'second'],
        reason: 'the queue is the folder\'s tracks, in the order shown',
      );
    },
  );

  testWidgets('GivenTheBar_WhenNextTapped_ThenTheNextTrackPlays', (
    tester,
  ) async {
    final opened = await openMusic(tester);
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();

    await tester.tap(inBar(find.byTooltip(messages(tester).playerNext)));
    await tester.pumpAndSettle();

    expect(opened.player.opened.last, '/music/second');
    expect(inBar(find.text('Second')), findsOneWidget);
  });

  testWidgets('GivenTheBar_WhenCloseTapped_ThenPlaybackStops', (tester) async {
    final opened = await openMusic(tester);
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();

    await tester.tap(inBar(find.byTooltip(messages(tester).playerClose)));
    await tester.pumpAndSettle();

    expect(opened.player.stopCount, 1);
    expect(inBar(find.byType(Slider)), findsNothing);
  });

  testWidgets('GivenTheBar_WhenTitleTapped_ThenDetailsOpen', (tester) async {
    await openMusic(tester);
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();

    await tester.tap(inBar(find.text('First')));
    await tester.pumpAndSettle();

    expect(find.byType(FileDetailsView), findsOneWidget);
  });

  group('drawn from Bifrost', () {
    /// Plays [title] from the listing and lets the bar draw it.
    Future<void> play(WidgetTester tester, String title) async {
      await tester.tap(find.text(title).first);
      await tester.pumpAndSettle();
    }

    /// The cover's clip, in the bar.
    Finder cover() => inBar(find.byType(ClipRRect)).first;

    testWidgets(
      'GivenASongPlaying_WhenTheBarIsDrawn_ThenItsCoverIs48SquareWithBifrostsCoverCorner',
      (tester) async {
        await openMusic(
          tester,
          covers: {'first': FakeComicGateway.onePixelPng},
        );
        await play(tester, 'First');

        expect(inBar(find.byType(Image)), findsOneWidget);
        expect(
          find.descendant(of: cover(), matching: find.byType(Image)),
          findsOneWidget,
        );
        expect(tester.getSize(cover()), const Size.square(48));
        expect(
          tester.widget<ClipRRect>(cover()).borderRadius,
          BorderRadius.circular(BifrostRadius.cover),
        );
      },
    );

    for (final (name, themeMode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      testWidgets(
        'GivenASongWithoutACoverIn$name'
        '_WhenTheBarIsDrawn_ThenItsPlaceholderIsTheThemesContainerWithTheMutedNote',
        (tester) async {
          await openMusic(tester, themeMode: themeMode);
          await play(tester, 'First');

          final colours = BifrostColors.of(
            tester.element(find.byType(PlayerBar)),
          );
          final note = find.descendant(
            of: cover(),
            matching: find.byIcon(Icons.music_note_outlined),
          );
          expect(note, findsOneWidget);
          expect(tester.getSize(cover()), const Size.square(48));
          expect(tester.surfaceAround(note), colours.container);
          expect(tester.wordsColourOf(note), colours.muted);
        },
      );
    }

    // Decision 17: a failure said in a line.
    testWidgets(
      'GivenNothingPlayable_WhenTheNoticeIsDrawn_ThenItIsAnErrorIconBesideItsWordsWithTheRescanAction',
      (tester) async {
        await openMusic(tester, failing: {'first', 'second'});
        await play(tester, 'First');

        final message = messages(tester).playerNothingPlayable;
        tester.expectAFailuresLine(PlayerBar, message);
        final line = inBar(find.widgetWithText(IconBesideText, message));
        final rescan = inBar(
          find.widgetWithText(TextButton, messages(tester).playerRescan),
        );
        expect(rescan, findsOneWidget);
        expect(
          tester.getRect(rescan).left,
          greaterThanOrEqualTo(tester.getRect(line).right),
          reason: 'the action is beside the words',
        );
      },
    );

    // Decision 17: a warning is its icon in the warning colour, beside
    // words in the bar's own text colour.
    testWidgets(
      'GivenASkippedSong_WhenTheNoticeIsDrawn_ThenItIsAWarningIconBesideItsWords',
      (tester) async {
        await openMusic(tester, failing: {'first'});
        await play(tester, 'First');

        final message = messages(tester).playerSkipped('01 - a.flac');
        final line = inBar(find.widgetWithText(IconBesideText, message));
        expect(line, findsOneWidget);
        final colours = BifrostColors.of(tester.element(line));
        final drawn = tester.widget<IconBesideText>(line);
        expect(drawn.icon, Icons.warning_amber);
        expect(drawn.colour, colours.warning);
        expect(
          tester.wordsColourOf(
            find.descendant(of: line, matching: find.text(message)),
          ),
          colours.text,
        );
        expect(inBar(find.text('Second')), findsOneWidget);
      },
    );

    testWidgets('GivenASongPlaying_WhenDrawn_ThenTheSeekIsTheThemesSlider', (
      tester,
    ) async {
      await openMusic(tester);
      await play(tester, 'First');

      final seek = inBar(find.byType(Slider));
      expect(seek, findsOneWidget);
      final slider = tester.widget<Slider>(seek);
      expect(
        [
          slider.activeColor,
          slider.inactiveColor,
          slider.secondaryActiveColor,
          slider.thumbColor,
          slider.overlayColor,
        ],
        everyElement(isNull),
        reason: 'nothing about the seek is styled in the widget',
      );
      expect(
        find.ancestor(of: seek, matching: find.byType(SliderTheme)),
        findsNothing,
      );
      expect(
        SliderTheme.of(tester.element(seek)).trackHeight,
        BifrostSizes.sliderTrack,
      );
    });

    // Review Focus 2.
    testWidgets(
      'GivenTheMinimumWindow_WhenASongWithALongTitlePlays_ThenTheTitleIsCutAndTheTransportAndTheSeekKeepTheirRow',
      (tester) async {
        const long =
            'A song whose title runs on far longer than any bar has room for';
        final song = aFile(
          uuid: 'long',
          name: '01 - long.flac',
          type: FileType.audio,
          tags: const MusicMetadata(
            title: long,
            artist: 'Band',
            album: 'Record',
            track: 1,
          ),
        );
        await openMusic(tester, size: const Size(1024, 640), files: [song]);
        await play(tester, long);

        expect(tester.takeException(), isNull);
        final title = inBar(find.text(long));
        expect(
          tester
              .renderObject<RenderParagraph>(
                find.descendant(of: title, matching: find.byType(RichText)),
              )
              .didExceedMaxLines,
          isTrue,
          reason: 'the title is cut with an ellipsis',
        );
        final bar = tester.getRect(find.byType(PlayerBar));
        final row = [
          inBar(find.byTooltip(messages(tester).playerPrevious)),
          inBar(find.byTooltip(messages(tester).playerPause)),
          inBar(find.byTooltip(messages(tester).playerNext)),
          inBar(find.byType(Slider)),
          inBar(find.byTooltip(messages(tester).playerClose)),
        ];
        final centre = tester.getCenter(row.first).dy;
        for (final control in row) {
          expect(control, findsOneWidget);
          final rect = tester.getRect(control);
          expect(rect.center.dy, moreOrLessEquals(centre, epsilon: 0.5));
          expect(rect.left, greaterThanOrEqualTo(bar.left));
          expect(rect.right, lessThanOrEqualTo(bar.right));
        }
        expect(
          tester.getRect(title).right,
          lessThanOrEqualTo(tester.getRect(row.first).left),
        );
      },
    );

    // The plan's global constraint: every bar at 1.5× and at 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, failing) in [
        ('ASongPlays', <String>{}),
        ('ASongWasSkipped', {'first'}),
        ('NothingIsPlayable', {'first', 'second'}),
      ]) {
        testWidgets(
          'GivenTextAt${given}ItsSize'
          '_When${state}AtTheMinimumWindow_ThenTheBarGrowsAndNothingOverflows',
          (tester) async {
            scaleTheText(tester, scale);
            final opened = await openMusic(
              tester,
              size: const Size(1024, 640),
              failing: failing,
            );
            await play(tester, 'First');
            opened.player.reportPosition(
              const Duration(minutes: 3, seconds: 7),
              duration: const Duration(minutes: 61, seconds: 30),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            final bar = tester.getRect(find.byType(PlayerBar));
            // At its own size the row is the cover's height with the padding
            // above and below it; larger text makes it taller.
            expect(bar.height, greaterThan(48 + 2 * BifrostSpace.s8));
            for (final words in tester.widgetList<Text>(
              inBar(find.byType(Text)),
            )) {
              final rect = tester.getRect(find.byWidget(words));
              expect(bar.contains(rect.topLeft), isTrue, reason: words.data);
              expect(
                rect.bottom,
                lessThanOrEqualTo(bar.bottom),
                reason: words.data,
              );
            }
          },
        );
      }
    }
  });
}
