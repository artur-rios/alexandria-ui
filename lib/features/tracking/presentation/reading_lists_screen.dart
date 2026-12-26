import 'dart:async';

import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/failures/failure_messages.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../shell/presentation/async_state_view.dart';
import '../../shell/presentation/confirmation_dialog.dart';
import '../../shell/presentation/dialog_page.dart';
import '../../shell/presentation/icon_beside_text.dart';
import '../../shell/presentation/shell_empty_view.dart';
import '../../shell/presentation/two_line_row.dart';
import '../application/reading_lists_controller.dart';
import '../application/reading_progress_editor.dart';
import '../domain/counted_progress.dart';
import '../domain/reading_list.dart';

/// The reading-lists screen (UC-31, FR-TR-08 … FR-TR-11).
///
/// Reached from the menu bar's Library menu, as watchlists are: a reading list
/// is not a library, so it is not an entry of the left menu (FR-CT-20).
class ReadingListsScreen extends ConsumerWidget {
  /// Creates the screen.
  const ReadingListsScreen({super.key});

  /// Presents the screen over [context] (main flow step 1).
  static Future<void> show(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => const Dialog.fullscreen(child: ReadingListsScreen()),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lists = ref.watch(readingListsControllerProvider);

    return DialogPage(
      title: Text(l10n.readingListsTitle),
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: l10n.preferencesClose,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CreateField(),
          const _Notice(),
          const SizedBox(height: BifrostSpace.s16),
          Expanded(
            child: AsyncStateView(
              value: lists,
              onRetry: ref.read(readingListsControllerProvider.notifier).reload,
              isEmpty: (lists) => lists.isEmpty,
              emptyBuilder: (context) => ShellStateScroll(
                child: ShellEmptyView(message: l10n.readingListsNone),
              ),
              // The cards stand apart by the list's own gap (Bifrost's cards
              // have no margin), and the list ends with its last gap: the
              // page runs to the window's edge.
              builder: (context, lists) => ListView.separated(
                padding: const EdgeInsets.only(bottom: BifrostSpace.s24),
                itemCount: lists.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: BifrostSpace.s8),
                itemBuilder: (context, index) =>
                    _ReadingListTile(readingList: lists[index]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Where a reading list is created (main flow steps 1 and 2).
class _CreateField extends ConsumerStatefulWidget {
  const _CreateField();

  @override
  ConsumerState<_CreateField> createState() => _CreateFieldState();
}

class _CreateFieldState extends ConsumerState<_CreateField> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(readingListsFormProvider);
    final form = ref.read(readingListsFormProvider.notifier);

    // Cleared when the create succeeds, which is the one time the field's text
    // is not the owner's to keep.
    if (state.name.isEmpty && _name.text.isNotEmpty && !state.isCreating) {
      _name.clear();
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _name,
            enabled: !state.isCreating,
            decoration: InputDecoration(
              labelText: l10n.readingListNameLabel,
              // AF-01: marked, and the core is not called.
              errorText: state.nameError == null
                  ? null
                  : l10n.readingListNameEmpty,
            ),
            onChanged: form.editName,
            onSubmitted: (_) => unawaited(form.create()),
          ),
        ),
        const SizedBox(width: BifrostSpace.s16),
        Padding(
          padding: const EdgeInsets.only(top: BifrostSpace.s8),
          child: FilledButton.icon(
            onPressed: state.isCreating ? null : () => unawaited(form.create()),
            icon: const Icon(Icons.add),
            label: Text(l10n.readingListCreate),
          ),
        ),
      ],
    );
  }
}

/// AF-03 and AF-04, and anything else the core refused.
class _Notice extends ConsumerWidget {
  const _Notice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(readingListsFormProvider);
    if (state.notice == ReadingListNotice.none) return const SizedBox.shrink();

    final message = switch (state.notice) {
      ReadingListNotice.alreadyTracked => l10n.readingListAlreadyTracked,
      ReadingListNotice.notFound => l10n.readingListNotFound,
      ReadingListNotice.refused =>
        state.refusal?.localizedMessage(l10n) ?? l10n.readingListNotFound,
      ReadingListNotice.none => '',
    };

