import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../libraries/presentation/libraries_view.dart';
import '../../shell/presentation/async_state_view.dart';
import '../../shell/presentation/icon_beside_text.dart';
import '../../shell/presentation/section_heading.dart';
import '../../shell/presentation/shell_empty_view.dart';
import '../application/search_controller.dart';
import '../domain/catalog_file.dart';
import '../domain/catalog_search.dart';
import '../domain/file_details.dart';
import '../domain/file_type.dart';
import 'file_details_view.dart';
import 'file_tiles.dart';
import 'music_display_name.dart';

/// The catalog-wide search field (UC-11 main flow step 1).
///
/// In the shell rather than in a listing, because the search is across every
/// type at once and belongs to none of them.
class CatalogSearchField extends ConsumerStatefulWidget {
  /// Creates the field.
  const CatalogSearchField({super.key});

  @override
  ConsumerState<CatalogSearchField> createState() => _CatalogSearchFieldState();
}

class _CatalogSearchFieldState extends ConsumerState<CatalogSearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final term = ref.watch(searchTermProvider);

    // Kept in step with the state so clearing from anywhere empties the field
    // too, without the field fighting what the owner is typing.
    if (term.isEmpty && _controller.text.isNotEmpty) _controller.clear();

    return TextField(
      controller: _controller,
      onChanged: (value) => ref.read(searchTermProvider.notifier).term = value,
      decoration: InputDecoration(
        labelText: l10n.searchLabel,
        prefixIcon: const Icon(Icons.search),
        // AF-02: clearing restores the previous listing, which is what an
        // empty term already means — so this is one call and no state machine.
        suffixIcon: term.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close),
                tooltip: l10n.searchClear,
                onPressed: () => ref.read(searchTermProvider.notifier).clear(),
              ),
      ),
    );
  }
}

/// The matches, grouped by type (UC-11 main flow step 3).
class CatalogSearchResults extends ConsumerWidget {
  /// Creates the results.
  const CatalogSearchResults({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final term = ref.watch(searchTermProvider);
    final index = ref.watch(catalogSearchProvider);

    return AsyncStateView<CatalogSearchIndex>(
      value: index,
      onRetry: () => ref.read(catalogSearchProvider.notifier).reload(),
      isEmpty: (loaded) => loaded.isEmpty,
      // AF-04: nothing is cataloged, so a search cannot help — registering and
      // indexing a folder is what the owner needs.
      emptyBuilder: (context) => const _NothingCatalogued(),
      builder: (context, loaded) => _Matches(index: loaded, term: term),
    );
  }
}

class _Matches extends StatelessWidget {
  const _Matches({required this.index, required this.term});

  final CatalogSearchIndex index;
  final String term;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = BifrostColors.of(context).muted;
    final matches = searchResults(index.files, term);

    if (matches.isEmpty) {
      return _NoMatches(term: term, isComplete: index.isComplete);
    }

