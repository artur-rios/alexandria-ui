import 'dart:async';
import 'dart:io';

import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/theme/app_theme.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/updates/presentation/update_dialog.dart';
import 'package:alexandria_ui/features/viewers/presentation/page_widget_factory.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';
import '../../support/fake_updates.dart';

/// The renderers that still draw with the SDK's own Material library (the
/// Markdown preview and the update's notes, the e-book and saved-page
/// reader) take this application's theme through the compatibility bridge
/// in `AlexandriaApp`'s builder (Decision 12).
void main() {
  /// The family the theme's text asks for: Geist, from the package that
  /// bundles it.
  const geist = 'packages/${BifrostFonts.package}/${BifrostFonts.sans}';

  late Directory support;

  setUp(() => support = Directory.systemTemp.createTempSync('alexandria_bt'));
  tearDown(() => support.deleteSync(recursive: true));

  /// The style the words [needle] are drawn in: every style from the root of
  /// the paragraph that holds them down to their own span, merged.
  TextStyle styleOf(WidgetTester tester, String needle) {
    TextStyle? spanStyle(InlineSpan span, TextStyle inherited) {
      if (span is! TextSpan) return null;
      final style = inherited.merge(span.style);
      if (span.text?.contains(needle) ?? false) return style;
      for (final child in span.children ?? const <InlineSpan>[]) {
        if (spanStyle(child, style) case final found?) return found;
      }
      return null;
    }

    final paragraphs = tester
        .widgetList<RichText>(find.byType(RichText))
        .where((text) => text.text.toPlainText().contains(needle));
    expect(paragraphs, isNotEmpty, reason: 'no paragraph says "$needle"');
    return spanStyle(paragraphs.first.text, const TextStyle())!;
  }

  for (final (name, mode, theme) in [
    ('Light', ThemeMode.light, AppTheme.light),
    ('Dark', ThemeMode.dark, AppTheme.dark),
  ]) {
    final text = theme.extension<BifrostColors>()!.text;

    testWidgets(
      'GivenThe${name}Theme_WhenMarkdownAndHtmlParagraphsAreDrawnUnderTheApp'
      '_ThenTheirTextIsGeistInTheTextColour',
      (tester) async {
        await tester.pumpApp(themeMode: mode);
        // Not awaited: a pushed route's future completes when it is popped.
        unawaited(
          Navigator.of(tester.element(find.byType(ShellScreen))).push(
            MaterialPageRoute<void>(
              builder: (context) => const Scaffold(
                body: Column(
                  children: [
                    MarkdownBody(data: 'A markdown paragraph'),
                    HtmlWidget(
                      '<p>An html paragraph</p>',
                      factoryBuilder: PageWidgetFactory.new,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (final needle in ['A markdown paragraph', 'An html paragraph']) {
          final style = styleOf(tester, needle);
          expect(style.fontFamily, geist, reason: needle);
          expect(style.color, text, reason: needle);
        }
      },
    );

    testWidgets('GivenThe${name}Theme_WhenTheUpdatePromptShowsItsNotes'
        '_ThenTheyAreGeistInTheTextColour', (tester) async {
      await tester.pumpApp(
        themeMode: mode,
        extraOverrides: [
          appVersionProvider.overrideWithValue('1.1.0'),
          isReleaseBuildProvider.overrideWithValue(true),
          releaseSourceProvider.overrideWithValue(
            FakeReleaseSource(aRelease('1.2.0')),
          ),
          downloaderProvider.overrideWithValue(FakeDownloader()),
          installKindProbeProvider.overrideWithValue(FakeInstallKindProbe()),
          pendingUpdateStoreProvider.overrideWith(
            (ref) async => pendingStoreIn(support),
          ),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.byType(UpdateDialog), findsOneWidget);

      final style = styleOf(tester, 'Something new in 1.2.0');
      expect(style.fontFamily, geist);
      expect(style.color, text);
    });
  }
}
