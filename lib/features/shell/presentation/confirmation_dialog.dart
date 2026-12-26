import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import 'button_looks.dart';
import 'icon_beside_text.dart';

/// What a confirmation's notice on disk says, which decides how it is drawn.
///
/// Stated by the caller with the words, so that a notice is never drawn as
/// a failure for want of a choice.
enum NoticeKind {
  /// The file on disk is spared ("not affected", "not removed"): an info
  /// glyph beside words in the dialog's text colour.
  reassurance,

  /// The disk loses something for good ("This cannot be undone."): the
  /// warning glyph in the warning colour beside words in the dialog's text
  /// colour.
  warning,
}

/// What happens to the file on disk, said under a confirmation's message:
/// its [words], and the [kind] of thing they say.
class FileOnDiskNotice {
  /// Creates the notice; its [kind] is always stated.
  const FileOnDiskNotice(this.words, {required this.kind});

  /// What it says.
  final String words;

  /// Whether it reassures or warns, which decides its glyph and colour.
  final NoticeKind kind;
}

/// The modal every destructive action goes through (FR-UX-10, BR-07).
///
/// One dialog for the whole application rather than one per use case, so that
/// "names what will be removed, and whether the on-disk file is affected" is a
/// property the shell guarantees instead of a paragraph each later use case
/// has to re-read.
///
/// Bifrost's confirmation: a centred dialog as wide as its words need, within
/// Bifrost's bounds (the window is never narrower than Bifrost's medium
/// class, so never its compact bottom sheet).
///
/// Cancelling resolves to `false` and changes nothing (UC-38 AF-05) — including
/// dismissing it with the escape key or a tap outside, which resolve the same
/// way rather than to `null`, so a caller cannot accidentally treat "dismissed"
/// as "confirmed".
class ConfirmationDialog extends StatelessWidget {
  /// Creates the dialog.
  const ConfirmationDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.destructive,
    this.fileOnDiskNotice,
    super.key,
  });

  /// Whether confirming deletes, removes, discards or stops something
  /// (Decision 19).
  ///
  /// Such a confirming button takes the destructive look; one that starts or
  /// keeps something is the theme's own filled button. Stated at every call
  /// site rather than defaulted, so that each question is classified by
  /// whoever asks it.
  final bool destructive;

  /// What is about to happen, as a heading.
  final String title;

  /// What will be removed, named. Never "this item".
  final String message;

  /// The confirming action's label — the verb, not "OK".
  final String confirmLabel;

  /// What happens to the file on disk, when the action reaches it.
  ///
  /// `null` when the action is catalog-only, which is itself the answer
  /// FR-UX-10 asks for: a dialog with no notice is a dialog about a record.
  final FileOnDiskNotice? fileOnDiskNotice;

  /// Presents the dialog over [context] and resolves to what the owner chose.
  ///
  /// `false` for every way of declining, so the call site reads as a plain
  /// boolean and cannot mistake a dismissal for a confirmation.
  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    FileOnDiskNotice? fileOnDiskNotice,
    required bool destructive,
  }) async =>
      // Left by the barrier or by Escape as before: the route keeps the
      // default barrierDismissible that showDialog had, and either way out
      // answers null, read here as no.
      await showBifrostDialogRoute<bool>(
        context: context,
        size: BifrostDialogSize.confirmation,
        builder: (context) => ConfirmationDialog(
          title: title,
          message: message,
          confirmLabel: confirmLabel,
          fileOnDiskNotice: fileOnDiskNotice,
          destructive: destructive,
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final notice = fileOnDiskNotice;

    return BifrostDialogLayout(
      title: title,
      size: BifrostDialogSize.confirmation,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          if (notice != null) ...[
            const SizedBox(height: BifrostSpace.s16),
            // What happens on disk, drawn by what it says: a reassurance or
            // a warning, never a failure. The glyph says which, so the
            // colour does not carry it alone; the words keep the dialog's
            // own text colour.
            IconBesideText(
              text: notice.words,
              icon: switch (notice.kind) {
                NoticeKind.reassurance => Icons.info_outline,
                NoticeKind.warning => Icons.warning_amber,
              },
              colour: switch (notice.kind) {
                NoticeKind.reassurance => BifrostColors.of(context).info,
                NoticeKind.warning => BifrostColors.of(context).warning,
              },
              style: theme.textTheme.bodySmall,
              iconSize: BifrostSpace.s16,
            ),
          ],
        ],
      ),
      actions: [
        // Autofocus goes to cancelling, not to confirming: the keyboard must
        // reach the dialog's actions (FR-UX-11), and a destructive action that
        // fires on a stray return key is the data loss the confirmation exists
        // to prevent.
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        // A filled button either way: only its colours say that it destroys.
        FilledButton(
          style: destructive
              ? destructiveButtonStyle(context, ButtonKind.filled)
              : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}
