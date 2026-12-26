import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/indexing/domain/index_gateway.dart';
import 'package:alexandria_ui/features/indexing/domain/index_run.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/misc.dart';

import 'fake_catalog_gateway.dart';
import 'fake_index_gateway.dart';
import 'fake_media_player.dart';
import 'fake_playback.dart';

/// A shell that plays a track and reports an index run: what fills its
/// footer, the player bar above the activity strip.
///
/// [busyShellOverrides] puts the fakes behind both in place, with the runs
/// polled once an hour so that no poll lands inside a test;
/// [BusyShell.playATrack] and [BusyShell.startARun] fill each. A test that
/// starts a run disposes its container before it ends, which stops the poll
/// (as `startup_recheck_test.dart` does).
List<Override> busyShellOverrides() => [
  audioPlayerProvider.overrideWithValue(FakeMediaPlayer()),
  playbackSourceGatewayProvider.overrideWithValue(
    FakePlaybackSourceGateway()..pathFor = (uuid) => '/music/$uuid',
  ),
  coverGatewayProvider.overrideWithValue(FakeCoverGateway()),
  indexGatewayProvider.overrideWithValue(FakeIndexGateway()),
  runPollIntervalProvider.overrideWithValue(const Duration(hours: 1)),
];

/// The run [BusyShell.startARun] reports: a library two thirds indexed.
const IndexRun busyRun = IndexRun(
  runId: 'run-music',
  root: '/home/owner/Music',
  status: IndexRunStatus.running,
  phase: IndexRunPhase.processing,
  total: 12264,
  processed: 8412,
);

/// Fills a shell pumped over [busyShellOverrides].
extension BusyShell on WidgetTester {
  /// Plays a tagged track, as a listing's row does, and settles.
  Future<void> playATrack(ProviderContainer container) async {
    final track = aFile(
      uuid: 'track',
      name: '01 - Maré Alta.flac',
      type: FileType.audio,
    );
    final playback = container.read(audioPlaybackControllerProvider.notifier);
    await playback.play(track, [track]);
    await pumpAndSettle();
  }

  /// Has the strip report [busyRun], and settles.
  Future<void> startARun(ProviderContainer container) async {
    final index = container.read(indexGatewayProvider) as FakeIndexGateway;
    index.activeRunsOutcome = const ActiveRunsOutcome.read(runs: [busyRun]);
    await container.read(activeRunsControllerProvider.notifier).refresh();
    await pumpAndSettle();
  }

  /// Has the run end with nothing left running, and settles past the
  /// outcome's own time on screen.
  Future<void> endTheRun(ProviderContainer container) async {
    final index = container.read(indexGatewayProvider) as FakeIndexGateway;
    index.activeRunsOutcome = const ActiveRunsOutcome.read(runs: []);
    await container.read(activeRunsControllerProvider.notifier).refresh();
    await pumpAndSettle();
    await pump(const Duration(seconds: 5));
    await pumpAndSettle();
  }
}
