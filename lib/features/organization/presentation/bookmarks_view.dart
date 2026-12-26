import 'dart:async';
import 'dart:math' as math;

import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/failures/failure_messages.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../catalog/presentation/file_tiles.dart';
import '../../lifecycle/presentation/delete_record_button.dart';
import '../../shell/presentation/async_state_view.dart';
import '../../shell/presentation/icon_beside_text.dart';
import '../../shell/presentation/shell_empty_view.dart';
import '../domain/bookmark.dart';

/// The bookmarks area of the shell (UC-28, FR-OG-08 … FR-OG-12).
///
/// The bookmarks destination in the navigation panel. It carries no catalog
/// search field: `FR-CT-06` matches file names, and a bookmark is not a file,
/// so the field could only have replaced this listing with matching files. The
/// collection filter below is what narrows it.
class BookmarksView extends ConsumerWidget {
  /// Creates the view.
  const BookmarksView({super.key});

  /// The room the list keeps under the part above it (the Add button, the
  /// form when it is open, the filter and the deletion notice): one of its
  /// rows, at the text's size.
  ///
  /// With the form open in the minimum window, under a full footer or with
  /// large text, that part is taller than the page. It then scrolls, with
  /// its scrollbar showing, in all the room but this, and the list always
  /// shows a row under it.
  static double _listFloor(BuildContext context) =>
      FileRow.heightIn(context, detailed: false);

  /// The widest the collection filter is drawn: a choice of a name, not a
  /// field to type in.
  static const double _filterMaxWidth = 320;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final bookmarks = ref.watch(bookmarksControllerProvider);

    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: ref.read(bookmarkFormProvider.notifier).create,
            icon: const Icon(Icons.add),
            label: Text(l10n.bookmarkAdd),
          ),
        ),
        const SizedBox(height: BifrostSpace.s16),

        // The form is inline rather than a dialog: creating one bookmark after
        // another is what an owner filing a session's reading does, and a
        // modal makes that a sequence of interruptions.
        if (ref.watch(bookmarkFormProvider).isOpen) ...[
          const _BookmarkForm(),
          const SizedBox(height: BifrostSpace.s16),
        ],

        // Main flow step 1: the listing opens on everything, and narrows to
        // one collection when the owner asks.
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _filterMaxWidth),
          child: _CollectionSelector(
            value: ref.watch(bookmarkCollectionFilterProvider),
            onChanged: ref
                .read(bookmarkCollectionFilterProvider.notifier)
                .choose,
            label: l10n.bookmarkFilterLabel,
            noneLabel: l10n.bookmarkFilterAll,
          ),
        ),
        const SizedBox(height: BifrostSpace.s16),
        const DeletionNoticeBar(),
      ],
    );

    return LayoutBuilder(
      builder: (context, room) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(0, room.maxHeight - _listFloor(context)),
            ),
            child: _Head(child: head),
          ),
          Expanded(
            child: AsyncStateView(
              value: bookmarks,
              onRetry: ref.read(bookmarksControllerProvider.notifier).reload,
              isEmpty: (bookmarks) => bookmarks.isEmpty,
              // One sentence with no title: the shell's one-sentence view.
              emptyBuilder: (context) => ShellStateScroll(
                child: ShellEmptyView(message: l10n.bookmarksNone),
              ),
              builder: (context, bookmarks) => ListView.builder(
                // The last row ends clear of the panel's rounded edge, which
                // the list otherwise runs to.
                padding: const EdgeInsets.only(bottom: BifrostSpace.s24),
                itemCount: bookmarks.length,
                itemBuilder: (context, index) =>
                    _BookmarkTile(bookmark: bookmarks[index]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The part of the page above the list, scrolling where it is taller than
/// its room.
///
/// Its scrollbar always shows while it does, so a form cut off at the fold
/// says so; with nothing to scroll there is no bar.
class _Head extends StatefulWidget {
  const _Head({required this.child});

  final Widget child;

  @override
  State<_Head> createState() => _HeadState();
}

class _HeadState extends State<_Head> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _scroll,
    thumbVisibility: true,
    child: ScrollConfiguration(
      // This bar is the head's only one: on the desktop the platform's
      // scroll behaviour would add a second.
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      // Never the page's primary scroll: the list under it is.
      child: SingleChildScrollView(
        controller: _scroll,
        primary: false,
        child: widget.child,
      ),
    ),
  );
}

/// Which bookmark collection something belongs to, or none (UC-28).
///
/// Used for filing one and for filtering the listing: the same question, asked
/// of a bookmark and of the screen.
class _CollectionSelector extends ConsumerWidget {
  const _CollectionSelector({
    required this.value,
    required this.onChanged,
    required this.label,
    required this.noneLabel,
    this.enabled = true,
  });

  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String noneLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collections =
        ref.watch(bookmarkCollectionsProvider).value ?? const [];

    // A value naming a collection that is no longer listed would make the
    // field read as empty and silently unfile the bookmark on the next save.
    // Falling back to null only when it is genuinely unknown is what stops a
    // stale uuid from being presented as "not in a collection".
    final known = collections.any((c) => c.uuid == value);

    return DropdownButtonFormField<String?>(
      initialValue: known ? value : null,
      // Expanded so a long name ellipsizes inside the field instead of
      // overflowing it — which "Fora de uma coleção" does at the filter's
      // width, and which a collection the owner named at length would do in
      // any language.
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      onChanged: enabled ? onChanged : null,
      items: [
        DropdownMenuItem<String?>(child: Text(noneLabel)),
        for (final collection in collections)
          DropdownMenuItem<String?>(
            value: collection.uuid,
            child: Text(collection.name),
          ),
      ],
    );
  }
}

/// One bookmark, with what can be done to it.
///
/// Drawn as a file's row is in a library, and as high: its title over its
/// address in the small line, each cut with an ellipsis, so every row of the
/// list is one height whatever the bookmark says (`FileRow.heightIn`).
class _BookmarkTile extends ConsumerWidget {
  const _BookmarkTile({required this.bookmark});

  final Bookmark bookmark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return ListTile(
      minTileHeight: FileRow.heightIn(context, detailed: false),
      minVerticalPadding: BifrostSpace.s8,
      leading: const Icon(Icons.bookmark_outline),
      // The address is drawn under the title in the title's place rather
      // than as the tile's subtitle: a tile with a subtitle sizes itself by
      // Material's two-line rules, and the list keeps one height.
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(bookmark.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(
            bookmark.url,
            style: ListTileTheme.of(context).subtitleTextStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      // Step 6: opening it is the ordinary thing to do with a bookmark, so it
      // is the tile's own tap rather than an action beside it.
      onTap: () => unawaited(_open(context, ref, bookmark)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l10n.bookmarkEdit,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () =>
                ref.read(bookmarkFormProvider.notifier).edit(bookmark),
          ),
          // UC-33 main flow step 1.
          DeleteBookmarkButton(bookmark: bookmark),
        ],
      ),
    );
  }

  /// Step 6: the URL goes to the platform's default browser (FR-OG-11).
  ///
  /// AF-04: where none can be launched, the owner is told and offered the
  /// address to copy — which is the only useful thing left when the platform
  /// will not open it.
  static Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    Bookmark bookmark,
  ) async {
    final l10n = AppLocalizations.of(context);
    // The root navigator's context, taken before the wait: it outlives this
    // row, which a reload of the list may have rebuilt or taken away by the
    // time the answer arrives, and it reaches the shell's messenger.
    final host = Navigator.of(context, rootNavigator: true).context;

    if (await ref.read(browserLauncherProvider).open(bookmark.url)) return;
    if (!host.mounted) return;

    BifrostToast.show(
      host,
      l10n.bookmarkNoBrowser,
      actionLabel: l10n.bookmarkCopyUrl,
      onAction: () =>
          unawaited(Clipboard.setData(ClipboardData(text: bookmark.url))),
    );
  }
}

