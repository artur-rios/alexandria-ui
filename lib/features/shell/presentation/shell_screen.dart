import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/breakpoints.dart';
import '../../catalog/domain/catalog_search.dart';
import '../../catalog/presentation/catalog_search_view.dart';
import '../../catalog/presentation/home_dashboard.dart';
import '../../libraries/presentation/library_view.dart';
import '../../playback/presentation/player_bar.dart';
import '../../organization/presentation/bookmarks_view.dart';
import '../domain/shell_destination.dart';
import 'background_activity_strip.dart';
import 'brand.dart';
import 'shell_menu_bar.dart';
import 'shell_navigation_panel.dart';

/// The application shell (UC-38, FR-UX-01, FR-UX-02).
///
/// Bifrost's shell around the app's own left menu: on the window's ground,
/// the menu in a floating panel with the brand at its head, the page in a
/// panel beside it headed by the menu bar, and the music playing above the
/// indexing strip in a panel across both under them. Everything the owner
/// does happens inside the page, which is why this widget stays this small
/// — it is a frame, and a frame that grew feature logic would be the thing
/// every later use case has to edit.
class ShellScreen extends ConsumerWidget {
  /// Creates the shell.
  const ShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destination = ref.watch(shellControllerProvider);
    final width = MediaQuery.sizeOf(context).width;
    // Only whether a track is loaded, not every tick of its position: the
    // line between the player bar and the strip shows while both do.
    final playing = ref.watch(
      audioPlaybackControllerProvider.select((state) => state.isLoaded),
    );

    return BifrostScaffold.withNavigation(
      // Bifrost's classes with a floor (Decision 15): the window is never
      // narrower than the minimum, so never compact or medium.
      windowClass: Breakpoint.windowClassOf(width),
      navigation: ShellNavigationPanel(
        selected: destination,
        onSelected: ref.read(shellControllerProvider.notifier).go,
      ),
      navigationWidth: ShellNavigationPanel.widthFor(Breakpoint.of(width)),
      brand: const AlexandriaBrand(),
      body: ShellContentArea(destination: destination),
      // Always there, so that the strip's timers and the way both animate in
      // survive what they show; neither takes any height with nothing to
      // show, and the shell then leaves no gap for them.
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The music playing, under whatever the owner is browsing
          // (libraries-only design §6).
          const PlayerBar(),
          // FR-LB-15: whatever the core is indexing, below everything else.
          BackgroundActivityStrip(dividedFromAbove: playing),
        ],
      ),
    );
  }
}

/// The content area (FR-UX-01).
///
/// Home is the dashboard (UC-14), bookmarks are the bookmark manager (UC-28),
/// and a library is its folders (library navigation design §4).
class ShellContentArea extends ConsumerWidget {
  /// Creates the content area for [destination].
  const ShellContentArea({required this.destination, super.key});

  /// Which area is shown.
  final ShellDestination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    // UC-11: the search is across every type at once, so it belongs to the
    // shell rather than to any one listing — and while a term is present, the
    // results are what the content area shows.
    final searching = isSearchable(ref.watch(searchTermProvider));

    // Read from the list the left menu shows rather than kept on the
    // destination, so a rename reaches the heading the moment the list
    // reloads. A library the list does not hold yet has no name to show; one
    // it no longer holds sends the shell home (`ShellController`).
    final library = switch (destination) {
      LibraryDestination(:final uuid) =>
        ref
            .watch(librariesControllerProvider)
            .value
            ?.where((library) => library.uuid == uuid)
            .firstOrNull,
      _ => null,
    };

    final heading = switch (destination) {
      HomeDestination() => l10n.destinationHome,
      BookmarksDestination() => l10n.destinationBookmarks,
      LibraryDestination() => library?.name ?? '',
    };

    // A library draws its own heading, with its toggles and menu beside the
    // name; the shell's would say the name twice. A search over it still
    // needs the shell's, to say where the owner is.
    final headed = searching || destination is! LibraryDestination;

    final inset = Breakpoint.from(context).pageInset;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // FR-UX-01: the library-wide menus, heading what the destination
        // owns, with its title where the shell gives it one.
        ShellMenuBar(title: headed ? heading : null),
        Expanded(
          // No padding at the bottom: a list runs to the panel's edge and
          // keeps its own last gap.
          child: Padding(
            padding: EdgeInsets.fromLTRB(inset, BifrostSpace.s8, inset, 0),
            child: switch (destination) {
              // AF-02 needs nothing of its own: an empty term is not a search,
              // and the listing is already what an absent search shows.
              // FR-CT-06 matches file names and file metadata, and bookmarks
              // are not files: the field is withheld there (see
              // `ShellMenuBar`), so a term left over from another area must
              // not replace the bookmarks with matching files either.
              _ when searching && destination is! BookmarksDestination =>
                const CatalogSearchResults(),
              HomeDestination() => const HomeDashboard(),
              BookmarksDestination() => const BookmarksView(),
              LibraryDestination(:final uuid) => LibraryView(uuid: uuid),
            },
          ),
        ),
      ],
    );
  }
}
