import 'dart:async';

import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/shell/presentation/confirmation_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The modal every destructive action goes through (FR-UX-10, UC-38 AF-05).
void main() {
  /// Opens the dialog and hands back what it eventually resolved to.
  ///
  /// The result is read through a holder rather than awaited inline, because
  /// the assertions run while the dialog is still on screen.
  Future<({List<bool> answers, BuildContext context})> open(
    WidgetTester tester, {
    String title = 'Delete “Blade Runner”?',
    String message = 'The record for “Blade Runner” will be removed.',
    String confirmLabel = 'Delete',
    FileOnDiskNotice? fileOnDiskNotice,
    bool destructive = true,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
    ThemeData? theme,
  }) async {
    final answers = <bool>[];
    late BuildContext captured;

    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        theme: theme ?? ThemeData.light(),
        darkTheme: ThemeData.dark(),
        themeMode: themeMode,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: const [Locale('en'), Locale('pt', 'BR')],
        home: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    unawaitedConfirmation() async => answers.add(
      await ConfirmationDialog.show(
        captured,
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        fileOnDiskNotice: fileOnDiskNotice,
        destructive: destructive,
      ),
    );

    // Deliberately not awaited: the dialog is still on screen while the
    // assertions run, and the future completes only once the owner answers.
    unawaited(unawaitedConfirmation());
    await tester.pumpAndSettle();

    return (answers: answers, context: captured);
  }

  testWidgets(
    'GivenADestructiveAction_WhenItIsConfirmed_ThenTheDialogNamesWhatIsRemoved',
    (tester) async {
      await open(tester);

      expect(find.text('Delete “Blade Runner”?'), findsOneWidget);
      expect(
        find.text('The record for “Blade Runner” will be removed.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'GivenAnActionReachingTheDisk_WhenItIsConfirmed_ThenTheDialogSaysSo',
    (tester) async {
      await open(
        tester,
        fileOnDiskNotice: const FileOnDiskNotice(
          'The file will be deleted from disk.',
          kind: NoticeKind.warning,
        ),
      );

      expect(find.text('The file will be deleted from disk.'), findsOneWidget);
    },
  );

  testWidgets(
    'GivenACatalogOnlyAction_WhenItIsConfirmed_ThenNoDiskNoticeIsShown',
    (tester) async {
      await open(tester);

      expect(find.textContaining('disk'), findsNothing);
    },
  );

  testWidgets('GivenTheDialog_WhenTheOwnerConfirms_ThenItResolvesToTrue', (
    tester,
  ) async {
    final opened = await open(tester);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(opened.answers, [true]);
  });

  testWidgets(
    'GivenTheDialog_WhenTheOwnerCancels_ThenItResolvesToFalseAndNothingChanges',
    (tester) async {
      // AF-05: cancelling changes nothing and leaves the owner where they were.
      final opened = await open(tester);
      final l10n = AppLocalizations.of(opened.context);

      await tester.tap(find.text(l10n.cancel));
      await tester.pumpAndSettle();

      expect(opened.answers, [false]);
      expect(find.byType(ConfirmationDialog), findsNothing);
    },
  );

  testWidgets(
    'GivenTheDialog_WhenItIsDismissedWithEscape_ThenItResolvesToFalse',
    (tester) async {
      // A dismissal must never be mistaken for a confirmation.
      final opened = await open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(opened.answers, [false]);
    },
  );

  testWidgets(
    'GivenTheDialog_WhenItOpens_ThenTheKeyboardStartsOnTheDecliningAction',
    (tester) async {
      // FR-UX-11 wants the actions reachable; a destructive action firing on a
      // stray return key is the loss the confirmation exists to prevent.
      final opened = await open(tester);
      final l10n = AppLocalizations.of(opened.context);

      final focused = tester.widget<TextButton>(
        find.ancestor(
          of: find.text(l10n.cancel),
          matching: find.byType(TextButton),
        ),
      );
      expect(focused.autofocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(opened.answers, [false]);
    },
  );

  for (final (name, locale) in [
    ('English', const Locale('en')),
    ('Portuguese', const Locale('pt', 'BR')),
  ]) {
    testWidgets(
      'Given${name}_WhenTheDialogOpens_ThenItsOwnStringsAreLocalized',
      (tester) async {
        final opened = await open(tester, locale: locale);
        final l10n = AppLocalizations.of(opened.context);

        expect(find.text(l10n.cancel), findsOneWidget);
      },
    );
  }

  for (final (name, mode) in [
    ('Light', ThemeMode.light),
    ('Dark', ThemeMode.dark),
  ]) {
    testWidgets(
      'GivenThe${name}Theme_WhenTheDialogOpens_ThenItRendersInThatBrightness',
      (tester) async {
        await open(tester, themeMode: mode);

        final context = tester.element(find.byType(ConfirmationDialog));
        expect(
          Theme.of(context).brightness,
          mode == ThemeMode.light ? Brightness.light : Brightness.dark,
        );
      },
    );
  }

  /// The confirming button, the one filled button of the dialog.
  Finder confirmButton() => find.descendant(
    of: find.byType(ConfirmationDialog),
    matching: find.byType(FilledButton),
  );

  /// The fill [button] is drawn on, and the colour of its label.
  (Color?, Color?) coloursOf(WidgetTester tester, Finder button) => (
    tester
        .widget<Material>(
          find.descendant(of: button, matching: find.byType(Material)).first,
        )
        .color,
    tester
        .widget<RichText>(
          find.descendant(of: button, matching: find.byType(RichText)),
        )
        .text
        .style
        ?.color,
  );

  testWidgets('GivenTheDialog_WhenItsBarrierIsTapped_ThenItResolvesToFalse', (
    tester,
  ) async {
    // A tap outside closes it, as it always did, and is no confirmation.
    final opened = await open(tester);

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(opened.answers, [false]);
    expect(find.byType(ConfirmationDialog), findsNothing);
  });

  testWidgets(
    'GivenTheDialog_WhenDrawn_ThenItIsBifrostsConfirmationInAnAlertDialog',
    (tester) async {
      await open(tester, theme: AppTheme.light);

      final layout = tester.widget<BifrostDialogLayout>(
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.byType(BifrostDialogLayout),
        ),
      );
      expect(layout.size, BifrostDialogSize.confirmation);
      expect(layout.title, 'Delete “Blade Runner”?');
      // As wide as its words need, within Bifrost's bounds for a dialog.
      final width = tester
          .getSize(
            find
                .descendant(
                  of: find.byType(AlertDialog),
                  matching: find.byType(Material),
                )
                .first,
          )
          .width;
      expect(width, inInclusiveRange(280, BifrostSizes.dialogMax));
    },
  );

  for (final (name, theme) in [
    ('Light', AppTheme.light),
    ('Dark', AppTheme.dark),
  ]) {
    testWidgets('GivenADestructiveConfirmation_WhenDrawn'
        '_ThenItsConfirmButtonIsAFilledButtonInTheErrorColoursAndCancelHasTheFocus'
        ' ($name)', (tester) async {
      final opened = await open(tester, theme: theme, destructive: true);
      final colours = BifrostColors.of(
        tester.element(find.byType(ConfirmationDialog)),
      );

      expect(confirmButton(), findsOneWidget);
      expect(
        find.descendant(of: confirmButton(), matching: find.text('Delete')),
        findsOneWidget,
      );
      expect(coloursOf(tester, confirmButton()), (
        colours.error,
        colours.onError,
      ));
      final l10n = AppLocalizations.of(opened.context);
      expect(
        Focus.of(tester.element(find.text(l10n.cancel))).hasPrimaryFocus,
        isTrue,
        reason: 'the declining action has the focus',
      );
    });

    testWidgets('GivenOneThatIsNot_WhenDrawn'
        '_ThenItsConfirmButtonIsTheThemesFilledButton ($name)', (tester) async {
      await open(tester, theme: theme, destructive: false);
      final colours = BifrostColors.of(
        tester.element(find.byType(ConfirmationDialog)),
      );

      expect(tester.widget<FilledButton>(confirmButton()).style, isNull);
      expect(coloursOf(tester, confirmButton()), (
        colours.accent,
        colours.onAccent,
      ));
    });
  }

  // The notice is drawn by what it says, and the caller says which: a
  // reassurance is not a failure, and neither is a warning.
  for (final (kind, given, then, icon) in [
    (NoticeKind.reassurance, 'AReassurance', 'AnInfoIcon', Icons.info_outline),
    (NoticeKind.warning, 'AWarning', 'TheWarningIcon', Icons.warning_amber),
  ]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final name = mode == ThemeMode.light ? 'Light' : 'Dark';
      testWidgets('Given${given}OnDisk_WhenTheConfirmationIsDrawn'
          '_ThenItIs${then}BesideWordsInTheDialogsTextColour ($name)', (
        tester,
      ) async {
        await open(
          tester,
          theme: mode == ThemeMode.light ? AppTheme.light : AppTheme.dark,
          fileOnDiskNotice: FileOnDiskNotice(
            'The file on disk is not affected.',
            kind: kind,
          ),
        );

        final line = find.widgetWithText(
          IconBesideText,
          'The file on disk is not affected.',
        );
        expect(line, findsOneWidget);
        final colours = BifrostColors.of(tester.element(line));
        final drawn = tester.widget<Icon>(
          find.descendant(of: line, matching: find.byType(Icon)),
        );
        expect(drawn.icon, icon);
        expect(
          drawn.color,
          kind == NoticeKind.reassurance ? colours.info : colours.warning,
        );
        // Beside a line of small words.
        expect(drawn.size, BifrostSpace.s16);
        final words = tester.widget<RichText>(
          find.descendant(of: line, matching: find.byType(RichText)).last,
        );
        expect(words.text.style?.color, colours.text);
        // Under the message, as before.
        expect(
          tester.getTopLeft(line).dy,
          greaterThan(
            tester
                .getBottomLeft(
                  find.text('The record for “Blade Runner” will be removed.'),
                )
                .dy,
          ),
        );
      });
    }
  }
}
