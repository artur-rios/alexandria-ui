import 'dart:async';

import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/playback_colors.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/playback/domain/media_player.dart';
import 'package:alexandria_ui/features/playback/domain/playback_position_store.dart';
import 'package:alexandria_ui/features/playback/domain/playback_source.dart';
import 'package:alexandria_ui/features/playback/presentation/video_player_screen.dart';
import 'package:alexandria_ui/features/playback/presentation/video_surface.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/contrast.dart';
import '../../../support/dialog_page_checks.dart';
import '../../../support/fake_catalog_gateway.dart';
import '../../../support/fake_media_player.dart';
import '../../../support/fake_playback.dart';
import '../../../support/shell_harness.dart';
import '../../../support/file_row.dart';
import '../../../support/viewer_checks.dart';

/// Watching a video (UC-19, FR-PL-01 … FR-PL-04, FR-PL-08 … FR-PL-10).
void main() {
  const uuid = 'a7f3c210-9d4b-4e58-8c31-6b2f5a0e9d47';
  final now = DateTime.utc(2026, 8, 19, 12);

  FileDetails aVideo({bool isDeleted = false}) => FileDetails(
    file: aFile(uuid: uuid, name: 'Stalker.mkv', type: FileType.video),
    metadata: const {},
    isDeleted: isDeleted,
  );

  /// Opens a library folder holding the video, and starts the player on it.
  Future<
    ({
      ProviderContainer container,
      FakeMediaPlayer player,
      FakePlaybackSourceGateway sources,
      FakePlaybackPositionStore positions,
    })
  >
  openPlayer(
    WidgetTester tester, {
    FakePlaybackPositionStore? positions,
    FakePlaybackSourceGateway? sources,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    Size size = const Size(1440, 1000),
    bool play = true,
    bool settle = true,
  }) async {
    final catalog = FakeCatalogGateway(
      listings: {
        FileType.video: loadedDetails([aVideo().file]),
      },
    );
    catalog.details[uuid] = FileDetailsOutcome.read(details: aVideo());

    final player = FakeMediaPlayer();
    final resolved = sources ?? FakePlaybackSourceGateway();
    final store = positions ?? FakePlaybackPositionStore();

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: size,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(catalog),
        videoPlayerProvider.overrideWithValue(player),
        playbackSourceGatewayProvider.overrideWithValue(resolved),
        playbackPositionsProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => now),
      ],
    );

    await tester.openFolderHolding(FileType.video);
    // A video row plays the file now (`openFile`), which is what the play
    // button inside the details used to do. A test that wants the details
    // taps the button beside the row instead.
    if (play) {
      await tester.tap(find.text('Stalker.mkv').first);
      // A player still opening draws a spinner that never settles.
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
      }
    } else {
      await openDetailsOf(tester, 'Stalker.mkv');
    }

    return (
      container: container,
      player: player,
      sources: resolved,
      positions: store,
    );
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  /// A finder scoped to the player, because the detail view behind the
  /// full-screen dialog carries a play button of its own.
  Finder inPlayer(Finder matching) =>
      find.descendant(of: find.byType(VideoPlayerScreen), matching: matching);

  group('the main flow', () {
    testWidgets('GivenAVideoFile_WhenItsDetailsOpen_ThenPlayingIsOffered', (
      tester,
    ) async {
      await openPlayer(tester, play: false);

      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    });

    // Step 3: the file is opened from its on-disk path, with no bytes crossing
    // the core boundary (FR-PL-01).
    testWidgets('GivenAVideo_WhenItIsPlayed_ThenTheEngineOpensItsPath', (
      tester,
    ) async {
      final opened = await openPlayer(tester);

      expect(opened.sources.resolved, [uuid]);
      expect(opened.player.opened, ['/home/owner/videos/Stalker.mkv']);
      expect(opened.player.startedAt, [Duration.zero]);
    });

    testWidgets('GivenPlayback_WhenItIsRunning_ThenPauseIsOffered', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.pause), findsOneWidget);
    });

    // Step 4 / FR-PL-02.
    testWidgets('GivenPlayback_WhenPauseIsPressed_ThenTheEngineIsPaused', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.pause));
      await tester.pumpAndSettle();

      expect(opened.player.pauseCount, 1);
    });

    testWidgets('GivenPausedPlayback_WhenPlayIsPressed_ThenItResumes', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.pause));
      await tester.pumpAndSettle();

      await tester.tap(inPlayer(find.byIcon(Icons.play_arrow)));
      await tester.pumpAndSettle();

      expect(opened.player.playCount, 1);
    });

    testWidgets('GivenPlayback_WhenSeekingForward_ThenTheEngineMovesOn', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(
        const Duration(minutes: 1),
        duration: const Duration(minutes: 90),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.forward_10));
      await tester.pumpAndSettle();

      expect(opened.player.seeks, [const Duration(seconds: 70)]);
    });

    // Where the video has got to, beside the slider. The only assertions on
    // this label lived in the audio player's tests, which went with audio.
    testWidgets(
      'GivenPlayback_WhenThePositionIsReported_ThenItAndTheLengthShow',
      (tester) async {
        final opened = await openPlayer(tester);
        opened.player.reportPosition(
          const Duration(minutes: 1, seconds: 5),
          duration: const Duration(minutes: 4, seconds: 30),
        );
        await tester.pumpAndSettle();

        expect(inPlayer(find.text('01:05')), findsOneWidget);
        expect(inPlayer(find.text('04:30')), findsOneWidget);
      },
    );

    testWidgets('GivenAVideoPastTheHour_WhenItIsPlaying_ThenTheHoursShow', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(
        const Duration(hours: 1, minutes: 2, seconds: 3),
        duration: const Duration(hours: 2, minutes: 41),
      );
      await tester.pumpAndSettle();

      expect(inPlayer(find.text('1:02:03')), findsOneWidget);
      expect(inPlayer(find.text('2:41:00')), findsOneWidget);
    });

    testWidgets('GivenNoKnownLength_WhenItIsPlaying_ThenTheLengthIsBlank', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(inPlayer(find.text('00:03')), findsOneWidget);
      expect(inPlayer(find.text('--:--')), findsOneWidget);
    });

    testWidgets('GivenPlaybackNearTheStart_WhenSeekingBack_ThenItStopsAtZero', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.replay_10));
      await tester.pumpAndSettle();

      expect(opened.player.seeks, [Duration.zero]);
    });

    testWidgets('GivenPlayback_WhenFullScreenIsToggled_ThenTheControlsGoAway', (
      tester,
    ) async {
      await openPlayer(tester);

      await tester.tap(find.byIcon(Icons.fullscreen));
      await tester.pumpAndSettle();

      expect(inPlayer(find.byIcon(Icons.pause)), findsNothing);
      expect(inPlayer(find.byIcon(Icons.play_arrow)), findsNothing);
    });

    // Step 7 / FR-PL-09.
    testWidgets(
      'GivenPlaybackStops_WhenThePlayerIsClosed_ThenThePositionIsKept',
      (tester) async {
        final opened = await openPlayer(tester);
        opened.player.reportPosition(const Duration(minutes: 12));
        await tester.pumpAndSettle();

        await tester.tap(inPlayer(find.byIcon(Icons.close)));
        await tester.pumpAndSettle();

        expect(opened.positions.recorded, isNotEmpty);
        expect(opened.positions.recorded.last.fileUuid, uuid);
        expect(
          opened.positions.recorded.last.position,
          const Duration(minutes: 12),
        );
        expect(opened.player.stopCount, 1);
      },
    );

    // A file watched to the end has no position left to resume from.
    testWidgets('GivenPlaybackReachesTheEnd_WhenItDoes_ThenNoPositionIsKept', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(const Duration(minutes: 88));
      await tester.pumpAndSettle();

      opened.player.report(
        const PlaybackStatus(hasEnded: true, position: Duration(minutes: 90)),
      );
      await tester.pumpAndSettle();

      expect(opened.positions.forgotten, contains(uuid));
    });
  });

  // AF-01: the file is absent from disk.
  group('a file that is not there', () {
    Future<
      ({
        ProviderContainer container,
        FakeMediaPlayer player,
        FakePlaybackSourceGateway sources,
        FakePlaybackPositionStore positions,
      })
    >
    openMissing(WidgetTester tester) => openPlayer(
      tester,
      sources: FakePlaybackSourceGateway()
        ..outcomes.add(FakePlaybackSourceGateway.missingOnDisk),
    );

    testWidgets('GivenTheFileIsGone_WhenItIsPlayed_ThenItIsReportedAsMissing', (
      tester,
    ) async {
      await openMissing(tester);

      expect(find.text(messages(tester).videoFileMissing), findsOneWidget);
    });

    testWidgets('GivenTheFileIsGone_WhenItIsPlayed_ThenNothingIsOpened', (
      tester,
    ) async {
      final opened = await openMissing(tester);

      expect(opened.player.opened, isEmpty);
    });

    testWidgets('GivenTheFileIsGone_WhenItIsReported_ThenARescanIsOffered', (
      tester,
    ) async {
      await openMissing(tester);

      expect(find.text(messages(tester).detailsRescan), findsOneWidget);
    });
  });

  // AF-02: the file cannot be decoded.
  group('a file the engine cannot read', () {
    testWidgets('GivenADecodeFailure_WhenItIsReported_ThenTheOwnerIsTold', (
      tester,
    ) async {
      final opened = await openPlayer(tester);

      opened.player.report(const PlaybackStatus(failedToDecode: true));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).videoCannotDecode), findsOneWidget);
    });

    // FR-PL-10: the application carries on. The shell is still behind it.
    testWidgets(
      'GivenADecodeFailure_WhenItIsReported_ThenTheShellIsStillThere',
      (tester) async {
        final opened = await openPlayer(tester);

        opened.player.report(const PlaybackStatus(failedToDecode: true));
        await tester.pumpAndSettle();

        expect(find.byType(ShellScreen), findsOneWidget);
      },
    );

    // A codec nobody has is not fixed by indexing again.
    testWidgets('GivenADecodeFailure_WhenItIsReported_ThenNoRescanIsOffered', (
      tester,
    ) async {
      final opened = await openPlayer(tester);

      opened.player.report(const PlaybackStatus(failedToDecode: true));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).detailsRescan), findsNothing);
    });
  });

  // AF-03: the file carries no subtitle or alternative audio track.
  group('a file with nothing to choose', () {
    testWidgets('GivenNoSubtitles_WhenTheMenuIsOpened_ThenItSaysSo', (
      tester,
    ) async {
      await openPlayer(tester);

      await tester.tap(find.byIcon(Icons.subtitles_outlined));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).videoNoSubtitles), findsOneWidget);
    });

    testWidgets('GivenNoAlternativeAudio_WhenTheMenuIsOpened_ThenItSaysSo', (
      tester,
    ) async {
      await openPlayer(tester);

      await tester.tap(find.byIcon(Icons.multitrack_audio));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).videoNoAudioTracks), findsOneWidget);
    });

    // The control is present either way — silently absent would read as the
    // application not supporting tracks at all.
    testWidgets('GivenNoTracks_WhenThePlayerIsShown_ThenTheControlsRemain', (
      tester,
    ) async {
      await openPlayer(tester);

      expect(find.byIcon(Icons.subtitles_outlined), findsOneWidget);
      expect(find.byIcon(Icons.multitrack_audio), findsOneWidget);
    });
  });

  group('choosing tracks', () {
    /// Reports a file carrying two subtitle tracks and two audio tracks.
    Future<FakeMediaPlayer> withTracks(WidgetTester tester) async {
      final opened = await openPlayer(tester);

      opened.player.report(
        const PlaybackStatus(
          isPlaying: true,
          subtitleTracks: [
            MediaTrack(id: 'sub-en', title: 'English'),
            MediaTrack(id: 'sub-pt', title: 'Portugues'),
          ],
          audioTracks: [
            MediaTrack(id: 'aud-ru', title: 'Russian'),
            MediaTrack(id: 'aud-en', title: 'English dub'),
          ],
        ),
      );
      await tester.pumpAndSettle();

      return opened.player;
    }

    // Step 5 / FR-PL-03.
    testWidgets('GivenSubtitleTracks_WhenOneIsChosen_ThenTheEngineSwitches', (
      tester,
    ) async {
      final player = await withTracks(tester);

      await tester.tap(find.byIcon(Icons.subtitles_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Portugues'));
      await tester.pumpAndSettle();

      expect(player.subtitleSelections, ['sub-pt']);
    });

    testWidgets('GivenSubtitlesOn_WhenTheyAreTurnedOff_ThenTheEngineIsTold', (
      tester,
    ) async {
      final player = await withTracks(tester);

      await tester.tap(find.byIcon(Icons.subtitles_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text(messages(tester).videoSubtitlesOff));
      await tester.pumpAndSettle();

      expect(player.subtitleSelections, [null]);
    });

    // Step 6 / FR-PL-04.
    testWidgets('GivenAudioTracks_WhenOneIsChosen_ThenTheEngineSwitches', (
      tester,
    ) async {
      final player = await withTracks(tester);

      await tester.tap(find.byIcon(Icons.multitrack_audio));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English dub'));
      await tester.pumpAndSettle();

      expect(player.audioSelections, ['aud-en']);
    });
  });

  // AF-04: a resume position exists.
  group('a video already started', () {
    FakePlaybackPositionStore storeWithPosition() => FakePlaybackPositionStore({
      uuid: PlaybackPosition(
        fileUuid: uuid,
        position: const Duration(minutes: 42),
        updatedAt: now,
      ),
    });

    testWidgets('GivenAResumePosition_WhenTheVideoIsOpened_ThenItAsksFirst', (
      tester,
    ) async {
      final opened = await openPlayer(tester, positions: storeWithPosition());

      expect(find.text(messages(tester).videoResume), findsOneWidget);
      expect(find.text(messages(tester).videoStartOver), findsOneWidget);
      expect(opened.player.opened, isEmpty);
    });

    testWidgets('GivenThePrompt_WhenResumeIsChosen_ThenItOpensAtThatPosition', (
      tester,
    ) async {
      final opened = await openPlayer(tester, positions: storeWithPosition());

      await tester.tap(find.text(messages(tester).videoResume));
      await tester.pumpAndSettle();

      expect(opened.player.startedAt, [const Duration(minutes: 42)]);
    });

    testWidgets('GivenThePrompt_WhenStartOverIsChosen_ThenItOpensAtZero', (
      tester,
    ) async {
      final opened = await openPlayer(tester, positions: storeWithPosition());

      await tester.tap(find.text(messages(tester).videoStartOver));
      await tester.pumpAndSettle();

      expect(opened.player.startedAt, [Duration.zero]);
      expect(opened.positions.forgotten, contains(uuid));
    });

    testWidgets('GivenNoResumePosition_WhenTheVideoIsOpened_ThenItJustPlays', (
      tester,
    ) async {
      final opened = await openPlayer(tester);

      expect(find.text(messages(tester).videoResume), findsNothing);
      expect(opened.player.opened, hasLength(1));
    });
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenThePlayerOpens_ThenItRendersInThatBrightness',
        (tester) async {
          await openPlayer(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(VideoPlayerScreen))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenThePlayerOpens_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openPlayer(tester, locale: locale);

          await tester.tap(find.byIcon(Icons.subtitles_outlined));
          await tester.pumpAndSettle();

          expect(
            find.textContaining(RegExp('video[A-Z]'), findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });

  group('drawn from Bifrost', () {
    FakePlaybackPositionStore storeWithPosition() => FakePlaybackPositionStore({
      uuid: PlaybackPosition(
        fileUuid: uuid,
        position: const Duration(minutes: 42),
        updatedAt: now,
      ),
    });

    /// Every word, glyph, button edge and button fill the player draws under
    /// its bar, measured against what it is drawn on: words at 4.5:1, the
    /// rest at 3:1. A filled button's label is measured on its fill, and
    /// everything else on the surround.
    Map<String, ({double ratio, double minimum})> measureOnTheSurround(
      WidgetTester tester,
    ) {
      final screen = find.byType(VideoPlayerScreen);
      final surround = Theme.of(
        tester.element(screen),
      ).extension<PlaybackColors>()!.surround;
      Color fillOf(Element button) => tester
          .widget<Material>(
            find
                .descendant(
                  of: find.byWidget(button.widget),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color!;

      final measured = <String, ({double ratio, double minimum})>{};
      for (final element
          in find
              .descendant(of: screen, matching: find.byType(RichText))
              .evaluate()) {
        if (element.findAncestorWidgetOfExactType<AppBar>() != null) continue;
        final text = element.widget as RichText;
        final icon = element.findAncestorWidgetOfExactType<Icon>();
        Element? filled;
        element.visitAncestorElements((ancestor) {
          if (ancestor.widget is FilledButton) filled = ancestor;
          return filled == null;
        });
        final ground = filled == null ? surround : fillOf(filled!);
        final what = icon == null
            ? 'words "${text.text.toPlainText()}"'
            : 'glyph ${icon.icon!.codePoint.toRadixString(16)}';
        measured['$what on ${filled == null ? 'the surround' : 'its fill'}'] = (
          ratio: contrastRatio(text.text.style!.color!, ground),
          minimum: icon == null ? 4.5 : 3,
        );
      }
      for (final element
          in find
              .descendant(of: screen, matching: find.byType(OutlinedButton))
              .evaluate()) {
        final side =
            (tester
                        .widget<Material>(
                          find
                              .descendant(
                                of: find.byWidget(element.widget),
                                matching: find.byType(Material),
                              )
                              .first,
                        )
                        .shape!
                    as OutlinedBorder)
                .side;
        measured['the edge of an outlined button'] = (
          ratio: contrastRatio(side.color, surround),
          minimum: 3,
        );
      }
      for (final element
          in find
              .descendant(of: screen, matching: find.byType(FilledButton))
              .evaluate()) {
        measured['the fill of a filled button'] = (
          ratio: contrastRatio(fillOf(element), surround),
          minimum: 3,
        );
      }

      return measured;
    }

    // Decision 6: what the player says on the surround is read there, in
    // both themes. Its words were already `onSurround`; the buttons were the
    // theme's.
    for (final (theme, themeMode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      for (final (state, positions, sources, undecodable) in [
        ('AResumePoint', storeWithPosition, () => null, false),
        (
          'AMissingFile',
          () => null,
          () =>
              FakePlaybackSourceGateway()
                ..outcomes.add(FakePlaybackSourceGateway.missingOnDisk),
          false,
        ),
        ('AFileThatCannotBePlayed', () => null, () => null, true),
      ]) {
        testWidgets('GivenTheVideoPlayerIn${theme}Showing$state'
            '_WhenDrawn_ThenItsWordsAreOnSurroundAndReachAA', (tester) async {
          final opened = await openPlayer(
            tester,
            themeMode: themeMode,
            positions: positions(),
            sources: sources(),
          );
          if (undecodable) {
            opened.player.report(const PlaybackStatus(failedToDecode: true));
            await tester.pumpAndSettle();
          }

          expect(
            tester.groundOf(VideoPlayerScreen),
            PlaybackColors.standard.surround,
          );
          final measured = measureOnTheSurround(tester);
          expect(measured, isNotEmpty);
          final failing = [
            for (final MapEntry(key: what, value: m) in measured.entries)
              if (m.ratio < m.minimum) what,
          ];
          expect(
            failing,
            isEmpty,
            reason: [
              for (final MapEntry(key: what, value: m) in measured.entries)
                '$what: ${m.ratio.toStringAsFixed(2)}:1',
            ].join(', '),
          );
        });
      }
    }

    // The failure is the shared failure layout, its icon in the
    // surround's foreground at the layout's 24 px (it was the error colour
    // at 32 px before the layout was shared).
    for (final (theme, themeMode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      for (final (state, missing, glyph) in [
        ('AMissingFile', true, Icons.search_off),
        ('AFileThatCannotBePlayed', false, Icons.videocam_off_outlined),
      ]) {
        testWidgets(
          'GivenTheVideoPlayerIn${theme}Showing$state'
          '_WhenDrawn_ThenItIsTheSharedFailureLayoutWithItsIconOnSurroundAt24',
          (tester) async {
            final opened = await openPlayer(
              tester,
              themeMode: themeMode,
              sources: missing
                  ? (FakePlaybackSourceGateway()
                      ..outcomes.add(FakePlaybackSourceGateway.missingOnDisk))
                  : null,
            );
            if (!missing) {
              opened.player.report(const PlaybackStatus(failedToDecode: true));
              await tester.pumpAndSettle();
            }

            expect(inPlayer(find.byType(ShellFailureLayout)), findsOneWidget);
            final icon = inPlayer(find.byIcon(glyph));
            expect(tester.getSize(icon), const Size.square(BifrostSpace.s24));
            const playback = PlaybackColors.standard;
            expect(tester.wordsColourOf(icon), playback.onSurround);
            expect(
              contrastRatio(tester.wordsColourOf(icon), playback.surround),
              greaterThanOrEqualTo(3),
            );
          },
        );
      }
    }

    // Review Focus 4: the surround is the file's, black whatever the theme;
    // the bar and the controls are the application's, and follow the theme
    // it was told to use rather than the system's.
    for (final (chosen, system) in [
      (ThemeMode.light, Brightness.light),
      (ThemeMode.light, Brightness.dark),
      (ThemeMode.dark, Brightness.light),
      (ThemeMode.dark, Brightness.dark),
    ]) {
      final name = chosen == ThemeMode.dark ? 'Dark' : 'Light';
      final other = system == Brightness.dark ? 'Dark' : 'Light';
      testWidgets('Given${name}ChosenOnA${other}System'
          '_WhenAVideoPlays_ThenTheSurroundIsBlackAndTheControlsFollowTheApp', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = system;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final expected = chosen == ThemeMode.dark
            ? Brightness.dark
            : Brightness.light;
        await openPlayer(tester, themeMode: chosen);

        final surround = PlaybackColors.standard.surround;
        expect(tester.groundOf(VideoPlayerScreen), surround);
        expect(
          tester
              .widget<ColoredBox>(
                find
                    .descendant(
                      of: find.byType(VideoSurface),
                      matching: find.byType(ColoredBox),
                    )
                    .first,
              )
              .color,
          surround,
        );
        final colours = BifrostColors.of(
          tester.element(find.byType(VideoPlayerScreen)),
        );
        final controls = tester.surfaceAround(
          inPlayer(find.byTooltip(messages(tester).videoSeekForward)),
        );
        // The theme's surface: the panel tone Bifrost's slider is drawn
        // for (its unfilled track is 3:1 or more there).
        expect(controls, colours.surface);
        final bar = tester.surfaceAround(
          inPlayer(find.byTooltip(messages(tester).videoClose)),
        );
        for (final surface in [controls, bar]) {
          expect(ThemeData.estimateBrightnessForColor(surface), expected);
        }
      });
    }

    // Decision 21.
    testWidgets('GivenTheVideoPlayer_WhenOpened'
        '_ThenItsBarIsMaterialsHeightWithTheFilesNameAndItsCloseButton', (
      tester,
    ) async {
      await openPlayer(tester);

      tester.expectACompactViewerBar(
        VideoPlayerScreen,
        title: 'Stalker.mkv',
        closeTooltip: messages(tester).videoClose,
      );
    });

    testWidgets('GivenTheControls_WhenDrawn_ThenTheSeekIsTheThemesSlider', (
      tester,
    ) async {
      final opened = await openPlayer(tester);
      opened.player.reportPosition(
        const Duration(minutes: 1),
        duration: const Duration(minutes: 90),
      );
      await tester.pumpAndSettle();

      final seek = inPlayer(find.byType(Slider));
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
        reason: 'the theme\'s slider, with no SliderTheme of its own',
      );
      expect(
        SliderTheme.of(tester.element(seek)).trackHeight,
        BifrostSizes.sliderTrack,
      );
    });

    // The video's opening, as every other wait (Decision 17).
    testWidgets(
      'GivenAVideoOpening_WhenDrawn_ThenItIsTheSharedLoadingStateOnTheSurround',
      (tester) async {
        final pending = _PendingSources();
        await openPlayer(tester, sources: pending, settle: false);

        expect(inPlayer(find.byType(ShellLoadingView)), findsOneWidget);
        expect(
          inPlayer(find.byType(CircularProgressIndicator)),
          findsOneWidget,
        );
        expect(
          tester.groundOf(VideoPlayerScreen),
          PlaybackColors.standard.surround,
        );

        pending.answer.complete(
          const PlaybackSourceOutcome.resolved(
            source: PlaybackSource(uuid: uuid, path: '/videos/Stalker.mkv'),
          ),
        );
        await tester.pumpAndSettle();
        expect(inPlayer(find.byType(ShellLoadingView)), findsNothing);
      },
    );

    // Review Focus 5, as it was before: the route's barrier is not
    // dismissible (`barrierDismissible == false`), and the full-screen page
    // covers it, so a tap lands on the page and nothing leaves.
    testWidgets('GivenTheVideoPlayer_WhenItsBarrierIsTapped_ThenItStays', (
      tester,
    ) async {
      final opened = await openPlayer(tester);

      final route = ModalRoute.of(
        tester.element(find.byType(VideoPlayerScreen)),
      )!;
      expect(route.barrierDismissible, isFalse);
      await tester.tapAt(const Offset(1, 999));
      await tester.pumpAndSettle();

      expect(find.byType(VideoPlayerScreen), findsOneWidget);
      expect(opened.player.stopCount, 0);
    });

    // Review Focus 5, as it was before: the player's keys are space, the
    // arrows and F, and Escape is none of them; the route's own dismissal is
    // off, as its barrier is not dismissible. So Escape neither closes the
    // player nor leaves full screen, wherever the screen puts the focus.
    for (final (state, fullScreen, resume) in [
      ('Playing', false, false),
      ('PlayingFullScreen', true, false),
      ('AskingWhereToStart', false, true),
    ]) {
      testWidgets('GivenTheVideoPlayer${state}_WhenEscapeIsPressed'
          '_ThenNothingChanges', (tester) async {
        final opened = await openPlayer(
          tester,
          positions: resume ? storeWithPosition() : null,
        );
        if (fullScreen) {
          await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
          await tester.pumpAndSettle();
          expect(inPlayer(find.byType(AppBar)), findsNothing);
        }

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.byType(VideoPlayerScreen), findsOneWidget);
        expect(
          inPlayer(find.byType(AppBar)),
          fullScreen ? findsNothing : findsOneWidget,
        );
        if (resume) {
          expect(find.text(messages(tester).videoResume), findsOneWidget);
        }
        expect(opened.player.stopCount, 0);
      });
    }

    // FR-PL-02: full screen hides what is drawn around the picture, the
    // page's bar and the controls under it, and leaves the picture where it
    // was, on the surround, with its state.
    testWidgets('GivenFullScreen_WhenToggled_ThenOnlyTheBarIsHidden', (
      tester,
    ) async {
      await openPlayer(tester);
      final surface = tester.element(inPlayer(find.byType(VideoSurface)));

      await tester.tap(find.byIcon(Icons.fullscreen));
      await tester.pumpAndSettle();

      expect(inPlayer(find.byType(AppBar)), findsNothing);
      expect(inPlayer(find.byIcon(Icons.forward_10)), findsNothing);
      expect(
        tester.getRect(inPlayer(find.byType(VideoSurface))),
        Offset.zero & const Size(1440, 1000),
      );
      expect(
        tester.element(inPlayer(find.byType(VideoSurface))),
        same(surface),
      );
      expect(
        tester.groundOf(VideoPlayerScreen),
        PlaybackColors.standard.surround,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pumpAndSettle();

      expect(inPlayer(find.byType(AppBar)), findsOneWidget);
      expect(inPlayer(find.byIcon(Icons.forward_10)), findsOneWidget);
      expect(
        tester.element(inPlayer(find.byType(VideoSurface))),
        same(surface),
      );
    });

    // The plan's global constraint: every bar at 1.5× and at 2×.
    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, positions, sources) in [
        ('Playing', () => null, () => null),
        ('AskingWhereToStart', storeWithPosition, () => null),
        (
          'ShowingAMissingFile',
          () => null,
          () =>
              FakePlaybackSourceGateway()
                ..outcomes.add(FakePlaybackSourceGateway.missingOnDisk),
        ),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenTheVideoPlayerIs${state}_ThenNothingOverflows', (
          tester,
        ) async {
          scaleTheText(tester, scale);
          final opened = await openPlayer(
            tester,
            size: const Size(1024, 640),
            positions: positions(),
            sources: sources(),
          );
          opened.player.reportPosition(
            const Duration(hours: 1, minutes: 2, seconds: 3),
            duration: const Duration(hours: 2, minutes: 41),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(VideoPlayerScreen), findsOneWidget);
        });
      }
    }
  });
}

/// Sources that answer only when the test says so: a video still opening.
class _PendingSources extends FakePlaybackSourceGateway {
  final Completer<PlaybackSourceOutcome> answer = Completer();

  @override
  Future<PlaybackSourceOutcome> resolve({required String uuid}) {
    resolved.add(uuid);

    return answer.future;
  }
}
