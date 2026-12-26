import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

/// An empty state that is one sentence with no title: the sentence, with an
/// icon above it and an action under it when there are.
///
/// Use it where the state has only a sentence to say ("Nothing in this
/// folder."). Bifrost's `BifrostEmptyState` needs a title, and a sentence
/// promoted to that bold heading reads as an alarm rather than as news; this
/// draws the sentence as body text instead, and is not a heading to a screen
/// reader. Where the state has a short title and a sentence under it, use
/// `BifrostEmptyState`.
///
/// It is drawn as Bifrost's states are: centred, its icon in Bifrost's muted
/// disc, the same gaps. It does not scroll: put it in `ShellStateScroll` where
/// it is a whole page, or in a `SliverFillRemaining` with no scroll body where
/// it ends a list. It has intrinsic sizes for the second, so it holds nothing
/// that is laid out on demand.
class ShellEmptyView extends StatelessWidget {
  /// Creates the state that says [message], under [icon] and above [action]
  /// when they are given.
  const ShellEmptyView({
    super.key,
    required this.message,
    this.icon,
    this.action,
  });

  /// The sentence.
  final String message;

  /// The state's icon, drawn in Bifrost's disc above the sentence; none when
  /// null.
  final IconData? icon;

  /// What the owner can do about it, under the sentence; none when null.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = BifrostColors.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BifrostSpace.s24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: BifrostSizes.formMax),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon case final IconData icon) ...[
                ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.container,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: BifrostSizes.control,
                      child: Icon(icon, color: colors.muted),
                    ),
                  ),
                ),
                const SizedBox(height: BifrostSpace.s12),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: colors.text),
              ),
              if (action case final Widget action) ...[
                const SizedBox(height: BifrostSpace.s16),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
