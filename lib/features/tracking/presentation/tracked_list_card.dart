import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../shell/presentation/two_line_row.dart';

/// A watchlist or a reading list on a card: closed, its name over how many
/// items it tracks; opened, the items, or [empty] where it tracks none.
///
/// Closed, the name and the count are drawn as a two-line row
/// (`TwoLineRow`) draws them, one column rather than a title over a subtitle
/// (whose baselines Material spaces apart), at that row's height whatever the
/// name: every card of the list is one height, and a long name is cut. It is
/// still an `ExpansionTile`, which opens and closes as before.
class TrackedListCard extends StatelessWidget {
  /// Creates the card of the list named [name].
  const TrackedListCard({
    required this.name,
    required this.count,
    required this.trailing,
    required this.empty,
    required this.items,
    super.key,
  });

  /// The list's name.
  final String name;

  /// How many items the list tracks, in words.
  final String count;

  /// What comes at the card's end: the list's delete action.
  final Widget trailing;

  /// What the opened card says where the list tracks nothing.
  final String empty;

  /// The list's items, one row each, shown when the card is opened.
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        minTileHeight: TwoLineRow.heightIn(context),
        // Closed, no border: Material's default is two clear lines, which
        // would make the card two pixels taller than the row it holds.
        collapsedShape: const Border(),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              count,
              style: ListTileTheme.of(context).subtitleTextStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        trailing: trailing,
        children: [
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(BifrostSpace.s16),
              child: Text(empty),
            )
          else
            ...items,
        ],
      ),
    );
  }
}
