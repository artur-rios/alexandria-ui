import 'dart:async';
import 'dart:math' as math;

import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../lifecycle/application/open_file_holds.dart';
import '../../../core/di/providers.dart';
import '../../../core/failures/failure_messages.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/breakpoints.dart';
import '../../catalog/domain/catalog_file.dart';
import '../../shell/presentation/async_state_view.dart';
import '../../shell/presentation/button_looks.dart';
import '../../shell/presentation/dialog_page.dart';
import '../../shell/presentation/icon_beside_text.dart';
import '../application/text_editor_controller.dart';

/// The room between an icon button's edge and its glyph in a page bar: the
/// bar's icons are 24 and each target is padded to `BifrostSizes.minTarget`.
const double _glyphMargin = (BifrostSizes.minTarget - 24) / 2;

/// The Markdown and text editor (UC-18, FR-ME-07).
///
/// A full-screen dialog, like the library-sources screen: editing a file is a
/// task the owner is in until they leave it, not a panel beside the listing —
/// and the source and its preview need the width.
class TextEditorScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const TextEditorScreen({super.key});

  /// Opens [file] for editing (main flow steps 1 and 2).
  static Future<void> show(
    BuildContext context,
    WidgetRef ref,
    CatalogFile file,
  ) {
    unawaited(
      ref
          .read(textEditorControllerProvider.notifier)
          .open(uuid: file.uuid, name: file.name, stamp: file.stamp),
    );

    // UC-33 AF-04: while the editor has the file open, a deletion knows about
    // it and can close it.
    final navigator = Navigator.of(context);
    final forget = ref
        .read(openFileHoldsProvider.notifier)
        .register(
          OpenFileHold(
            uuid: file.uuid,
            close: () async {
              if (navigator.canPop()) navigator.pop();
            },
          ),
        );

    return showDialog<void>(
      context: context,
      // Dismissing from outside would be a way past AF-02's warning, so the
      // only way out is the editor's own close.
      barrierDismissible: false,
      builder: (context) => const Dialog.fullscreen(child: TextEditorScreen()),
    ).whenComplete(forget);
  }

  @override
  ConsumerState<TextEditorScreen> createState() => _TextEditorScreenState();
}

class _TextEditorScreenState extends ConsumerState<TextEditorScreen> {
  /// The owner's text. Seeded when the content arrives rather than at
  /// construction, because the read is in flight while this is first built.
  final TextEditingController _controller = TextEditingController();

  /// Whether [_controller] has been filled from the loaded content.
  bool _seeded = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(textEditorControllerProvider);
    final editor = ref.read(textEditorControllerProvider.notifier);

    // The content arrives after the first frame, and a reload replaces it
    // wholesale. Neither is the owner typing, so both are safe to push into
    // the field; what is not safe is doing it on every rebuild, which would
    // move the cursor as they type.
    if (state.stage != EditorStage.loading &&
        (!_seeded || (state.stage == EditorStage.clean && !state.isDirty)) &&
        _controller.text != state.content) {
      _controller.text = state.content;
      _seeded = true;
    }

    // The editor closing, however it closes, takes this screen with it.
    ref.listen(textEditorControllerProvider, (_, next) {
      if (!next.isOpen && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });

    // FR-UX-11: save is this screen's primary action, and the owner is typing
    // when they want it. Without the shortcut the only way to it was tabbing
    // out of the field.
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyS, control: true): _SaveIntent(),
        SingleActivator(LogicalKeyboardKey.keyS, meta: true): _SaveIntent(),
      },
      child: Actions(
        actions: {
          _SaveIntent: CallbackAction<_SaveIntent>(
            onInvoke: (_) {
              // The same guard the button carries: a save that is still
              // running, or content that never loaded, has nothing to write.
              if (state.isSaving || state.stage == EditorStage.loadFailed) {
                return null;
              }
              unawaited(editor.save());
              return null;
            },
          ),
        },
        child: _editor(context, l10n, state, editor),
      ),
    );
  }

  Widget _editor(
    BuildContext context,
    AppLocalizations l10n,
    TextEditorState state,
    TextEditorController editor,
  ) {
    return DialogPage(
      compactBar: true,
      inset: false,
      title: Text(state.name),
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: l10n.editorClose,
        onPressed: () {
          // AF-02: leaving with unsaved changes asks first.
          if (editor.close()) Navigator.of(context).pop();
        },
      ),
      actions: [
        if (state.isDirty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: BifrostSpace.s8),
            child: Center(child: Text(l10n.editorUnsaved)),
          ),
        // The page bar puts the last action's glyph on the page inset, so a
        // filled button there would end a glyph's margin beyond it: this
        // room brings its edge back onto the inset, where the banner's last
        // answer ends too.
        Padding(
          padding: const EdgeInsets.only(right: _glyphMargin),
          child: FilledButton.icon(
            onPressed: state.isSaving || state.stage == EditorStage.loadFailed
                ? null
                : () => unawaited(editor.save()),
            icon: state.isSaving
                ? const SizedBox(
                    width: BifrostSpace.s16,
                    height: BifrostSpace.s16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(l10n.editorSave),
          ),
        ),
      ],
      body: switch (state.stage) {
        EditorStage.loading => const ShellLoadingView(),
        EditorStage.loadFailed => _LoadFailed(state: state),
        _ => Column(
          children: [
            if (state.question != EditorQuestion.none)
              _Question(state: state, editor: editor),
            // AF-03 / FR-ME-10: a failure that is not a question of its own
            // still has to be said, and the content below it is untouched.
            if (state.failure case final failure?
                when state.question == EditorQuestion.none)
              _Banner(
                message: failure.localizedMessage(l10n),
                kind: _BannerKind.failure,
                onDismiss: editor.dismissQuestion,
              ),
            Expanded(child: _SourceAndPreview(controller: _controller)),
          ],
        ),
      },
    );
  }
}

