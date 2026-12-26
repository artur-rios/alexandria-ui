import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../shell/presentation/async_state_view.dart';
import '../../shell/presentation/button_looks.dart';
import '../domain/file_viewer.dart';

/// What a viewer shows when it cannot present the file (FR-VW-08).
///
/// One view for every viewer, because the failures are the same set wherever
/// they happen: a file that is not there, bytes that are not what they claim,
/// a document nobody has the key to, a format nothing bundled decodes, and a
/// type with no viewer at all. Each says something different, and only the
/// first has an answer — a re-scan.
class ViewerFailureView extends ConsumerWidget {
  /// Creates the view.
  const ViewerFailureView({
    required this.failure,
    required this.name,
    this.foreground,
    super.key,
  });

  /// Why the file could not be presented.
  final ViewerFailure failure;

  /// The file's name, for a message that names it.
  final String name;

  /// The colour its icon and its words are drawn in, when it is drawn on the
  /// comic and image viewers' black surround, which passes its `onSurround`
  /// (Decision 6); its button then takes the surround's look
  /// (`surroundOutlinedButtonStyle`). Null draws it in the theme's colours,
  /// on the page.
  final Color? foreground;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final foreground = this.foreground;

    // Drawn as the shell's failed page is (`ShellFailureView`): the same
    // tokens, the same measure, and scrolling where it is taller than its
    // room.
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
                  _icon,
                  color: foreground ?? BifrostColors.of(context).error,
                ),
              ),
              const SizedBox(height: BifrostSpace.s12),
              Text(
                _message(l10n),
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
                textAlign: TextAlign.center,
              ),

              // Only a file that has gone missing has an answer. A damaged
              // document, an encrypted one, and a format nothing decodes are
              // none of them fixed by indexing again.
              if (failure == ViewerFailure.missingOnDisk) ...[
                const SizedBox(height: BifrostSpace.s16),
                OutlinedButton.icon(
                  style: foreground == null
                      ? null
                      : surroundOutlinedButtonStyle(context),
                  onPressed: () => ref
                      .read(indexRunsControllerProvider.notifier)
                      .startRefresh(),
                  icon: const Icon(Icons.autorenew),
                  label: Text(l10n.detailsRescan),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  IconData get _icon => switch (failure) {
    ViewerFailure.missingOnDisk => Icons.search_off,
    ViewerFailure.encrypted => Icons.lock_outline,
    ViewerFailure.unsupportedFormat => Icons.help_outline,
    ViewerFailure.noViewer => Icons.visibility_off_outlined,
    ViewerFailure.unreadable => Icons.broken_image_outlined,
  };

  String _message(AppLocalizations l10n) => switch (failure) {
    ViewerFailure.missingOnDisk => l10n.viewerFileMissing,
    ViewerFailure.unreadable => l10n.viewerUnreadable,
    ViewerFailure.encrypted => l10n.viewerEncrypted,
    ViewerFailure.unsupportedFormat => l10n.viewerUnsupportedFormat(name),
    ViewerFailure.noViewer => l10n.viewerNone,
  };
}
