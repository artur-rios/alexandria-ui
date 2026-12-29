import 'dart:math' as math;

import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

/// A row of a list that names something, with a small line under the name
/// and, where the list has a second column, a few small words beside it: a
/// file with its track's byline or its path, a bookmark with its address, a
/// search result with where the file is.
///
/// Every row of such a list is one height whatever it says ([heightIn]): the
/// name, the line and the words beside are each one line, cut with an
/// ellipsis, and a row without a line keeps its room. Use it for a list whose
/// rows are this shape, a list of the app's own pages included. A row whose
/// text has to wrap, or that holds controls under its name (a progress
/// editor, an expanding tile), is not this shape: keep it a `ListTile` of its
/// own.
///
/// It is a `ListTile`, which tests find, with its tap, its leading icon and
/// its trailing widgets. The line is drawn under the name in the title's
/// place rather than as the tile's subtitle: a tile with a subtitle sizes
/// itself by Material's two-line rules, and the list keeps one height.
class TwoLineRow extends StatelessWidget {
  /// Creates the row naming [name], over [line] and beside [beside] when
  /// they are given.
  const TwoLineRow({
    required this.leading,
    required this.name,
    this.line,
    this.beside,
    this.trailing,
    this.onTap,
    super.key,
  });

  /// The icon before the name.
  final Widget leading;

  /// The name: a `Text` of one line, cut with an ellipsis (`maxLines: 1`,
  /// `TextOverflow.ellipsis`), in the tile's title style. A widget rather
  /// than a string, so that it can mark a part of itself.
  final Widget name;

  /// The small line under the name; none when null, and its room kept.
  final String? line;

  /// The small words beside the name, in a second column as wide as the
  /// name's; none when null.
  final String? beside;

  /// What comes at the row's end: its actions, a tag.
  final Widget? trailing;

  /// What a tap on the row does.
  final VoidCallback? onTap;

  /// The lowest a row is, at the text's own size, whatever the theme's lines
  /// add up to.
  ///
  /// Under Bifrost's type a name's title line (22 px) over a small line
  /// (20 px), between `BifrostSpace.s8` above and below, is 58 px: a row is
  /// `BifrostSizes.row`.
  static const double height = BifrostSizes.row;

  /// The height every row of a list is drawn at in [context]: [height], or
  /// the room a name over a line takes where the text is larger than that.
  ///
  /// [beside] says the rows hold words beside their names, whose line is
  /// then the taller of the two. A row of another shape in the same list (a
  /// folder among files) is drawn at it too.
  static double heightIn(BuildContext context, {bool beside = false}) {
    final name = _lineIn(context, ListTileTheme.of(context).titleTextStyle);
    final small = smallLineIn(context);

    return math.max(
      height,
      math.max(name, beside ? small : 0) + small + 2 * BifrostSpace.s8,
    );
  }

  /// The height one line of a row's small style (its [line], the words
  /// [beside] its name) takes in [context], at the text's size there.
  ///
  /// The measure a row of another shape in the same list adds a small line
  /// of its own by.
  static double smallLineIn(BuildContext context) =>
      _lineIn(context, ListTileTheme.of(context).subtitleTextStyle);

  /// The height of a line of [style] at the text's size in [context].
  /// Bifrost's styles carry their size and their line height; nothing is
  /// guessed for a style that would not.
  static double _lineIn(BuildContext context, TextStyle? style) {
    assert(
      style?.fontSize != null && style?.height != null,
      'A row is measured from the theme\'s text styles, which Bifrost '
      'gives a size and a line height: $style',
    );

    return MediaQuery.textScalerOf(context).scale(style!.fontSize!) *
        style.height!;
  }

  /// The small style, muted: the line's and the words beside the name.
  static TextStyle? _smallStyle(BuildContext context) =>
      ListTileTheme.of(context).subtitleTextStyle ??
      Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(color: BifrostColors.of(context).muted);

  @override
  Widget build(BuildContext context) {
    final small = _smallStyle(context);
    final beside = this.beside;
    final line = this.line;

    return ListTile(
      onTap: onTap,
      minTileHeight: heightIn(context, beside: beside != null),
      minVerticalPadding: BifrostSpace.s8,
      leading: leading,
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (beside == null)
            name
          else
            Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: BifrostSpace.s16),
                Expanded(
                  child: Text(
                    beside,
                    style: small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          if (line != null)
            Text(
              line,
              style: small,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      trailing: trailing,
    );
  }
}