/// Saving the editor's content (UC-18 main flow step 5).
class _SaveIntent extends Intent {
  const _SaveIntent();
}

/// The source beside its rendered preview (FR-ME-07).
///
/// Side by side where there is room and stacked where there is not, which is
/// the same rule the rest of the application follows (FR-UX-02): the preview
/// is not dropped at the narrow tier, it moves below.
class _SourceAndPreview extends StatelessWidget {
  const _SourceAndPreview({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final source = _Source(controller: controller);

    if (Breakpoint.from(context) == Breakpoint.compact) {
      return Column(
        children: [
          Expanded(child: source),
          const Divider(height: 1, thickness: 1),
          const Expanded(child: _Preview()),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: source),
        const VerticalDivider(width: 1, thickness: 1),
        const Expanded(child: _Preview()),
      ],
    );
  }
}

/// The editable source (main flow steps 3 and 4).
class _Source extends ConsumerWidget {
  const _Source({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(textEditorControllerProvider);
    // The text starts and ends on the page inset, as the bar's glyphs and
    // the banners do: the field's own content padding is part of it.
    final inset = context.bifrostPageInset;
    final content =
        Theme.of(context).inputDecorationTheme.contentPadding?.resolve(
          Directionality.of(context),
        ) ??
        EdgeInsets.zero;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        math.max(0, inset - content.left),
        BifrostSpace.s16,
        math.max(0, inset - content.right),
        BifrostSpace.s16,
      ),
      child: TextField(
        controller: controller,
        enabled: !state.isSaving,
        autofocus: true,
        maxLines: null,
        expands: true,
        textAlignVertical: TextAlignVertical.top,
        // The source is text about text: a monospaced face is what makes
        // Markdown's indentation and fences readable as structure.
        style: BifrostTextStyles.mono,
        // The pane is the page's content, not a field in a form: no outline
        // in any state, focused included (the caret shows where the owner
        // is). Every border is said, since the theme draws one for each.
        decoration: const InputDecoration(
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
        ),
        onChanged: ref.read(textEditorControllerProvider.notifier).edit,
      ),
    );
  }
}

/// The live rendered preview (FR-ME-07).
class _Preview extends ConsumerWidget {
  const _Preview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(
      textEditorControllerProvider.select((state) => state.content),
    );

    return Markdown(
      data: content,
      // On the page inset at its sides, as the source's text is.
      padding: EdgeInsets.symmetric(
        horizontal: context.bifrostPageInset,
        vertical: BifrostSpace.s16,
      ),
      // Every colour and size comes from the theme, so the preview reads in
      // both of them (IR-10). No style sheet is passed: the package builds its
      // own from the SDK Material theme, which is a different `ThemeData` from
      // material_ui's and which the compatibility bridge in `lib/app.dart`
      // fills from this application's theme.
      selectable: true,
    );
  }
}

/// What the editor is asking, above the content it is asking about.
class _Question extends StatelessWidget {
  const _Question({required this.state, required this.editor});

