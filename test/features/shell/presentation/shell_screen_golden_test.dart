import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/brand.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_library_gateway.dart';
import '../../../support/shell_harness.dart';

/// The theme and layout of the shell (Testing Specification §7.1).
///
/// The key screen by definition: it frames every other one, so a spacing or
/// colour regression here is a regression everywhere. Captured at the medium
/// tier, where the navigation panel is labelled, and again at the minimum
/// supported window, where it collapses to icons — the two layouts FR-UX-02
/// promises, which a single image would not tell apart.
///
/// Captured on a destination whose content is a single line, rather than on
/// home. What this golden asserts is the frame: the panel, the theme's
/// colours, the spacing between them. The content inside the frame belongs to
/// whichever use case built it and is covered by that use case's own tests —
/// and letting it into the image makes this golden fail for reasons that have
/// nothing to do with the shell.
///
/// That is not hypothetical. These four goldens ran at 0.186% against Linux
/// for as long as home was one line of placeholder text; UC-14 filled it with
/// the dashboard's first-run block and they went to 0.59%, past the 0.5%
/// tolerance, on antialiasing alone. Text is what rasterizes differently
/// across platforms, so the more text a golden holds the less of its budget is
/// left for the regressions it exists to catch.
///
/// UC-28 then filled bookmarks, as that note predicted, and the goldens moved
/// to it as the emptiest area there was. UC-28's collection filing has since
/// added a filter beside the add button, so the images were regenerated
/// again. The panel has since grown an extended arrangement at the widest
/// tier, and the bookmarks area has lost the catalog search field it could
/// not answer — both visible in these images.
///
/// The panel has since lost both actions beneath its destinations — the
/// library tools and preferences now sit in the menu bar across the top of
/// the shell, which these images show above the panel and the content area.
///
/// And it has since gained a tenth destination: the libraries, which moved
/// out of that tools menu and into the panel. Ten entries still fit the
/// minimum window's height without the panel having to scroll, which these
/// images are also the record of.
///
/// Music playback has since been removed: the panel lost its music entry, back
/// to nine, and the shell lost the playback bar across its bottom. Both
/// absences are in these images.
///
/// That note's advice — move to a file type with an empty library — was tried
/// and rejected on the evidence: an empty listing renders a heading, a search
/// field, an add-folder link, a layout bar, and the empty sentence, which is
/// more text than bookmarks carries, not less. Bookmarks remains the emptiest
/// area there is. If it grows again, the honest next step is a golden that
/// masks the content area rather than another destination to move to.
///
/// The panel has since stopped listing types at all: it lists the libraries,
/// pinned ones first, below Home and Bookmarks. The images hold one pinned
/// library and one other, so the divider between the two groups is in them,
/// and the panel's own names are two short words rather than the nine labels
/// it used to carry.
///
/// The brand's mark is loaded before each picture is taken, so that every
/// image shows it whatever ran before.
///
/// Regenerate with `flutter test --update-goldens`, and look at the images.
void main() {
  const surfaces = <String, Size>{
    // The three arrangements FR-UX-02 promises: labels beside the icons,
    // labels beneath them, and icons with tooltips. The expanded tier had no
    // image because it had no behaviour of its own; it has both now.
    'expanded': Size(1700, 1000),
    'medium': Size(1280, 800),
    'minimum': Breakpoint.minimumWindowSize,
  };

  for (final surface in surfaces.entries) {
    for (final (name, mode) in [
      ('Light', ThemeMode.light),
      ('Dark', ThemeMode.dark),
    ]) {
      testWidgets(
        'GivenThe${name}ThemeAtThe${surface.key}Window_WhenTheShellOpens_ThenItMatchesItsGolden',
        (tester) async {
          final container = await tester.pumpShell(
            themeMode: mode,
            surfaceSize: surface.value,
            extraOverrides: [
              libraryGatewayProvider.overrideWithValue(
                FakeLibraryGateway(
                  libraries: const [
                    Library(
                      uuid: 'lib-1',
                      name: 'Course',
                      rootPath: '/course',
                      pinned: true,
                    ),
                    Library(uuid: 'lib-2', name: 'Films', rootPath: '/films'),
                  ],
                ),
              ),
            ],
          );

          // A widget test does not wait for an asset to decode: without this
          // the mark shows in the images only after an earlier test in the
          // run has loaded it (Decision 24).
          await tester.runAsync(
            () => precacheImage(
              alexandriaMark,
              tester.element(find.byType(ShellScreen)),
            ),
          );

          container
              .read(shellControllerProvider.notifier)
              .go(const BookmarksDestination());
          await tester.pumpAndSettle();

          await expectLater(
            find.byType(ShellScreen),
            matchesGoldenFile('goldens/shell_${surface.key}_${mode.name}.png'),
          );
        },
      );
    }
  }
}
