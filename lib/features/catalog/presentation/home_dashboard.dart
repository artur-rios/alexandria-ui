import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../libraries/domain/catalog_stats.dart';
import '../../libraries/domain/library.dart';
import '../../libraries/domain/library_order.dart';
import '../../libraries/presentation/libraries_view.dart';
import '../../libraries/presentation/library_run_status.dart';
import '../../shell/domain/shell_destination.dart';
import '../../shell/presentation/async_state_view.dart';
import '../../shell/presentation/section_heading.dart';
import '../../shell/presentation/shell_empty_view.dart';
import '../domain/file_type.dart';
import 'catalog_search_view.dart';

/// The home screen (libraries design §6).
///
/// Two sections, each loading and failing on its own: the favorite libraries,
/// and the totals. A section whose query failed shows its own failure and its
/// own retry while the other still renders, and a total that could not be
/// counted is never shown as a zero.
///
/// The library-wide screens it used to link to — collections, deleted items,
/// the missing-files review — are in the menu bar's Library menu.
class HomeDashboard extends ConsumerWidget {
  /// Creates the dashboard.
  const HomeDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // First run: no libraries at all. Only a list that loaded and is empty
    // says so — while it loads, or when it failed, nothing is known about
    // what is registered, and guidance to add one would be a lie.
    final libraries = ref.watch(librariesControllerProvider);
    if (libraries case AsyncData(:final value) when value.isEmpty) {
      return const _FirstRun();
    }

    return ListView(
      // No inset of its own: the shell's page inset is the page's, so the
      // headings start where the page's title does. The last section ends
      // clear of the panel's rounded edge, which the page otherwise runs to.
      padding: const EdgeInsets.only(bottom: BifrostSpace.s24),
      children: const [
        _FavoritesSection(),
        SizedBox(height: BifrostSpace.s24),
        _StatisticsSection(),
      ],
    );
  }
}

/// The libraries marked as favorites, A–Z, as cards.
class _FavoritesSection extends ConsumerWidget {
  const _FavoritesSection();

  /// The width of a card; the cards wrap into as many columns as fit.
  static const double cardWidth = 280;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return _Section(
      title: l10n.homeFavorites,
      child: AsyncStateView<List<Library>>(
        value: ref.watch(librariesControllerProvider),
        onRetry: () => ref.read(librariesControllerProvider.notifier).reload(),
        builder: (context, libraries) {
          final favorites = [
            for (final library in libraries)
              if (library.favorite) library,
          ]..sort(byLibraryName);

          // Spec §6: with none, where the star is, not only that there is one.
          if (favorites.isEmpty) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Quiet(l10n.homeFavoritesNone),
                const SizedBox(height: BifrostSpace.s4),
                _Quiet(l10n.homeFavoritesHint),
              ],
            );
          }

          // The gaps are the wrap's own: a card in Bifrost's theme has no
          // margin.
          return Wrap(
            spacing: BifrostSpace.s16,
            runSpacing: BifrostSpace.s16,
            children: [
              for (final library in favorites)
                SizedBox(
                  width: cardWidth,
                  child: _LibraryCard(library: library),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LibraryCard extends ConsumerWidget {
  const _LibraryCard({required this.library});

  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = BifrostColors.of(context).muted;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => ref
                .read(shellControllerProvider.notifier)
                .go(LibraryDestination(library.uuid)),
            child: Padding(
              padding: const EdgeInsets.all(BifrostSpace.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    library.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: BifrostSpace.s4),
                  Text(
                    library.rootPath,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ),
            ),
          ),
          LibraryRunStatus(library: library),
        ],
      ),
    );
  }
}

/// The totals: how many libraries, and how many files of each type.
class _StatisticsSection extends ConsumerWidget {
  const _StatisticsSection();

  /// The widest the totals are drawn: a count stays beside its type rather
  /// than across the page from it.
  static const double maxWidth = 360;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return _Section(
      title: l10n.homeStatistics,
      child: AsyncStateView<CatalogStats>(
        value: ref.watch(catalogStatsProvider),
        onRetry: () => ref.read(catalogStatsProvider.notifier).reload(),
        builder: (context, stats) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Strong body text, under the section's heading rather than
              // a second heading beside it.
              Text(
                l10n.homeLibraryCount(stats.libraries),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: BifrostSpace.s8),
              for (final type in FileType.values)
                Padding(
                  key: ValueKey('home-stat-${type.wireName}'),
                  padding: const EdgeInsets.symmetric(
                    vertical: BifrostSpace.s4,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(type.label(l10n))),
                      Text('${stats.filesByType[type] ?? 0}'),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The first-run guidance (AF-01).
///
/// One sentence with no title, so the shell's one-sentence empty view rather
/// than Bifrost's titled state.
class _FirstRun extends ConsumerWidget {
  const _FirstRun();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return ShellStateScroll(
      child: ShellEmptyView(
        message: l10n.catalogEmptyFirstRun,
        icon: Icons.auto_awesome_outlined,
        action: FilledButton.icon(
          onPressed: () => openLibrariesAndAdd(context, ref),
          icon: const Icon(Icons.folder_outlined),
          label: Text(l10n.libraryAdd),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeading(title),
      const SizedBox(height: BifrostSpace.s8),
      child,
    ],
  );
}

/// A line of secondary text — a section that has nothing to show, said rather
/// than left blank (AF-02).
class _Quiet extends StatelessWidget {
  const _Quiet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: BifrostColors.of(context).muted),
    );
  }
}
