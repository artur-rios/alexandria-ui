import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../shell/presentation/icon_beside_text.dart';

/// A line across a viewer, above the file or its bar, saying what the viewer
/// is not showing while it goes on showing the rest: one form for the page
/// viewer's notices and the comic viewer's skipped pages.
///
/// None is a failure: the page is drawn and the comic is still being read.
/// So each sits on the `secondaryContainer` with its words in
/// `onSecondaryContainer`, and its glyph says what it is in the colour of its
/// kind: [ViewerNotice.information] for something to know,
/// [ViewerNotice.warning] for something the file lost.
class ViewerNotice extends StatelessWidget {
  /// A notice of something to know (the machine's sandbox, a script not run).
  const ViewerNotice.information({
    required this.text,
    required this.icon,
    super.key,
  }) : _isWarning = false;

  /// A notice of something the file lost (markup dropped, a picture not
  /// saved, a page that would not decode).
  const ViewerNotice.warning({
    required this.text,
    required this.icon,
    super.key,
  }) : _isWarning = true;

  /// What the notice says.
  final String text;

  /// Its own glyph, drawn in the colour of its kind.
  final IconData icon;

  final bool _isWarning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colours = BifrostColors.of(context);

    return Container(
      width: double.infinity,
      color: theme.colorScheme.secondaryContainer,
      padding: const EdgeInsets.symmetric(
        horizontal: BifrostSpace.s16,
        vertical: BifrostSpace.s4,
      ),
      child: IconBesideText(
        text: text,
        icon: icon,
        colour: _isWarning ? colours.warning : colours.info,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
        iconSize: BifrostSpace.s16,
      ),
    );
  }
}
