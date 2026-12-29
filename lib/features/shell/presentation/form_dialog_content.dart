import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// The content of a form dialog drawn by Bifrost's `BifrostDialogLayout`:
/// as wide as Bifrost lets a dialog be (`BifrostSizes.dialogMax`, Decision
/// 20), whatever it holds and while it loads, so that the dialog does not
/// jump once its content comes.
///
/// From medium up Bifrost's layout is Material's scrolling `AlertDialog`,
/// which measures its parts before it lays them out to find its width. A part
/// that cannot be measured that way, because it reads its room as it is laid
/// out (a state view centred in its room, as `AsyncStateView`'s failure is),
/// would throw there. This content is measured by its width alone: the
/// widest a dialog may be, which the theme's dialog constraints then cap. Its
/// height is what laying it out gives, inside the dialog's own scroll view.
///
/// That content is laid out with unbounded height inside the dialog's scroll
/// view, so a list there brings its own bounded height.
class FormDialogContent extends StatelessWidget {
  /// Creates the content holding [child].
  const FormDialogContent({required this.child, super.key});

  /// The form's fields, or the details, in their order.
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    // Material's own way to ask an AlertDialog for its widest: the theme's
    // dialog constraints bring it down to Bifrost's maximum.
    width: double.maxFinite,
    child: _MeasuredByWidth(child: child),
  );
}

/// Answers a measuring pass for its height without asking [child], which
/// may not be measurable before it is laid out.
class _MeasuredByWidth extends SingleChildRenderObjectWidget {
  const _MeasuredByWidth({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasuredByWidth();
}

class _RenderMeasuredByWidth extends RenderProxyBox {
  // Only the dialog's width is measured beforehand (its IntrinsicWidth); the
  // column it stands in asks its parts' heights on the way, and takes none
  // of them into its width. The real height comes from layout.
  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;
}