/// The create-and-update form (main flow steps 3 to 5).
class _BookmarkForm extends ConsumerStatefulWidget {
  const _BookmarkForm();

  @override
  ConsumerState<_BookmarkForm> createState() => _BookmarkFormState();
}

class _BookmarkFormState extends ConsumerState<_BookmarkForm> {
  late final TextEditingController _url = TextEditingController(
    text: ref.read(bookmarkFormProvider).url,
  );
  late final TextEditingController _title = TextEditingController(
    text: ref.read(bookmarkFormProvider).title,
  );

  /// Which bookmark the fields were filled from, so opening the form on
  /// another one refills them and typing in it does not.
  String? _filledFrom;

  @override
  void dispose() {
    _url.dispose();
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(bookmarkFormProvider);
    final form = ref.read(bookmarkFormProvider.notifier);

    if (_filledFrom != state.uuid) {
      _filledFrom = state.uuid;
      _url.text = state.url;
      _title.text = state.title;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(BifrostSpace.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _title,
              enabled: !state.isSaving,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.bookmarkTitleLabel,
                errorText: _messageFor(state.titleError, l10n),
              ),
              onChanged: form.editTitle,
              // Return submits, from here as from any field (FR-UX-11).
              onSubmitted: (_) => unawaited(form.submit()),
            ),
            const SizedBox(height: BifrostSpace.s8),
            TextField(
              controller: _url,
              enabled: !state.isSaving,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: l10n.bookmarkUrlLabel,
                errorText: _messageFor(state.urlError, l10n),
              ),
              onChanged: form.editUrl,
              onSubmitted: (_) => unawaited(form.submit()),
            ),

            // Main flow steps 3 and 5: filing is optional, so "none" is a
            // choice rather than the absence of one. Only bookmark
            // collections are listed (AF-03).
            const SizedBox(height: BifrostSpace.s8),
            _CollectionSelector(
              value: state.collectionUuid,
              enabled: !state.isSaving,
              onChanged: form.chooseCollection,
              label: l10n.bookmarkCollectionLabel,
              noneLabel: l10n.bookmarkCollectionNone,
            ),

            // AF-02 and AF-05: the core's reason, with what the owner wrote
            // still in front of them.
            if (state.rejection case final rejection?) ...[
              const SizedBox(height: BifrostSpace.s8),
              IconBesideText.error(
                rejection.localizedMessage(l10n),
                style: theme.textTheme.bodySmall,
                iconSize: BifrostSpace.s16,
              ),
            ],

            const SizedBox(height: BifrostSpace.s16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: state.isSaving ? null : form.close,
                  child: Text(l10n.cancel),
                ),
                const SizedBox(width: BifrostSpace.s8),
                FilledButton(
                  onPressed: state.isSaving
                      ? null
                      : () => unawaited(form.submit()),
                  child: Text(
                    state.isEditing ? l10n.bookmarkSave : l10n.bookmarkCreate,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _messageFor(BookmarkFieldError? error, AppLocalizations l10n) =>
      switch (error) {
        null => null,
        BookmarkFieldError.empty => l10n.bookmarkFieldEmpty,
        BookmarkFieldError.malformedUrl => l10n.bookmarkUrlMalformed,
        BookmarkFieldError.unopenableUrl => l10n.bookmarkUrlUnopenable,
      };
}
