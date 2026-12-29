import 'package:material_ui/material_ui.dart';

/// The part of a page above its list, scrolling by itself where it is
/// taller than the room it is given: Bookmarks' form and filter, Manage
/// libraries' actions.
///
/// Give it a height to keep to (a `ConstrainedBox` whose largest height
/// leaves the list its floor) and put the list under it. Its scrollbar
/// always shows while it scrolls, so a form or an action cut off at the
/// fold says so; with nothing to scroll there is no bar. It is never the
/// page's primary scroll: the list under it is.
class FoldingHead extends StatefulWidget {
  /// Creates the head holding [child].
  const FoldingHead({required this.child, super.key});

  /// What sits above the list.
  final Widget child;

  @override
  State<FoldingHead> createState() => _FoldingHeadState();
}

class _FoldingHeadState extends State<FoldingHead> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _scroll,
    thumbVisibility: true,
    child: ScrollConfiguration(
      // This bar is the head's only one: on the desktop the platform's
      // scroll behaviour would add a second.
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        controller: _scroll,
        primary: false,
        child: widget.child,
      ),
    ),
  );
}