    return Padding(
      padding: const EdgeInsets.only(top: BifrostSpace.s8),
      child: Row(
        children: [
          Expanded(
            child: IconBesideText.error(
              message,
              style: Theme.of(context).textTheme.bodySmall,
              iconSize: BifrostSpace.s16,
            ),
          ),
          TextButton(
            onPressed: ref.read(readingListsFormProvider.notifier).acknowledge,
            child: Text(l10n.editorDismiss),
          ),
        ],
      ),
    );
  }
}

/// One reading list, and what it tracks.
class _ReadingListTile extends ConsumerWidget {
  const _ReadingListTile({required this.readingList});

  final ReadingList readingList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return Card(
      child: ExpansionTile(
        // Closed, a list is a name over its count, drawn as a two-line row
        // draws them (one column, not a title over a subtitle, whose
        // baselines Material spaces apart) and at its height whatever the
        // name: every card of the list is one height, and a long name is
        // cut.
        minTileHeight: TwoLineRow.heightIn(context),
        // Closed, no border: Material's default is two clear lines, which
        // would make the card two pixels taller than the row it holds.
        collapsedShape: const Border(),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              readingList.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              l10n.readingListItemCount(readingList.items.length),
              style: ListTileTheme.of(context).subtitleTextStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        trailing: IconButton(
          tooltip: l10n.readingListDelete,
          icon: const Icon(Icons.delete_outline),
          onPressed: () => unawaited(_delete(context, ref)),
        ),
        children: [
          if (readingList.items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(BifrostSpace.s16),
              child: Text(l10n.readingListEmpty),
            )
          else
            for (final item in readingList.items)
              _ItemTile(readingList: readingList, progress: item),
        ],
      ),
    );
  }

  /// Step 6: the confirmation states that the books and comics are preserved
  /// and only the tracking goes (FR-TR-09, BR-07). AF-05 is cancelling it.
  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);

    final confirmed = await ConfirmationDialog.show(
      context,
      title: l10n.readingListDelete,
      message: l10n.readingListDeleteMessage(readingList.name),
      confirmLabel: l10n.readingListDelete,
    );
    if (!confirmed) return;

    await ref.read(readingListsFormProvider.notifier).delete(readingList.uuid);
  }
}

/// One tracked book or comic inside a reading list (UC-32 main flow step 2).
class _ItemTile extends ConsumerWidget {
  const _ItemTile({required this.readingList, required this.progress});

  final ReadingList readingList;
  final ReadingProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final editor = ref.watch(readingProgressEditorProvider);
    final names = ref.watch(trackedReadingItemsProvider).value ?? const {};

    // AF-01: only a comic counts issues; a standalone book has a state and
    // nothing more.
    final countsIssues = progress.targetKind == ReadingTargetKind.comic;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TwoLineRow(
          leading: Icon(
            countsIssues
                ? Icons.auto_stories_outlined
                : Icons.menu_book_outlined,
          ),
          // The name comes from the catalog; a reading list carries only the
          // uuid the core tracks the item by.
          name: Text(
            names[progress.itemUuid] ?? progress.itemUuid,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          line: _progressLabel(l10n, countsIssues),
          onTap: () =>
              ref.read(readingProgressEditorProvider.notifier).open(progress),
          trailing: IconButton(
            tooltip: l10n.readingListRemoveItem,
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: () => unawaited(
              ref
                  .read(readingListsFormProvider.notifier)
                  .removeItem(
                    readingListUuid: readingList.uuid,
                    itemUuid: progress.itemUuid,
                  ),
            ),
          ),
        ),

        // Steps 3 and 4, opened on the item they are about rather than in a
        // dialog: the owner is looking down a list and setting several.
        if (editor.isEditing(progress))
          _ProgressEditor(countsIssues: countsIssues),
      ],
    );
  }

  /// The state, and where in a series the owner is (FR-TR-12, FR-TR-14).
  String _progressLabel(AppLocalizations l10n, bool countsIssues) {
    final state = switch (progress.state) {
      ReadingState.pending => l10n.readStatePending,
      ReadingState.reading => l10n.readStateReading,
      ReadingState.read => l10n.readStateRead,
    };

    // AF-01: a standalone book has no issue to report, so its label is the
    // state and nothing else.
    final current = progress.currentIssue;
    if (!countsIssues || current == null) return state;

    final total = progress.totalIssues;
    return total == null
        ? '$state · ${l10n.readIssue(current)}'
        : '$state · ${l10n.readIssueOf(current, total)}';
  }
}

