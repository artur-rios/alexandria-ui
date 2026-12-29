import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../catalog/presentation/file_details_view.dart';
import '../../catalog/presentation/music_display_name.dart';
import '../../shell/presentation/icon_beside_text.dart';
import '../application/audio_playback_state.dart';

/// The music playing, docked at the bottom of the shell (libraries-only
/// design §6).
///
/// It takes no height when nothing is loaded, like the activity strip below
/// it, so the shell is unchanged for anyone not listening. While a track is
/// loaded it stays whatever the owner browses to: that is the point of a bar
/// rather than a player screen.
class PlayerBar extends ConsumerWidget {
  /// Creates the bar.
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(audioPlaybackControllerProvider);
    if (!state.isLoaded) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final controller = ref.read(audioPlaybackControllerProvider.notifier);
    final current = state.current;

    // No ground and no line of its own: it is drawn in the shell's footer,
    // a panel of its own, whose surface its ink lands on.
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Decision 17: nothing playable is a failure, said in a line; a
          // skipped track is a warning, its icon in the warning colour beside
          // words in the bar's own.
          if (state.failure != null)
            _Notice(
              line: IconBesideText.error(
                l10n.playerNothingPlayable,
                style: theme.textTheme.bodySmall,
                iconSize: BifrostSpace.s16,
              ),
              action: TextButton(
                onPressed: () => ref
                    .read(indexRunsControllerProvider.notifier)
                    .startRefresh(),
                child: Text(l10n.playerRescan),
              ),
            )
          else if (state.skippedName case final String skipped)
            _Notice(
              line: IconBesideText(
                text: l10n.playerSkipped(skipped),
                icon: Icons.warning_amber,
                colour: BifrostColors.of(context).warning,
                style: theme.textTheme.bodySmall,
                iconSize: BifrostSpace.s16,
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BifrostSpace.s16,
              vertical: BifrostSpace.s8,
            ),
            child: Row(
              children: [
                _Cover(state: state),
                const SizedBox(width: BifrostSpace.s16),
                Expanded(
                  flex: 2,
                  child: current == null
                      ? const SizedBox.shrink()
                      : InkWell(
                          onTap: () =>
                              FileDetailsView.show(context, ref, current.uuid),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                musicTitle(current),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                              if (musicByline(current) case final String by)
                                Text(
                                  by,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: BifrostColors.of(context).muted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
                IconButton(
                  tooltip: l10n.playerPrevious,
                  icon: const Icon(Icons.skip_previous),
                  onPressed: current == null ? null : controller.previous,
                ),
                IconButton(
                  tooltip: state.playing ? l10n.playerPause : l10n.playerPlay,
                  icon: Icon(state.playing ? Icons.pause : Icons.play_arrow),
                  onPressed: current == null ? null : controller.togglePlaying,
                ),
                IconButton(
                  tooltip: l10n.playerNext,
                  icon: const Icon(Icons.skip_next),
                  onPressed: state.index + 1 < state.queue.length
                      ? controller.next
                      : null,
                ),
                const SizedBox(width: BifrostSpace.s8),
                Expanded(flex: 3, child: _Seek(state: state)),
                IconButton(
                  tooltip: l10n.playerClose,
                  icon: const Icon(Icons.close),
                  onPressed: controller.stop,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The loaded track's front cover, with Bifrost's cover corner; a track
/// without one shows the theme's container with a muted note.
class _Cover extends StatelessWidget {
  const _Cover({required this.state});

  final AudioPlaybackState state;

  @override
  Widget build(BuildContext context) {
    const size = 48.0;
    final cover = state.cover;
    final colours = BifrostColors.of(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(BifrostRadius.cover),
      child: SizedBox.square(
        dimension: size,
        child: cover == null
            ? ColoredBox(
                color: colours.container,
                child: Icon(Icons.music_note_outlined, color: colours.muted),
              )
            : Image.memory(cover, fit: BoxFit.cover, gaplessPlayback: true),
      ),
    );
  }
}

class _Seek extends ConsumerWidget {
  const _Seek({required this.state});

  final AudioPlaybackState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final duration = state.duration;
    final position = duration == null || state.position <= duration
        ? state.position
        : duration;

    String clock(Duration value) => formatDuration(value.inMilliseconds / 1000);
    final times = theme.textTheme.bodySmall?.copyWith(
      color: BifrostColors.of(context).muted,
    );

    return Row(
      children: [
        Text(clock(position), style: times),
        Expanded(
          child: Slider(
            value: duration == null ? 0 : position.inMilliseconds.toDouble(),
            max: duration == null || duration == Duration.zero
                ? 1
                : duration.inMilliseconds.toDouble(),
            onChanged: duration == null || state.current == null
                ? null
                : (value) => ref
                      .read(audioPlaybackControllerProvider.notifier)
                      .seekTo(Duration(milliseconds: value.round())),
          ),
        ),
        Text(duration == null ? '–:––' : clock(duration), style: times),
      ],
    );
  }
}

/// A line above the bar's row: what happened to the queue, and the answer
/// to it when there is one.
class _Notice extends StatelessWidget {
  const _Notice({required this.line, this.action});

  /// The line itself: an icon beside its words.
  final Widget line;

  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      BifrostSpace.s16,
      BifrostSpace.s8,
      BifrostSpace.s16,
      0,
    ),
    child: Row(
      children: [
        Expanded(child: line),
        ?action,
      ],
    ),
  );
}
