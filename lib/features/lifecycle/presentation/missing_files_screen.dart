import 'dart:async';

import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../catalog/domain/file_details.dart';
import '../../catalog/presentation/file_details_view.dart';
import '../../catalog/presentation/music_display_name.dart';
import '../../shell/presentation/async_state_view.dart';
import '../../shell/presentation/dialog_page.dart';
import '../../shell/presentation/icon_beside_text.dart';
import '../../shell/presentation/shell_empty_view.dart';
import '../../shell/presentation/two_line_row.dart';
import '../application/missing_files_controller.dart';

/// The missing-files review (UC-37, FR-LC-08).
///
/// It reviews and it re-scans; it never removes anything. A record whose file
/// is absent is still a record, and BR-16 is explicit that missing is not a
/// reason to delete — so AF-02 routes the owner through the ordinary deletion
/// on the file's own detail view rather than offering a shortcut here.
class MissingFilesScreen extends ConsumerWidget {
  /// Creates the screen.
  const MissingFilesScreen({super.key});

  /// Presents the screen over [context] (main flow step 1).
  static Future<void> show(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => const Dialog.fullscreen(child: MissingFilesScreen()),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final missing = ref.watch(missingFilesControllerProvider);
    // Null until the libraries have been read: a file is not said to be
    // outside every library on the strength of a list not loaded yet.
    final roots = ref
        .watch(librariesControllerProvider)
        .value
        ?.map((library) => library.rootPath)
        .toList();

    return DialogPage(
      title: Text(l10n.missingFilesTitle),
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: l10n.preferencesClose,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              l10n.missingFilesExplanation,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: BifrostSpace.s16),
          const _RescanButton(),
          const SizedBox(height: BifrostSpace.s16),
          Expanded(
            child: AsyncStateView(
              value: missing,
              onRetry: ref.read(missingFilesControllerProvider.notifier).reload,
              isEmpty: (rows) => rows.isEmpty,
              // AF-01: nothing is missing, which is a state and not a
              // failure — and the good outcome besides.
              emptyBuilder: (context) => ShellStateScroll(
                child: ShellEmptyView(message: l10n.missingFilesNone),
              ),
              builder: (context, rows) {
                // AF-03: a record outside every library — one whose library
                // moved away from it — is marked as such: it is missing for a
                // reason the review can name.
                final unregistered = [
                  for (final row in rows)
                    roots != null &&
                        !isUnderRegisteredFolder(row.file.path, roots),
                ];
                final marked = unregistered.contains(true);

                // The list ends with its last gap: the page runs to the
                // window's edge.
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: BifrostSpace.s24),
                  itemCount: rows.length,
                  itemBuilder: (context, index) => _MissingTile(
                    details: rows[index],
                    fromUnregisteredFolder: unregistered[index],
                    height: _MissingTile.heightIn(context, marked: marked),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Step 4: a re-scan over everything cataloged (UC-07).
class _RescanButton extends ConsumerWidget {
  const _RescanButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final runs = ref.watch(indexRunsControllerProvider);

    return Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        onPressed: runs.refreshStarting ? null : () => unawaited(_rescan(ref)),
        icon: const Icon(Icons.refresh),
        label: Text(l10n.missingFilesRescan),
      ),
    );
  }

  /// Step 5: what the re-scan found again leaves the review, which is the
  /// review being read from the core again once the run has been asked for.
  Future<void> _rescan(WidgetRef ref) async {
    await ref.read(indexRunsControllerProvider.notifier).startRefresh();
    await ref.read(missingFilesControllerProvider.notifier).reload();
  }
}

/// One missing file, with the path it was last known at (step 3).
///
/// Its name over its path, each cut with an ellipsis, and under them, where
/// the file is from a folder no longer registered, that mark as a line of
/// its own: a row of three lines where a two-line row (`TwoLineRow`) has two,
/// so a `ListTile` of its own at the one height every row of the list keeps
/// ([heightIn]).
class _MissingTile extends ConsumerWidget {
  const _MissingTile({
    required this.details,
    required this.fromUnregisteredFolder,
    required this.height,
  });

  final FileDetails details;
  final bool fromUnregisteredFolder;

  /// The height every row of the list is drawn at ([heightIn]).
  final double height;

  /// The height of every row of the review in [context]: a two-line row's,
  /// and one small line more where [marked], when any row of the list
  /// carries the unregistered-folder mark. So the list keeps one height,
  /// and a list with no mark is not taller for it.
  static double heightIn(BuildContext context, {required bool marked}) {
    final two = TwoLineRow.heightIn(context);
    if (!marked) return two;

    final small = ListTileTheme.of(context).subtitleTextStyle;
    assert(
      small?.fontSize != null && small?.height != null,
      'A row is measured from the theme\'s text styles, which Bifrost gives '
      'a size and a line height: $small',
    );

    return two +
        MediaQuery.textScalerOf(context).scale(small!.fontSize!) *
            small.height!;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final small = ListTileTheme.of(context).subtitleTextStyle;
    final file = details.file;

    return ListTile(
      minTileHeight: height,
      minVerticalPadding: BifrostSpace.s8,
      leading: const Icon(Icons.help_outline),
      // The lines are the title's, not a subtitle: a tile with a subtitle
      // sizes itself by Material's two- and three-line rules, and the list
      // keeps one height.
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(displayName(file), maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(
            file.path,
            style: small,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (fromUnregisteredFolder)
            IconBesideText.error(
              l10n.missingFilesUnregisteredFolder,
              style: theme.textTheme.bodySmall,
              iconSize: BifrostSpace.s16,
              maxLines: 1,
            ),
        ],
      ),
      // AF-02: what to do about a record is decided on the record's own detail
      // view, where deletion lives. Nothing is removed from here.
      trailing: TextButton(
        onPressed: () =>
            unawaited(FileDetailsView.show(context, ref, file.uuid)),
        child: Text(l10n.missingFilesOpenDetails),
      ),
    );
  }
}
