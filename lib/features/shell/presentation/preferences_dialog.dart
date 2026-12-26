import 'dart:async';

import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/providers.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../updates/application/update_state.dart';
import '../../updates/domain/install_kind.dart';
import '../../updates/presentation/update_dialog.dart';
import 'form_dialog_content.dart';
import 'icon_beside_text.dart';
import 'section_heading.dart';

/// The preferences dialog (UC-39, FR-UX-04, FR-UX-05, FR-UX-12).
///
/// A dialog rather than a screen: it opens over whatever the shell is showing,
/// which a routed screen could not do without inventing navigation no use case
/// has asked for.
///
/// Nothing here has an apply or a cancel. Each choice takes effect the moment
/// it is made (steps 3 and 5), so [preferencesClose] closes a dialog whose
/// work is already done.
///
/// Bifrost's dialog, a form's width (Decision 20); it scrolls at the
/// minimum window, its Close kept in view (NFR-07).
class PreferencesDialog extends ConsumerWidget {
  /// Creates the dialog.
  const PreferencesDialog({super.key});

  /// Presents the dialog over [context].
  ///
  /// Left by the barrier, by Escape and by Close, as before.
  static Future<void> show(BuildContext context) =>
      showBifrostDialogRoute<void>(
        context: context,
        builder: (context) => const PreferencesDialog(),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final preferences = ref.watch(preferencesControllerProvider);
    final controller = ref.read(preferencesControllerProvider.notifier);

    return BifrostDialogLayout(
      title: l10n.preferencesTitle,
      content: FormDialogContent(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (preferences.lastChangeUnsaved) ...[
              _UnsavedNotice(message: l10n.preferencesUnsaved),
              const SizedBox(height: BifrostSpace.s16),
            ],

            _GroupLabel(l10n.preferencesThemeLabel),
            RadioGroup<ThemeMode>(
              groupValue: preferences.themeMode,
              onChanged: (mode) =>
                  mode == null ? null : controller.setThemeMode(mode),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option in _ThemeOption.values)
                    RadioListTile<ThemeMode>(
                      value: option.mode,
                      title: Text(option.label(l10n)),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),

            const SizedBox(height: BifrostSpace.s16),
            _GroupLabel(l10n.preferencesLanguageLabel),
            // Keyed by a tag rather than by the nullable locale itself:
            // "follow the system" is `null`, and a null group value would
            // make every option read as unselected.
            RadioGroup<String>(
              groupValue: _LanguageOption.tagOf(preferences.locale),
              onChanged: (tag) => tag == null
                  ? null
                  : controller.setLocale(_LanguageOption.byTag(tag).locale),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option in _LanguageOption.values)
                    RadioListTile<String>(
                      value: option.tag,
                      title: Text(option.label(l10n)),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),

            // Hidden for the Flatpak, which has no network permission and
            // never checks (update-check design §1).
            if (ref.read(installKindProbeProvider).detect() !=
                InstallKind.flatpak) ...[
              const SizedBox(height: BifrostSpace.s16),
              SwitchListTile(
                title: Text(l10n.updatesCheckLabel),
                subtitle: Text(l10n.updatesCheckDescription),
                value: preferences.checksForUpdates,
                contentPadding: EdgeInsets.zero,
                onChanged: (value) =>
                    unawaited(controller.setChecksForUpdates(value)),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: () => _checkNow(context, ref),
                  child: Text(l10n.updatesCheckNow),
                ),
              ),
            ],

            const SizedBox(height: BifrostSpace.s16),
            // No heading here: a group of one control restating its
            // own name in a label above it would be the same redundancy
            // this fixes, only moved rather than removed. The switch names
            // itself.
            SwitchListTile(
              title: Text(l10n.startupRecheckLabel),
              subtitle: Text(l10n.startupRecheckDescription),
              value: preferences.rechecksAtStartup,
              contentPadding: EdgeInsets.zero,
              onChanged: (value) =>
                  unawaited(controller.setRechecksAtStartup(value)),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          // The dialog's primary action, and the only one: focused so it is
          // reachable from the keyboard (FR-UX-11). Closing applies nothing,
          // so a stray return key costs the owner nothing.
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.preferencesClose),
        ),
      ],
    );
  }
}

