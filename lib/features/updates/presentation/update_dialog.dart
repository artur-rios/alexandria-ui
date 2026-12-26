import 'dart:io';

import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../catalog/domain/file_size.dart';
import '../../shell/presentation/form_dialog_content.dart';
import '../../shell/presentation/icon_beside_text.dart';
import '../../shell/presentation/section_heading.dart';
import '../application/update_close.dart';
import '../application/update_state.dart';
import '../domain/release_info.dart';

/// The update prompt, following the update as it moves along
/// (update-check design §5).
///
/// One route, Bifrost's, held against its barrier and Escape. The offer and
/// the download are Bifrost's dialog at a form's width (Decision 20); the
/// failures and "installing" have no title, so they stay Material's
/// `AlertDialog` drawn by the theme, their line an icon beside its words.
class UpdateDialog extends ConsumerWidget {
  /// Creates the dialog.
  const UpdateDialog({super.key});

  /// Shows the prompt over [context] and waits until it closes. An offer the
  /// owner dismissed some other way counts as "later".
  static Future<void> show(BuildContext context, WidgetRef ref) async {
    // Read before waiting: the widget that asked may be gone by the time the
    // prompt closes.
    final container = ProviderScope.containerOf(context, listen: false);
    final presence = container.read(updatePromptPresenceProvider.notifier);
    if (container.read(updatePromptPresenceProvider)) return;
    presence.mark(open: true);
    try {
      await showBifrostDialogRoute<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const UpdateDialog(),
      );
    } finally {
      presence.mark(open: false);
    }
    if (container.read(updateControllerProvider) is UpdateAvailable) {
      container.read(updateControllerProvider.notifier).later();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);

    void close() => Navigator.of(context).pop();
    Future<void> openPage(ReleaseInfo release) =>
        ref.read(browserLauncherProvider).open(release.pageUrl);

    return switch (state) {
      UpdateAvailable(:final release, :final canInstall) => BifrostDialogLayout(
        title: l10n.updateAvailableTitle(release.version.toString()),
        content: FormDialogContent(
          child: _Offer(
            release: release,
            running: ref.read(appVersionProvider),
            manual: !canInstall,
          ),
        ),
        actions: [
          if (canInstall) ...[
            TextButton(
              onPressed: () async {
                await controller.skip();
                if (context.mounted) close();
              },
              child: Text(l10n.updateSkip),
            ),
            TextButton(
              onPressed: () {
                controller.later();
                close();
              },
              child: Text(l10n.updateLater),
            ),
            FilledButton(
              autofocus: true,
              onPressed: controller.download,
              child: Text(l10n.updateNow),
            ),
          ] else ...[
            TextButton(
              onPressed: () {
                controller.later();
                close();
              },
              child: Text(l10n.updateClose),
            ),
            FilledButton(
              autofocus: true,
              onPressed: () => openPage(release),
              child: Text(l10n.updateOpenPage),
            ),
          ],
        ],
      ),
      UpdateDownloading(:final release, :final received, :final total) =>
        BifrostDialogLayout(
          title: l10n.updateAvailableTitle(release.version.toString()),
          content: FormDialogContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.updateDownloading(
                    formatFileSize(received),
                    formatFileSize(total),
                  ),
                ),
                const SizedBox(height: BifrostSpace.s8),
                // The theme's line.
                LinearProgressIndicator(
                  value: total > 0 ? received / total : null,
                ),
              ],
            ),
          ),
          actions: [
            // Not the destructive look: a download can be started again,
            // so stopping it loses nothing.
            TextButton(
              onPressed: controller.cancelDownload,
              child: Text(l10n.updateCancel),
            ),
          ],
        ),
      UpdateDownloadFailed(:final release) => _notice(
        l10n,
        message: l10n.updateDownloadFailed,
        onClose: () {
          controller.dismiss();
          close();
        },
        onOpenPage: () => openPage(release),
      ),
      UpdateVerifyFailed(:final release) => _notice(
        l10n,
        message: l10n.updateVerifyFailed,
        onClose: () {
          controller.dismiss();
          close();
        },
        onOpenPage: () => openPage(release),
      ),
      UpdateInstallFailed(:final release) => _notice(
        l10n,
        message: l10n.updateInstallFailed,
        onClose: () {
          controller.dismiss();
          close();
        },
        onOpenPage: () => openPage(release),
      ),
      UpdatePreviousFailed(:final to) => _notice(
        l10n,
        message: l10n.updatePreviousFailed(to),
        onClose: () {
          controller.dismiss();
          close();
        },
        onOpenPage: () => ref
            .read(browserLauncherProvider)
            .open('https://github.com/artur-rios/alexandria-ui/releases'),
      ),
      UpdateReadyToInstall(:final release, :final package) => _Installing(
        release: release,
        package: package,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _notice(
    AppLocalizations l10n, {
    required String message,
    required VoidCallback onClose,
    required VoidCallback onOpenPage,
  }) => AlertDialog(
    // A failure, said as one: its icon beside its words.
    content: IconBesideText.error(message),
    actions: [
      TextButton(onPressed: onClose, child: Text(l10n.updateClose)),
      FilledButton(
        autofocus: true,
        onPressed: onOpenPage,
        child: Text(l10n.updateOpenPage),
      ),
    ],
  );
}

/// The release on offer: the running version, the notes, and — for a copy
/// that cannot update itself — where to get it.
class _Offer extends StatelessWidget {
  const _Offer({
    required this.release,
    required this.running,
    required this.manual,
  });

  final ReleaseInfo release;
  final String running;
  final bool manual;

  /// The most the notes take before they scroll by themselves, as before.
  static const double notesMaxHeight = 280;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.updateYouHave(running)),
        const SizedBox(height: BifrostSpace.s16),
        SectionHeading(l10n.updateWhatsNew),
        const SizedBox(height: BifrostSpace.s4),
        // The notes bring their own bounded height: the dialog lays its
        // content out with unbounded height and scrolls it as a whole.
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: notesMaxHeight),
          child: SingleChildScrollView(
            child: MarkdownBody(data: release.notes),
          ),
        ),
        if (manual) ...[
          const SizedBox(height: BifrostSpace.s16),
          Text(l10n.updateManual),
        ],
      ],
    );
  }
}

/// Closes the application to install the verified package, once it is shown.
class _Installing extends ConsumerStatefulWidget {
  const _Installing({required this.release, required this.package});

  final ReleaseInfo release;
  final File package;

  @override
  ConsumerState<_Installing> createState() => _InstallingState();
}

class _InstallingState extends ConsumerState<_Installing> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _install());
  }

  Future<void> _install() async {
    if (!mounted) return;
    final controller = ref.read(updateControllerProvider.notifier);
    final closed = await closeForUpdate(
      context,
      ref,
      release: widget.release,
      package: widget.package,
    );
    switch (closed) {
      // The owner kept unsaved work or a scan: the offer stands, and the
      // downloaded package goes.
      case CloseForUpdate.declined:
        controller.abandonInstall();
      // The installer would not start: said, with the release page.
      case CloseForUpdate.failed:
        controller.installFailed();
      case CloseForUpdate.launched:
        break;
    }
  }

  // Not a failure: plain information, an info glyph beside words in the
  // dialog's text colour.
  @override
  Widget build(BuildContext context) => AlertDialog(
    content: IconBesideText(
      text: AppLocalizations.of(context).updateInstalling,
      icon: Icons.info_outline,
      colour: BifrostColors.of(context).info,
    ),
  );
}
