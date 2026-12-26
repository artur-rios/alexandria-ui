import 'dart:async';

import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/failures/failure.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/breakpoints.dart';
import '../../libraries/domain/library.dart';
import '../../libraries/presentation/libraries_view.dart';
import '../../libraries/presentation/rename_library.dart';
import '../domain/menu_order.dart';
import '../domain/shell_destination.dart';

/// The left menu (FR-UX-01, FR-UX-02, spec §3).
///
/// Home, the bookmarks, then the libraries: the pinned ones A–Z, a divider,
/// and the others A–Z. The divider is drawn only when both groups have a
/// library in them, because a line with nothing on one side of it divides
/// nothing.
///
/// It collapses rather than hides: at the minimum supported window it is a
/// column of icons with tooltips, and at the wider tiers the same entries
/// carry their labels. No entry is ever dropped, which is the distinction
/// FR-UX-02 draws between adapting and clipping — however many libraries the
/// owner has, the panel scrolls rather than losing one.
class ShellNavigationPanel extends ConsumerWidget {
  /// Creates the panel.
  const ShellNavigationPanel({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  /// The menu's width at the narrowest tier: a column of icons.
  static const double iconsWidth = 80;

  /// The menu's width where its labels sit under the icons.
  static const double labelledWidth = 96;

  /// The menu's width at the widest tier, the labels beside the icons.
  static const double extendedWidth = 256;

  /// Where an entry's icon starts at the widest tier, from the panel's edge:
  /// the entry's inset and the fill's own padding before the icon. The brand
  /// centres its mark on it.
  static const double extendedIconInset = BifrostSpace.s12 + BifrostSpace.s16;

  /// The menu's width at [breakpoint]: the shell draws its panel this wide.
  static double widthFor(Breakpoint breakpoint) => _Tier.of(breakpoint).width;

  /// The destination currently shown.
  final ShellDestination selected;

  /// Called when the owner picks a destination.
  final ValueChanged<ShellDestination> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tier = _Tier.of(Breakpoint.from(context));
    // The last list loaded stays while a reload runs, so a pin does not
    // blank the menu on its way through. Nothing loaded yet lists no
    // libraries — rather than offering to add one to an owner who may
    // already have twenty.
    final state = ref.watch(librariesControllerProvider);
    final libraries = state.value;

    Widget fixed(
      ShellDestination destination, {
      required IconData icon,
      required IconData selectedIcon,
      required String label,
    }) => _PanelEntry(
      tier: tier,
      icon: icon,
      selectedIcon: selectedIcon,
      label: label,
      selected: selected == destination,
      onTap: () => onSelected(destination),
    );

    final ordered = menuOrder(libraries ?? const []);
    final pinned = [...ordered.where((library) => library.pinned)];
    final others = [...ordered.where((library) => !library.pinned)];

    Widget libraryEntry(Library library) => _LibraryEntry(
      key: ValueKey(library.uuid),
      library: library,
      tier: tier,
      selected: selected == LibraryDestination(library.uuid),
      onTap: () => onSelected(LibraryDestination(library.uuid)),
    );

    // A scroll view because a window can be wide and short, and an owner can
    // have more libraries than any window is tall: scrolling is how the panel
    // keeps every entry reachable — FR-UX-02 forbids clipping one, not making
    // it scroll to. It paints nothing of its own: the shell's panel, which
    // holds it under the brand, is the surface behind the entries.
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: BifrostSpace.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            fixed(
              const HomeDestination(),
              icon: Icons.home_outlined,
              selectedIcon: Icons.home,
              label: l10n.destinationHome,
            ),
            fixed(
              const BookmarksDestination(),
              icon: Icons.bookmark_outline,
              selectedIcon: Icons.bookmark,
              label: l10n.destinationBookmarks,
            ),
            // A list that could not be read says so, with the retry:
            // with the libraries being the whole menu below the two
            // fixed entries, an empty section would read as "you have
            // none", a count the panel never made. Not a destination,
            // so tapping it asks again rather than moving anywhere.
            if (state.hasError && !state.hasValue)
              _PanelEntry(
                tier: tier,
                icon: Icons.sync_problem,
                selectedIcon: Icons.sync_problem,
                label: l10n.librariesLoadFailed,
                selected: false,
                tooltipAtEveryTier: true,
                onTap: () => unawaited(
                  ref.read(librariesControllerProvider.notifier).reload(),
                ),
              ),
            if (libraries != null && libraries.isEmpty)
              // The libraries are the whole of the menu below the two
              // fixed entries, so an empty catalog offers the one thing
              // that fills it.
              _PanelEntry(
                tier: tier,
                icon: Icons.create_new_folder_outlined,
                selectedIcon: Icons.create_new_folder_outlined,
                label: l10n.libraryAdd,
                selected: false,
                onTap: () => openLibrariesAndAdd(context, ref),
              ),
            for (final library in pinned) libraryEntry(library),
            if (pinned.isNotEmpty && others.isNotEmpty)
              const Divider(
                height: BifrostSpace.s16,
                indent: BifrostSpace.s16,
                endIndent: BifrostSpace.s16,
              ),
            for (final library in others) libraryEntry(library),
          ],
        ),
      ),
    );
  }
}

