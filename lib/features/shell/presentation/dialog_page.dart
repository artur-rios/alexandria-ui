import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

/// The page a full-screen dialog shows: a screen of the app's own opened over
/// the shell (the collections, the deleted items, a viewer), drawn as a
/// sibling app draws a page it pushes.
///
/// A `Scaffold` on `BifrostColors.background` whose bar is Bifrost's page bar
/// (`bifrostPageBar`) over an `AppBar` holding the screen's [title], its
/// close button as [leading] and its own [actions]: the glyphs and the title
/// on the page inset of the window's class, the display title in the taller
/// toolbar from 1024 px. A screen whose content is the file itself (a viewer,
/// the editor), where height is what is scarce, asks for [compactBar]:
/// Material's toolbar height and the theme's ordinary title style.
///
/// The [body] is padded by the page inset at its start and its end (Bifrost's
/// page inset is a horizontal padding), sits `BifrostSpace.s8` under the bar
/// as the shell's page does (the display bar carries the air above the
/// content), and runs to the window's bottom edge: a list in it keeps a last
/// gap of its own, inside its scroll view, so that its final row scrolls
/// clear of the edge. A viewer that fills the page passes `inset: false`.
///
/// The page is drawn on `BifrostColors.background` unless it is given a
/// [background] of its own: the comic and image viewers' black surround,
/// which is the file's ground and not a surface of the theme's. The bar stays
/// the application's either way. The video player's full screen hides the
/// bar ([showsBar]), and the body stays where it is, with its state.
///
/// The page and not the route: each screen keeps its `showDialog` and its
/// `Dialog.fullscreen`, so its ways out (Escape, the close button) and what
/// it returns stay its own.
class DialogPage extends StatelessWidget {
  /// Creates the page titled [title], showing [body].
  const DialogPage({
    required this.title,
    required this.body,
    this.leading,
    this.actions,
    this.compactBar = false,
    this.inset = true,
    this.background,
    this.showsBar = true,
    super.key,
  });

  /// The screen's title, in the bar.
  final Widget title;

  /// What comes before the title: the screen's close button.
  final Widget? leading;

  /// The screen's own actions, at the bar's end.
  final List<Widget>? actions;

  /// Whether the bar keeps Material's toolbar height and the theme's
  /// ordinary title style, rather than the page bar's display form.
  final bool compactBar;

  /// Whether the body is padded: by the page inset at its sides, and by
  /// `BifrostSpace.s8` under the bar.
  final bool inset;

  /// The page's ground, when it is not `BifrostColors.background`: a
  /// viewer's surround (`PlaybackColors.surround`).
  final Color? background;

  /// Whether the bar is drawn: false while a video fills the window
  /// (FR-PL-02). The body keeps its place in the page either way, so
  /// whatever it holds (a playing video's surface) keeps its state.
  final bool showsBar;

  /// The page's content.
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final pageInset = context.bifrostPageInset;

    return Scaffold(
      backgroundColor: background ?? BifrostColors.of(context).background,
      appBar: showsBar
          ? bifrostPageBar(
              context,
              AppBar(
                leading: leading,
                title: title,
                actions: actions,
                // Its own height and title style, which the page bar keeps:
                // the standard form at every width.
                toolbarHeight: compactBar ? kToolbarHeight : null,
                titleTextStyle: compactBar
                    ? Theme.of(context).appBarTheme.titleTextStyle
                    : null,
              ),
            )
          : null,
      body: inset
          ? Padding(
              // No padding at the bottom: a list runs to the window's edge
              // and keeps its own last gap.
              padding: EdgeInsets.fromLTRB(
                pageInset,
                BifrostSpace.s8,
                pageInset,
                0,
              ),
              child: body,
            )
          : body,
    );
  }
}