    // Grouped by type, in the panel's own order so the results read the way
    // the library does.
    final byType = <FileType, List<FileDetails>>{};
    for (final details in matches) {
      byType.putIfAbsent(details.file.type, () => []).add(details);
    }
    final types = [
      for (final type in FileType.values)
        if (byType.containsKey(type)) type,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // What the results answer: a caption to them, under the page's title.
        Text(
          l10n.searchResultsFor(term),
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        if (!index.isComplete)
          const Padding(
            padding: EdgeInsets.only(top: BifrostSpace.s4),
            child: _PartialNote(),
          ),
        const SizedBox(height: BifrostSpace.s8),

        Expanded(
          child: ListView.builder(
            // The last row ends clear of the panel's rounded edge, which the
            // results otherwise run to.
            padding: const EdgeInsets.only(bottom: BifrostSpace.s24),
            // One header plus its rows per type, built on demand: a search
            // across a large library is exactly where materializing
            // everything would hurt (FR-CT-10).
            itemCount: types.length,
            itemBuilder: (context, index) {
              final type = types[index];
              final rows = byType[type]!;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: BifrostSpace.s8,
                    ),
                    child: SectionHeading(type.label(l10n)),
                  ),
                  for (final details in rows)
                    _ResultRow(
                      details: details,
                      term: term,
                      shown: [for (final each in rows) each.file],
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One match (main flow step 3).
///
/// Named by its file name, which is what it is called, with its path beneath.
/// A tap opens the file, the way a row in a library does (UC-13 main flow
/// step 1): a result that cannot be opened from where it was found sends the
/// owner off to look for it again.
///
/// A file's row, as a library draws one: a name over a small line, each cut
/// with an ellipsis, and every row of the results one height, a file row's
/// in a library (`FileRow.heightIn`).
class _ResultRow extends ConsumerWidget {
  const _ResultRow({
    required this.details,
    required this.term,
    required this.shown,
  });

  final FileDetails details;
  final String term;

  /// The results of its type, in the order drawn: a track plays through the
  /// tracks the search found, not through the whole catalog.
  final List<CatalogFile> shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    final file = details.file;

    return ListTile(
      onTap: () => openFile(context, ref, file, shown: shown),
      minTileHeight: FileRow.heightIn(context, detailed: false),
      minVerticalPadding: BifrostSpace.s8,
      leading: const Icon(Icons.insert_drive_file_outlined),
      // The path is drawn under the name in the title's place rather than as
      // the tile's subtitle: a tile with a subtitle sizes itself by
      // Material's two-line rules, and the results keep one height.
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The term is marked in the name the row shows; marking a name the
          // row does not show would point at nothing.
          _Highlighted(text: displayName(file), term: term),
          Text(
            file.path,
            style:
                ListTileTheme.of(context).subtitleTextStyle ??
                theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      // Says where a hit lives when it lives in a library. Without it the
      // row is a puzzle: a library's files are browsed in its folders, so the
      // library is where the owner goes to find this one again (FR-CT-16).
      trailing: details.libraryUuid == null
          ? null
          : _LibraryTag(uuid: details.libraryUuid!),
    );
  }
}

/// Names the library a result belongs to.
///
/// The name is looked up rather than carried on the row: the core answers
/// membership as a uuid, deliberately, so a listing does not go stale the
/// moment a library is renamed. Until the list of libraries has been read
/// this says only that the file is in one, which is the part that says where
/// to look for it.
class _LibraryTag extends ConsumerWidget {
  const _LibraryTag({required this.uuid});

  final String uuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final libraries = ref.watch(librariesControllerProvider).value ?? const [];
    final named = libraries
        .where((library) => library.uuid == uuid)
        .firstOrNull;

    return Chip(
      avatar: const Icon(Icons.folder_special_outlined, size: BifrostSpace.s16),
      label: Text(
        named == null
            ? l10n.searchInALibrary
            : l10n.searchInLibrary(named.name),
        style: theme.textTheme.labelSmall,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}

/// A name with the matched term marked (main flow step 3).
class _Highlighted extends StatelessWidget {
  const _Highlighted({required this.text, required this.term});

  final String text;
  final String term;

  @override
  Widget build(BuildContext context) {
    final range = highlightRange(text, term);
    final accent = BifrostColors.of(context).accent;

    // Matched on its path rather than its name: there is nothing in the name
    // to mark, and inventing a mark would point at the wrong thing.
    if (range == null) {
      return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);
    }

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, range.start)),
          // Underlined as well as in the accent, so the mark is not told by
          // colour alone. Not bold: the name is drawn in the list tile's
          // title style, which is bold already.
          TextSpan(
            text: text.substring(range.start, range.end),
            style: TextStyle(
              color: accent,
              decoration: TextDecoration.underline,
              decorationColor: accent,
            ),
          ),
          TextSpan(text: text.substring(range.end)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Nothing matched (AF-01, FR-CT-09).
///
/// One sentence with no title, so the shell's one-sentence empty view. A
/// partial answer adds its note after the sentence, centred under the view
/// in the same scroll: it says something about the answer, not something to
/// do, so it is not the view's action.
class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.term, required this.isComplete});

  final String term;
  final bool isComplete;

  @override
  Widget build(BuildContext context) {
    final view = ShellEmptyView(
      message: AppLocalizations.of(context).searchNoResults(term),
      icon: Icons.search_off_outlined,
    );

    return ShellStateScroll(
      child: isComplete
          ? view
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                view,
                Padding(
                  // Within the view's own margins, under its last gap.
                  padding: const EdgeInsets.fromLTRB(
                    BifrostSpace.s24,
                    0,
                    BifrostSpace.s24,
                    BifrostSpace.s24,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: BifrostSizes.formMax,
                    ),
                    // As wide as its words, so that it is centred as the
                    // sentence above it is.
                    child: const IntrinsicWidth(child: _PartialNote()),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Some of the catalog could not be read, so the answer may be partial
/// (AF-03): what is shown is what could be read, and saying so is the
/// difference between a partial answer and a wrong one.
class _PartialNote extends StatelessWidget {
  const _PartialNote();

  @override
  Widget build(BuildContext context) {
    final muted = BifrostColors.of(context).muted;

    return IconBesideText(
      text: AppLocalizations.of(context).searchPartial,
      icon: Icons.info_outline,
      colour: muted,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted),
      iconSize: BifrostSpace.s16,
    );
  }
}

/// The catalog holds nothing to search (AF-04).
///
/// One sentence with no title, so the shell's one-sentence empty view, with
/// the way to add a library under it.
class _NothingCatalogued extends ConsumerWidget {
  const _NothingCatalogued();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return ShellStateScroll(
      child: ShellEmptyView(
        message: l10n.catalogEmptyFirstRun,
        icon: Icons.inbox_outlined,
        action: FilledButton.icon(
          onPressed: () => openLibrariesAndAdd(context, ref),
          icon: const Icon(Icons.folder_outlined),
          label: Text(l10n.libraryAdd),
        ),
      ),
    );
  }
}

/// What each type is called, for the search's group headings.
///
/// The panel's own words, so a result group and its destination read the same.
extension FileTypeLabel on FileType {
  /// The localized name of this type.
  String label(AppLocalizations l10n) => switch (this) {
    FileType.video => l10n.destinationVideos,
    FileType.audio => l10n.destinationMusic,
    FileType.document => l10n.destinationBooks,
    FileType.comic => l10n.destinationComicBooks,
    FileType.text => l10n.destinationNotes,
    FileType.html => l10n.destinationPages,
    FileType.image => l10n.destinationImages,
  };
}