/// The three ways the panel lays itself out, one per breakpoint.
///
/// Icons with tooltips at the narrowest, labels beneath them at the medium
/// one, and labels beside them once there is room. Every entry is labelled
/// at once rather than only the selected one, because a menu that names one
/// entry makes the others unreadable at a glance for no space saved.
enum _Tier {
  icons(ShellNavigationPanel.iconsWidth),
  labelled(ShellNavigationPanel.labelledWidth),
  extended(ShellNavigationPanel.extendedWidth);

  const _Tier(this.width);

  /// The panel's width at this tier.
  final double width;

  static _Tier of(Breakpoint breakpoint) {
    if (breakpoint.usesExtendedNavigation) return _Tier.extended;
    if (breakpoint.showsNavigationLabels) return _Tier.labelled;
    return _Tier.icons;
  }
}

/// One library in the left menu, with its context menu (spec §3).
///
/// Right-click and long-press open the same menu: pin or unpin, add to or
/// remove from the favorites, and rename. A change the core refuses is not
/// shown — the list is only ever what the core says — and a toast says it
/// could not be saved.
class _LibraryEntry extends ConsumerWidget {
  const _LibraryEntry({
    required this.library,
    required this.tier,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final Library library;
  final _Tier tier;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(librariesControllerProvider.notifier);

    Future<void> save(Future<Failure?> Function() change) async {
      // The root navigator's context, taken before the call: it outlives
      // this entry, which may have been rebuilt elsewhere in the list, or
      // be gone, by the time the answer arrives, and it reaches the shell's
      // messenger.
      final host = Navigator.of(context, rootNavigator: true).context;
      final failure = await change();
      if (failure == null || !host.mounted) return;

      BifrostToast.show(host, l10n.libraryChangeNotSaved);
    }

    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: Icon(
            library.pinned ? Icons.push_pin : Icons.push_pin_outlined,
          ),
          onPressed: () => unawaited(
            save(() => controller.setPinned(library.uuid, !library.pinned)),
          ),
          child: Text(library.pinned ? l10n.libraryUnpin : l10n.libraryPin),
        ),
        MenuItemButton(
          // The star is what says a library is a favorite, here and on home.
          leadingIcon: Icon(library.favorite ? Icons.star : Icons.star_border),
          onPressed: () => unawaited(
            save(() => controller.setFavorite(library.uuid, !library.favorite)),
          ),
          child: Text(
            library.favorite
                ? l10n.libraryFavoriteRemove
                : l10n.libraryFavoriteAdd,
          ),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.edit_outlined),
          onPressed: () => unawaited(renameLibrary(context, ref, library)),
          child: Text(l10n.libraryRenameEntry),
        ),
      ],
      builder: (context, menu, _) => _PanelEntry(
        tier: tier,
        icon: Icons.folder_outlined,
        selectedIcon: Icons.folder,
        pinned: library.pinned ? l10n.libraryPinned : null,
        label: library.name,
        selected: selected,
        // A library's name can be longer than the panel is wide, and its
        // label is cut to fit: the tooltip says it whole at every tier.
        tooltipAtEveryTier: true,
        onTap: onTap,
        onSecondaryTapUp: (details) =>
            menu.open(position: details.localPosition),
        onLongPress: menu.open,
      ),
    );
  }
}

/// The indicator behind an entry's icon where the label is not beside it:
/// the size Material's rail draws its own.
const double _indicatorWidth = 56;
const double _indicatorHeight = 32;

/// The size of the pin in a pinned library's badge.
const double _pinBadgeSize = 10;

/// One entry of the panel, laid out for its [tier], drawn as Bifrost's rail
/// and sidebar draw a destination (Decision 23).
///
/// Its colours, shape and styles are the theme's `navigationRailTheme`: the
/// selected entry on the rail's indicator, its icon in the accent and the
/// others muted, the labels in the rail's label styles. At the widest tier
/// the row is one target `BifrostSizes.minTarget` high with the indicator
/// `BifrostSizes.navItem` high inside it, as Bifrost's sidebar draws it; at
/// the narrower ones the indicator is the rail's, behind the icon. Each is
/// one button for a screen reader, which says whether it is selected.
class _PanelEntry extends StatelessWidget {
  const _PanelEntry({
    required this.tier,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.pinned,
    this.onSecondaryTapUp,
    this.onLongPress,
    this.tooltipAtEveryTier = false,
  });

