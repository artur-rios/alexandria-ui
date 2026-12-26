import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../shell/presentation/async_state_view.dart';
import '../../shell/presentation/dialog_page.dart';
import '../../shell/presentation/shell_empty_view.dart';
import '../domain/index_run.dart';

/// The files a run could not record (UC-06 AF-08 / core FR-FC-42).
///
/// The other half of the count on the folder's row. "3 files could not be
/// read" is a fact the owner can do nothing with on its own: those files are
/// on disk, in no listing, in no search, and until this screen they were
/// named nowhere outside a log file.
///
/// The path is what the screen is for, so the path is what it shows, whole
/// and selectable — the owner is going to go and look at these files, and a
/// truncated path sends them to the wrong folder. The reason sits under it in
/// the core's own words.
class RunFailuresScreen extends ConsumerWidget {
  /// Creates the screen.
  const RunFailuresScreen({
    required this.runId,
    required this.reportedCount,
    super.key,
  });

  /// The run whose failures are shown.
  final String runId;

  /// How many files the run's own tally says it could not read.
  ///
  /// Carried in from the row that offered this screen, because the core
  /// answers the two separately and on purpose: it records at most a bounded
  /// number of paths per run and the tally keeps counting past the bound, so
  /// a scan that dropped four hundred files names two hundred of them. The
  /// list alone would then quietly contradict the sentence the owner just
  /// read, and the missing half would look like a bug rather than a limit.
  final int reportedCount;

  /// Presents the failures of [runId] over [context].
  ///
  /// [reportedCount] is the run's `failed` tally — the number the row this
  /// was opened from displays.
  static Future<void> show(
    BuildContext context,
    String runId, {
    required int reportedCount,
  }) => showDialog<void>(
    context: context,
    builder: (context) => Dialog.fullscreen(
      child: RunFailuresScreen(runId: runId, reportedCount: reportedCount),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final failures = ref.watch(runFailuresProvider(runId));

    return DialogPage(
      title: Text(l10n.runFailuresTitle),
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: l10n.preferencesClose,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Said before the list: these files are not damaged and nothing
          // was deleted — they were not read, and another run is what tries
          // again.
          Text(l10n.runFailuresExplanation, style: theme.textTheme.bodyMedium),
          const SizedBox(height: BifrostSpace.s24),
          Expanded(
            child: AsyncStateView<List<RunFailure>>(
              value: failures,
              onRetry: () => ref.invalidate(runFailuresProvider(runId)),
              isEmpty: (rows) => rows.isEmpty,
              // A run whose failures are all gone — read after the record
              // was pruned, or a count that came from a different run.
              emptyBuilder: (context) => ShellStateScroll(
                child: ShellEmptyView(message: l10n.runFailuresNone),
              ),
              builder: (context, rows) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Only when the two actually disagree. Saying "the first
                  // 3 of 3" on every clean list would train the owner to
                  // skip the line on the one occasion it matters.
                  if (rows.length < reportedCount) ...[
                    Text(
                      l10n.runFailuresTruncated(rows.length, reportedCount),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: BifrostColors.of(context).muted,
                      ),
                    ),
                    const SizedBox(height: BifrostSpace.s16),
                  ],
                  Expanded(child: _FailureList(rows: rows)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The rows themselves, so the truncation notice above them stays readable.
///
/// The one list of these pages whose rows are not one height: a path and its
/// reason are read and selected whole, so a row is as tall as its text.
class _FailureList extends StatelessWidget {
  const _FailureList({required this.rows});

  final List<RunFailure> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BifrostColors.of(context);

    // The list ends with its last gap: the page runs to the window's edge.
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: BifrostSpace.s24),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final failure = rows[index];

        return ListTile(
          leading: Icon(Icons.description_outlined, color: colors.error),
          // Selectable, because the next thing the owner does with a path is
          // paste it somewhere.
          title: SelectableText(
            failure.path,
            style: theme.textTheme.bodyMedium,
          ),
          subtitle: failure.reason.isEmpty
              ? null
              : Text(
                  failure.reason,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
                ),
        );
      },
    );
  }
}