  final TextEditorState state;
  final TextEditorController editor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return switch (state.question) {
      // AF-01: there was nothing to write.
      EditorQuestion.nothingToSave => _Banner(
        message: l10n.editorNothingToSave,
        kind: _BannerKind.information,
        onDismiss: editor.dismissQuestion,
      ),

      // AF-02: save, discard, or cancel.
      EditorQuestion.leavingWithUnsavedChanges => _Banner(
        message: l10n.editorLeaveUnsaved,
        kind: _BannerKind.warning,
        onDismiss: editor.dismissQuestion,
        actions: [
          TextButton(
            onPressed: editor.dismissQuestion,
            child: Text(l10n.cancel),
          ),
          // The one answer that loses the owner's text (Decision 19).
          TextButton(
            style: destructiveButtonStyle(context, ButtonKind.text),
            onPressed: editor.discardAndClose,
            child: Text(l10n.editorDiscard),
          ),
          FilledButton(
            onPressed: () => unawaited(editor.saveAndClose()),
            child: Text(l10n.editorSaveAndClose),
          ),
        ],
      ),

      // AF-05: the file changed on disk since it was read. Either answer
      // loses one version, so neither takes the destructive look: the banner
      // is the warning.
      EditorQuestion.changedOnDisk => _Banner(
        message: l10n.editorChangedOnDisk,
        kind: _BannerKind.warning,
        onDismiss: editor.dismissQuestion,
        actions: [
          TextButton(
            onPressed: () => unawaited(editor.reloadFromDisk()),
            child: Text(l10n.editorReload),
          ),
          FilledButton(
            onPressed: () => unawaited(editor.save(overwriting: true)),
            child: Text(l10n.editorOverwrite),
          ),
        ],
      ),

      // AF-04: the record is gone, and what was typed stays on screen until
      // the owner says otherwise.
      EditorQuestion.recordIsGone => _Banner(
        message: l10n.editorRecordGone,
        kind: _BannerKind.failure,
        onDismiss: editor.dismissQuestion,
      ),

      EditorQuestion.none => const SizedBox.shrink(),
    };
  }
}

/// What a banner says: something to know, a question with something at
/// stake, or something that failed.
enum _BannerKind { information, warning, failure }

/// A message across the top of the editor, with whatever it needs answering.
///
/// On its container as before (a warning and a failure on the error one),
/// its words after the icon of its kind, so that colour never tells it
/// alone.
class _Banner extends StatelessWidget {
  const _Banner({
    required this.message,
    required this.kind,
    this.onDismiss,
    this.actions = const [],
  });

  final String message;
  final _BannerKind kind;
  final VoidCallback? onDismiss;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colours = BifrostColors.of(context);
    final isOnTheErrorContainer = kind != _BannerKind.information;
    final background = isOnTheErrorContainer
        ? theme.colorScheme.errorContainer
        : theme.colorScheme.secondaryContainer;
    final foreground = isOnTheErrorContainer
        ? theme.colorScheme.onErrorContainer
        : theme.colorScheme.onSecondaryContainer;
    final (icon, colour) = switch (kind) {
      _BannerKind.information => (Icons.info_outline, colours.info),
      _BannerKind.warning => (Icons.warning_amber, colours.warning),
      _BannerKind.failure => (Icons.error_outline, colours.error),
    };
    final words = IconBesideText(
      text: message,
      icon: icon,
      colour: colour,
      style: TextStyle(color: foreground),
    );
    final answers = [
      ...actions,
      if (onDismiss != null && actions.isEmpty)
        TextButton(
          onPressed: onDismiss,
          child: Text(AppLocalizations.of(context).editorDismiss),
        ),
    ];

    // Across the whole editor, as a banner is, however short its words.
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: background,
        child: Padding(
          // From the page inset to the page inset: its words start under
          // the bar's close glyph and its last answer ends where Save does.
          padding: EdgeInsets.symmetric(
            horizontal: context.bifrostPageInset,
            vertical: BifrostSpace.s16,
          ),
          // As Material's banner lays out: one answer beside the words,
          // several on a line of their own under them, at its end. Either
          // way the last answer ends on the page inset, however long the
          // words are or however large the text.
          child: switch (answers) {
            [final answer] => Row(
              children: [
                Expanded(child: words),
                const SizedBox(width: BifrostSpace.s16),
                answer,
              ],
            ),
            _ => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                words,
                if (answers.isNotEmpty) ...[
                  const SizedBox(height: BifrostSpace.s8),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: BifrostSpace.s8,
                    runSpacing: BifrostSpace.s8,
                    children: answers,
                  ),
                ],
              ],
            ),
          },
        ),
      ),
    );
  }
}

/// What is shown when the content could not be read at all.
///
/// Bifrost's error state: a title and the reason under it, as before, with
/// no button, since nothing here can try again.
class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.state});

  final TextEditorState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return ShellStateScroll(
      child: BifrostErrorState(
        title: l10n.editorCouldNotRead,
        message: state.failure?.localizedMessage(l10n),
      ),
    );
  }
}