  final _Tier tier;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;
  final VoidCallback? onLongPress;

  /// What the pin on the icon says, for a pinned library; null for none.
  final String? pinned;

  /// Whether the label is also the tooltip where it is drawn, for a label
  /// too long to be sure it is drawn whole.
  final bool tooltipAtEveryTier;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rail = NavigationRailTheme.of(context);
    final shape =
        rail.indicatorShape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BifrostRadius.field),
        );
    final iconTheme = selected
        ? rail.selectedIconTheme
        : rail.unselectedIconTheme;
    final railLabel = selected
        ? rail.selectedLabelTextStyle
        : rail.unselectedLabelTextStyle;
    final indicator = selected ? rail.indicatorColor : null;

    Widget glyph = Icon(
      selected ? selectedIcon : icon,
      color: iconTheme?.color,
      size: iconTheme?.size,
    );
    if (pinned case final String pinned) {
      // The theme's badge colours: the pin is a mark of the owner's, not a
      // state, so it takes no informational colour.
      glyph = Badge(
        label: Icon(
          Icons.push_pin,
          size: _pinBadgeSize,
          color: theme.badgeTheme.textColor,
          semanticLabel: pinned,
        ),
        child: glyph,
      );
    }

    // The label is the tooltip where it is not drawn — which is also what
    // names the entry to a screen reader there. Where it is drawn, only an
    // entry whose label may be cut short repeats it as a tooltip; for the
    // others it would be noise.
    final tipped = tier == _Tier.icons || tooltipAtEveryTier;

    Widget target({required Widget child}) {
      // Its own surface: the ink is painted, and clipped, with the entry
      // where the scrolling menu puts it.
      Widget pressable = Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          onSecondaryTapUp: onSecondaryTapUp,
          onLongPress: onLongPress,
          child: child,
        ),
      );
      if (tipped) {
        pressable = Tooltip(
          message: label,
          // Where the label is drawn it already names the entry to a screen
          // reader; the tooltip saying it again would be read twice.
          excludeFromSemantics: tier != _Tier.icons,
          child: pressable,
        );
      }

      // Inside the one node, so that the tooltip names the button it is on.
      return Semantics(
        container: true,
        button: true,
        selected: selected,
        child: pressable,
      );
    }

    // The indicator behind the icon, as the rail draws it.
    final behindTheIcon = Ink(
      width: _indicatorWidth,
      height: _indicatorHeight,
      decoration: ShapeDecoration(shape: shape, color: indicator),
      child: Center(child: glyph),
    );

    return switch (tier) {
      _Tier.icons => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BifrostSpace.s8,
          vertical: BifrostSpace.s4,
        ),
        child: target(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: BifrostSpace.s4),
            child: Center(child: behindTheIcon),
          ),
        ),
      ),
      _Tier.labelled => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BifrostSpace.s8,
          vertical: BifrostSpace.s4,
        ),
        child: target(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: BifrostSpace.s4),
            child: Column(
              children: [
                behindTheIcon,
                const SizedBox(height: BifrostSpace.s4),
                Text(
                  label,
                  // The rail's label, at the size Bifrost's rail draws a
                  // label under its icon.
                  style: railLabel?.copyWith(
                    fontSize: BifrostTypeScale.navLabel.size,
                    height:
                        BifrostTypeScale.navLabel.height /
                        BifrostTypeScale.navLabel.size,
                    fontWeight: BifrostTypeScale.navLabel.weight,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
      _Tier.extended => Padding(
        padding: const EdgeInsets.symmetric(horizontal: BifrostSpace.s12),
        child: target(
          child: SizedBox(
            height: BifrostSizes.minTarget,
            child: Center(
              child: Ink(
                height: BifrostSizes.navItem,
                decoration: ShapeDecoration(shape: shape, color: indicator),
                padding: const EdgeInsetsDirectional.only(
                  start:
                      ShellNavigationPanel.extendedIconInset - BifrostSpace.s12,
                  end: BifrostSpace.s12,
                ),
                child: Row(
                  children: [
                    glyph,
                    const SizedBox(width: BifrostSpace.s12),
                    Expanded(
                      child: Text(
                        label,
                        style: railLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    };
  }
}