/// The heading above a group of options: a section's heading, in the text
/// colour.
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: BifrostSpace.s4),
    child: SectionHeading(text),
  );
}

/// What AF-02 tells the owner: applied, but not remembered.
///
/// A warning, not a failure: the choice did apply. Its icon is the warning
/// glyph in the warning colour, beside words in the container's own text
/// colour, so the box's colour does not carry it alone.
class _UnsavedNotice extends StatelessWidget {
  const _UnsavedNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(BifrostSpace.s8),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(BifrostRadius.field),
      ),
      child: IconBesideText(
        text: message,
        icon: Icons.warning_amber,
        colour: BifrostColors.of(context).warning,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onErrorContainer,
        ),
        iconSize: BifrostSpace.s16,
      ),
    );
  }
}

/// The theme choices, in the order they are offered.
enum _ThemeOption {
  system(ThemeMode.system),
  light(ThemeMode.light),
  dark(ThemeMode.dark);

  const _ThemeOption(this.mode);

  final ThemeMode mode;

  String label(AppLocalizations l10n) => switch (this) {
    _ThemeOption.system => l10n.preferencesThemeSystem,
    _ThemeOption.light => l10n.preferencesThemeLight,
    _ThemeOption.dark => l10n.preferencesThemeDark,
  };
}

/// The language choices, in the order they are offered.
///
/// The two languages name themselves rather than being translated: an owner
/// who has landed in the language they cannot read finds their own by looking
/// for the word they recognize, which only works if it is written the way they
/// would write it.
enum _LanguageOption {
  system('system', null),
  english('en', Locale('en')),
  portuguese('pt-BR', Locale('pt', 'BR'));

  const _LanguageOption(this.tag, this.locale);

  /// The value the radio group compares on, standing in for the nullable
  /// [locale].
  final String tag;

  /// The locale this option selects, or `null` to follow the system.
  final Locale? locale;

  /// The option [tag] names.
  static _LanguageOption byTag(String tag) =>
      _LanguageOption.values.firstWhere((option) => option.tag == tag);

  /// The tag standing for [locale].
  static String tagOf(Locale? locale) => switch (locale) {
    null => _LanguageOption.system.tag,
    Locale(languageCode: 'pt') => _LanguageOption.portuguese.tag,
    _ => _LanguageOption.english.tag,
  };

  /// The option's label.
  ///
  /// The two languages are deliberately not localized — they are the same
  /// words in either catalog, so translating them would only make the list
  /// harder to escape from.
  String label(AppLocalizations l10n) => switch (this) {
    _LanguageOption.system => l10n.preferencesLanguageSystem,
    _LanguageOption.english => 'English',
    _LanguageOption.portuguese => 'Português (Brasil)',
  };
}

/// "Check now": asks for the latest release and says what it found, or
/// opens the update prompt over this dialog when there is one.
///
/// The two answers are toasts through the shell's messenger, under the
/// dialog's barrier (Decision 18), and are said even when the dialog has
/// closed while the check ran: what they need is taken before the wait.
Future<void> _checkNow(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  // The root navigator's context: it outlives this dialog and reaches the
  // shell's messenger. The container likewise outlives the dialog's ref.
  final host = Navigator.of(context, rootNavigator: true).context;
  final container = ProviderScope.containerOf(context, listen: false);

  await container.read(updateControllerProvider.notifier).checkNow();

  final answer = container.read(updateControllerProvider);
  switch (answer) {
    // With the dialog gone, the prompt host offers it, as for any check.
    case UpdateAvailable():
      if (context.mounted) await UpdateDialog.show(context, ref);
    case UpdateUpToDate() || UpdateCheckFailed():
      if (host.mounted) {
        BifrostToast.show(
          host,
          answer is UpdateUpToDate
              ? l10n.updatesUpToDate
              : l10n.updatesCheckFailed,
        );
      }
      container.read(updateControllerProvider.notifier).dismiss();
    default:
      break;
  }
}
