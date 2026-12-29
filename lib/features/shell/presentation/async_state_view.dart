import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/failures/failure.dart';
import '../../../core/failures/failure_messages.dart';
import '../../../core/l10n/generated/app_localizations.dart';

/// The shell's loading, failure, and loaded states, in one place
/// (FR-UX-08, FR-UX-09).
///
/// Every perceptible operation in the application renders through this rather
/// than each screen growing its own spinner and its own error text. That is
/// what makes UC-38 main flow steps 4 and 5 a property of the shell instead of
/// a habit each use case has to remember.
///
/// AF-03 is the case worth naming: when the operation fails while the loading
/// state is showing, the spinner is *replaced* by the message and a retry. It
/// is never left spinning, and it is never dismissed into an unchanged screen
/// with nothing said.
class AsyncStateView<T> extends StatelessWidget {
  /// Creates a view over [value].
  const AsyncStateView({
    required this.value,
    required this.onRetry,
    required this.builder,
    this.emptyBuilder,
    this.isEmpty,
    super.key,
  });

  /// The operation being presented.
  final AsyncValue<T> value;

  /// Runs the operation again, from the failure state.
  final VoidCallback onRetry;

  /// Builds the loaded state.
  final Widget Function(BuildContext context, T data) builder;

  /// Builds the empty state, when the screen has one.
  ///
  /// Kept separate from [builder] so the empty state is a distinct thing on
  /// screen rather than an empty list — the Testing Specification asserts that
  /// it reads as neither loading nor error (§7.1).
  final Widget Function(BuildContext context)? emptyBuilder;

  /// Whether [T] counts as empty. Required alongside [emptyBuilder].
  final bool Function(T data)? isEmpty;

  @override
  Widget build(BuildContext context) => switch (value) {
    // An error that is not a [Failure] has no status family to name, so none
    // is invented for it: it falls through to the unexpected-failure message,
    // which is what a code the application does not know reads as anyway.
    AsyncError(:final error) => ShellFailureView(
      failure: error is Failure ? error : null,
      onRetry: onRetry,
    ),
    // Checked after the error so a refresh that fails reports the failure
    // rather than sitting on a spinner: AsyncValue keeps `isLoading` true
    // while it re-runs, and AF-03 says the loading state gives way.
    AsyncLoading() => const ShellLoadingView(),
    AsyncData(:final value) =>
      emptyBuilder != null && (isEmpty?.call(value) ?? false)
          ? emptyBuilder!(context)
          : builder(context, value),
  };
}

/// The loading state every operation shows while it runs (FR-UX-08).
///
/// Bifrost's loading state, with no label of its own on screen: the state is
/// announced as "Loading", as it always was, and not written under the
/// indicator.
class ShellLoadingView extends StatelessWidget {
  /// Creates the loading state.
  const ShellLoadingView({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: AppLocalizations.of(context).loading,
    child: const BifrostLoadingState(),
  );
}

/// The failure state, with the retry AF-03 requires (FR-UX-09).
///
/// The message is derived from the failure's variant; the core's status code
/// goes to the log and never to the screen.
///
/// The application's own rather than Bifrost's error state: what it has to
/// say is a sentence with no title, which Bifrost's state would have to
/// promote to a heading. It is laid out as every failure state is
/// ([ShellFailureLayout]): Bifrost's tokens, spaced as Bifrost's states are,
/// scrolling where it is taller than its room.
class ShellFailureView extends StatelessWidget {
  /// Creates the failure state for [failure].
  const ShellFailureView({required this.onRetry, this.failure, super.key});

  /// What went wrong, when it was a typed failure.
  ///
  /// `null` when the operation threw something outside the failure model —
  /// a bug rather than a condition — which reads as the unexpected-failure
  /// message. Either way the owner gets a sentence and a retry, never a stack
  /// trace and never a status code (FR-UX-09).
  final Failure? failure;

  /// Runs the operation again.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return ShellFailureLayout(
      icon: Icons.error_outline,
      message: failure?.localizedMessage(l10n) ?? l10n.failureUnexpected,
      // Autofocused: on a failure state the retry *is* the screen's primary
      // action, and FR-UX-11 wants it reachable without a pointer.
      action: FilledButton.icon(
        autofocus: true,
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: Text(l10n.retry),
      ),
    );
  }
}

/// How a failure state is laid out, wherever it is drawn: the shell's failed
/// page (`ShellFailureView`), a viewer's (`ViewerFailureView`) and the video
/// player's.
///
/// Its [icon] above its [message], then the [detail] when there is one, then
/// the [action] when there is one, at the form's measure and spaced as
/// Bifrost's states are, scrolling where it is taller than its room. The
/// icon is not read out: the words say it.
///
/// On the page it takes the theme's colours, the icon in
/// `BifrostColors.error`. On the viewers' and the player's black surround
/// the caller passes the surround's [foreground] (`PlaybackColors`), which
/// the icon and the words take; the caller's action brings its own look.
class ShellFailureLayout extends StatelessWidget {
  /// Creates the layout of a failure saying [message] under [icon].
  const ShellFailureLayout({
    required this.icon,
    required this.message,
    this.detail,
    this.action,
    this.foreground,
    super.key,
  });

  /// The failure's glyph.
  final IconData icon;

  /// What went wrong, in one sentence.
  final String message;

  /// More about it, in the small style, when there is more.
  final String? detail;

  /// The answer to it, when there is one: a button.
  final Widget? action;

  /// The colour the icon and the words are drawn in on a ground that is not
  /// the theme's; null draws them in the theme's colours.
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = this.detail;
    final action = this.action;

    return ShellStateScroll(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: BifrostSizes.formMax),
        child: Padding(
          padding: const EdgeInsets.all(BifrostSpace.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  icon,
                  size: BifrostSpace.s24,
                  color: foreground ?? BifrostColors.of(context).error,
                ),
              ),
              const SizedBox(height: BifrostSpace.s12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
              ),
              if (detail != null) ...[
                const SizedBox(height: BifrostSpace.s8),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: foreground),
                ),
              ],
              if (action != null) ...[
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

/// A state view centred in its room, and scrolling where it is taller.
///
/// Bifrost's state views are a centred column that does not scroll: in a
/// short panel with large text the column is taller than the room the
/// controls above it leave, and would overflow. Every state of the shell
/// (a failure here, an empty state of a page) stands in this.
class ShellStateScroll extends StatelessWidget {
  /// Creates the room for [child].
  const ShellStateScroll({required this.child, super.key});

  /// The state view.
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => SingleChildScrollView(
      // Never the screen's primary scroll: the list it stands in for is.
      primary: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: room.hasBoundedWidth ? room.maxWidth : 0,
          minHeight: room.hasBoundedHeight ? room.maxHeight : 0,
        ),
        child: Center(child: child),
      ),
    ),
  );
}