/// Where the read state and the issue are set (main flow steps 3 to 5).
class _ProgressEditor extends ConsumerStatefulWidget {
  const _ProgressEditor({required this.countsIssues});

  /// Whether this item is a comic in a series (FR-TR-14). AF-01 is this being
  /// false.
  final bool countsIssues;

  @override
  ConsumerState<_ProgressEditor> createState() => _ProgressEditorState();
}

class _ProgressEditorState extends ConsumerState<_ProgressEditor> {
  late final TextEditingController _current;
  late final TextEditingController _total;

  // Filled here rather than lazily at the field: a lazy initialiser that is
  // first touched from `dispose` reads `ref` on an unmounted widget, which
  // Riverpod refuses.
  @override
  void initState() {
    super.initState();

    final issues = ref.read(readingProgressEditorProvider).issues;
    _current = TextEditingController(text: issues.current);
    _total = TextEditingController(text: issues.total);
  }

  @override
  void dispose() {
    _current.dispose();
    _total.dispose();
    super.dispose();
  }

  /// What the dialog's own action does, from a field's Return as well as
  /// from the button (FR-UX-11).
  ///
  /// One method rather than the call written twice more beside the fields:
  /// the guard on a save already in flight has to hold for every way of
  /// asking, and a copy of it beside each field is a copy that can be
  /// forgotten.
  void _save(ReadingProgressEditor editor, ReadingProgressEditorState state) {
    if (state.isSaving) return;

    unawaited(editor.submit(countsIssues: widget.countsIssues));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(readingProgressEditorProvider);
    final editor = ref.read(readingProgressEditorProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BifrostSpace.s24,
        0,
        BifrostSpace.s16,
        BifrostSpace.s16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // FR-TR-13: the states are the core's, and all of them are offered.
          SegmentedButton<ReadingState>(
            segments: [
              ButtonSegment(
                value: ReadingState.pending,
                label: Text(l10n.readStatePending),
              ),
              ButtonSegment(
                value: ReadingState.reading,
                label: Text(l10n.readStateReading),
              ),
              ButtonSegment(
                value: ReadingState.read,
                label: Text(l10n.readStateRead),
              ),
            ],
            selected: {state.state},
            onSelectionChanged: (chosen) => editor.chooseState(chosen.first),
          ),

          // AF-01: issue fields belong to a comic series and are not shown for
          // a standalone book.
          if (widget.countsIssues) ...[
            const SizedBox(height: BifrostSpace.s8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _current,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.readCurrentIssueLabel,
                      errorText: _messageFor(state.currentError, l10n),
                    ),
                    onChanged: editor.editCurrentIssue,
                    // Return saves, from either field (FR-UX-11).
                    onSubmitted: (_) => _save(editor, state),
                  ),
                ),
                const SizedBox(width: BifrostSpace.s16),
                Expanded(
                  child: TextField(
                    controller: _total,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l10n.readTotalIssuesLabel,
                      errorText: _messageFor(state.totalError, l10n),
                    ),
                    onChanged: editor.editTotalIssues,
                    onSubmitted: (_) => _save(editor, state),
                  ),
                ),
              ],
            ),
          ],

          // AF-03 and AF-04: the core's reason, over progress it did not
          // change.
          if (state.rejection case final rejection?) ...[
            const SizedBox(height: BifrostSpace.s8),
            IconBesideText.error(
              rejection.localizedMessage(l10n),
              style: theme.textTheme.bodySmall,
              iconSize: BifrostSpace.s16,
            ),
          ],

          const SizedBox(height: BifrostSpace.s8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: state.isSaving ? null : editor.close,
                child: Text(l10n.cancel),
              ),
              const SizedBox(width: BifrostSpace.s8),
              FilledButton(
                onPressed: state.isSaving
                    ? null
                    : () => unawaited(
                        editor.submit(countsIssues: widget.countsIssues),
                      ),
                child: Text(l10n.readProgressSave),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String? _messageFor(CountedProgressError? error, AppLocalizations l10n) =>
      switch (error) {
        null => null,
        CountedProgressError.notANumber => l10n.readIssueNotANumber,
        CountedProgressError.notPositive => l10n.readIssueNotPositive,
        CountedProgressError.beyondTotal => l10n.readIssueBeyondTotal,
      };
}
