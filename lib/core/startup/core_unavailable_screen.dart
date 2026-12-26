import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../di/providers.dart';
import '../failures/failure.dart';
import '../failures/failure_messages.dart';
import '../l10n/generated/app_localizations.dart';

/// The `CoreUnavailable` state (IR-06, UC-38 AF-04).
///
/// A first-class application state rather than an error dialog over a broken
/// window: no catalog call is attempted from here, and the retry re-runs the
/// startup sequence from step 1
/// (Operations & Infrastructure Document §5.2).
class CoreUnavailableScreen extends ConsumerWidget {
  /// Creates the screen for [failure].
  const CoreUnavailableScreen({required this.failure, super.key});

  /// What went wrong. Its message is localized; the status code behind it goes
  /// to the log, never to the screen.
  final Failure failure;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    // On the theme's page background (the scaffold's), from Bifrost's
    // tokens: a state of the whole window, laid out as a page reads rather
    // than centred like a state inside one.
    return Scaffold(
      body: Center(
        // Scrolls rather than overflowing a short window with large text.
        child: SingleChildScrollView(
          child: ConstrainedBox(
            // Bounded so the message stays readable on a wide display rather
            // than running the full width of the window.
            constraints: const BoxConstraints(maxWidth: BifrostSizes.formMax),
            child: Padding(
              padding: const EdgeInsets.all(BifrostSpace.s40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.report_outlined,
                      size: BifrostSizes.control,
                      color: BifrostColors.of(context).error,
                    ),
                  ),
                  const SizedBox(height: BifrostSpace.s12),
                  Text(
                    l10n.coreUnavailableTitle,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: BifrostColors.of(context).text,
                    ),
                  ),
                  const SizedBox(height: BifrostSpace.s8),
                  Text(
                    failure.localizedMessage(l10n),
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: BifrostSpace.s24),
                  // Autofocused so the screen's primary action is reachable
                  // from the keyboard without a pointer (FR-UX-11).
                  FilledButton.icon(
                    autofocus: true,
                    onPressed: () =>
                        ref.read(startupControllerProvider.notifier).retry(),
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.retry),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The state shown while the startup sequence runs (FR-UX-08): Bifrost's
/// loading state on the theme's page background.
class StartupProgressScreen extends StatelessWidget {
  /// Creates the progress state.
  const StartupProgressScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: BifrostLoadingState());
}
