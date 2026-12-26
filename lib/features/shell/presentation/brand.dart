import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/breakpoints.dart';
import 'shell_navigation_panel.dart';

/// Alexandria's mark: the A with its shelf on the dark tile, copied from
/// Bifrost's rendered logo set (`logos/alexandria/dist/flutter`) into
/// `assets/brand/` (`mark.png`, with its 2.0x and 3.0x variants). The tile is
/// the same in both themes, so one image serves the light and the dark one.
const ImageProvider alexandriaMark = AssetImage('assets/brand/mark.png');

/// Alexandria's mark and name, at the head of the left menu (Decision 9).
///
/// The shell lays it out as wide as the menu and keeps it there while the
/// entries under it scroll. The mark's square is centred over the entries'
/// icons at every tier: alone at the narrowest, with the name under it, on
/// one line, where the menu labels its entries beneath their icons, and with
/// the name beside it at the widest. The name is said once to a screen
/// reader, whichever way it is drawn, and the brand has no tooltip: it is
/// not something to press.
class AlexandriaBrand extends StatelessWidget {
  /// Creates the brand.
  const AlexandriaBrand({super.key});

  /// The side of the mark's square.
  static const double markSize = 32;

  @override
  Widget build(BuildContext context) {
    final name = AppLocalizations.of(context).appTitle;
    final textTheme = Theme.of(context).textTheme;
    final colour = BifrostColors.of(context).text;
    final tier = Breakpoint.from(context);
    // Decoration: the name says what the mark would, so a screen reader
    // reads one thing.
    const mark = Image(
      image: alexandriaMark,
      width: markSize,
      height: markSize,
      excludeFromSemantics: true,
    );

    final Widget drawn;
    if (tier.usesExtendedNavigation) {
      // The entries' icons start at the panel's icon inset: the mark is
      // centred on them, the name after it as a label follows its icon.
      // Material draws an icon 24 px when the theme gives no size.
      final icon = IconTheme.of(context).size ?? 24;
      drawn = Padding(
        padding: EdgeInsetsDirectional.only(
          start: ShellNavigationPanel.extendedIconInset - (markSize - icon) / 2,
          end: BifrostSpace.s12,
        ),
        child: Row(
          children: [
            mark,
            const SizedBox(width: BifrostSpace.s12),
            Expanded(
              child: Text(
                name,
                style: textTheme.titleMedium?.copyWith(color: colour),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    } else if (tier.showsNavigationLabels) {
      drawn = Padding(
        padding: const EdgeInsets.symmetric(horizontal: BifrostSpace.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            mark,
            const SizedBox(height: BifrostSpace.s4),
            Text(
              name,
              style: textTheme.labelMedium?.copyWith(color: colour),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    } else {
      drawn = const Center(child: mark);
    }

    return Semantics(
      container: true,
      label: name,
      child: ExcludeSemantics(child: drawn),
    );
  }
}
