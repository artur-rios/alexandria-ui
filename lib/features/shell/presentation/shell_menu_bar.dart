import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/theme/breakpoints.dart';
import '../../catalog/presentation/catalog_search_view.dart';
import '../domain/shell_destination.dart';
import 'library_menu.dart';
import 'settings_menu.dart';

/// The shell's menu bar (FR-UX-01, FR-UX-02), heading the page.
///
/// One row at the top of the page's panel, inset as the page is: the page's
/// [title] at its start, then the catalog search where there is one, then
/// the library-wide menus at its end, which keeps them in one place whatever
/// the title says and whether or not the field is shown. A frame element in
/// the sense the navigation panel is: it does not know which destination is
/// showing beyond what it needs to decide whether the catalog search belongs
/// there, and it holds no feature logic of its own, which is what keeps it
/// from becoming the file every later use case has to edit.
///
/// It paints no ground and no line: the page's panel is behind it.
class ShellMenuBar extends ConsumerWidget {
  /// Creates the bar, headed by [title] where the page has one.
  const ShellMenuBar({this.title, super.key});

  /// The page's title, or null where the page names itself (a library's
  /// header carries its name).
  final String? title;

  /// The widest the search field is drawn where the bar has room to spare.
  ///
  /// A field that grew with the window would put a single-word search term in
  /// the middle of a thousand pixels of empty input.
  static const double _searchWidth = 360;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final breakpoint = Breakpoint.from(context);
    final showsLabels = breakpoint != Breakpoint.compact;
    final title = this.title;

    // UC-11 searches every type at once, which is why the field belongs to the
    // frame rather than to whichever listing is showing. Bookmarks are the one
    // area that holds no files, and so the one area with nothing to answer.
    final searchable =
        ref.watch(shellControllerProvider) is! BookmarksDestination;

    return ConstrainedBox(
      // One control high and a gap above and below it; taller only when its
      // text is.
      constraints: const BoxConstraints(
        minHeight: BifrostSizes.control + 2 * BifrostSpace.s8,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: breakpoint.pageInset,
          vertical: BifrostSpace.s8,
        ),
        child: Row(
          children: [
            Expanded(
              child: title == null
                  ? const SizedBox.shrink()
                  : Text(
                      title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: BifrostColors.of(context).text,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
            if (searchable) ...[
              const SizedBox(width: BifrostSpace.s16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _searchWidth),
                child: const CatalogSearchField(),
              ),
            ],
            const SizedBox(width: BifrostSpace.s8),
            MenuBar(
              // A `MenuBar` paints its own surface and elevation, which on the
              // page's panel would be a raised strip drawn on a surface that
              // already has one. Zero alpha rather than `Colors.transparent`:
              // BR-18 keeps every color literal out of the widget tree, and a
              // fully faded theme color reads exactly the same as one.
              style: MenuStyle(
                backgroundColor: WidgetStatePropertyAll(
                  theme.colorScheme.surface.withValues(alpha: 0),
                ),
                elevation: const WidgetStatePropertyAll(0),
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              children: [
                LibraryMenu(showsLabel: showsLabels),
                SettingsMenu(showsLabel: showsLabels),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
