import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

/// A button beside a one-line text field, standing centre to centre with the
/// field's box: the collections', the watchlists' and the reading lists'
/// Create beside their name field.
///
/// Put it in a row whose children start at the top, after the field: the
/// row then keeps the button where it is when the field shows an error line
/// under its box. The box's height is the theme's: the field's content
/// padding and one line of its text at the text size the owner chose. The
/// button keeps the larger box it takes taps in; where that box is taller
/// than the field's, it reaches past the row's edges by the difference, and
/// only what is drawn is lined up.
class BesideAField extends StatelessWidget {
  /// Creates the place of [child] beside a field.
  const BesideAField({required this.child, super.key});

  /// The button.
  final Widget child;

  /// The height of a one-line text field's box drawn by the theme in
  /// [context], without the error or helper line under it.
  static double fieldBoxHeight(BuildContext context) {
    final theme = Theme.of(context);
    final padding =
        (theme.inputDecorationTheme.contentPadding ?? EdgeInsets.zero).resolve(
          Directionality.of(context),
        );
    // The style a Material 3 text field gives its text.
    final line = TextPainter(
      text: TextSpan(style: theme.textTheme.bodyLarge),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    final height = line.preferredLineHeight;
    line.dispose();

    return padding.vertical + height;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: fieldBoxHeight(context),
    child: OverflowBox(
      fit: OverflowBoxFit.deferToChild,
      minHeight: 0,
      maxHeight: double.infinity,
      child: child,
    ),
  );
}
