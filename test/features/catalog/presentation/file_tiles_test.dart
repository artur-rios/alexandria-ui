import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/domain/music_metadata.dart';
import 'package:alexandria_ui/features/catalog/domain/view_layout.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_details_view.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_tiles.dart';
import 'package:alexandria_ui/features/viewers/presentation/document_viewer_screen.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/fake_catalog_gateway.dart';
import '../../../support/shell_harness.dart';

/// The rows and tiles a file is drawn with (UC-13, FR-CT-03, FR-CT-10).
void main() {
  /// Opens a library folder holding the [listings] of [type].
  Future<ProviderContainer> openListing(
    WidgetTester tester, {
    Map<FileType, CatalogListing>? listings,
    FileType type = FileType.video,
    Size surfaceSize = const Size(1280, 800),
  }) async {
    final container = await tester.pumpShell(
      surfaceSize: surfaceSize,
      extraOverrides: <Override>[
        catalogGatewayProvider.overrideWithValue(
          FakeCatalogGateway(listings: listings),
        ),
      ],
    );

    await tester.openFolderHolding(type);

    return container;
  }

  group('opening a file (UC-13 main flow step 1)', () {
    /// One document, listed under Documents.
    Map<FileType, CatalogListing> aDocument({bool missing = false}) => {
      FileType.document: loadedDetails([
        aFile(
          uuid: 'doc-1',
          name: 'Solaris.epub',
          type: FileType.document,
          missingAt: missing ? DateTime(2026) : null,
        ),
      ]),
    };

    testWidgets('GivenARow_WhenItIsTapped_ThenTheFileItselfOpens', (
      tester,
    ) async {
      // It used to open a dialog about the file, with an Open button inside
      // it: two clicks and a modal to read something the owner had already
      // pointed at.
      await openListing(tester, listings: aDocument(), type: FileType.document);

      await tester.tap(find.text('Solaris.epub'));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentViewerScreen), findsOneWidget);
      expect(find.byType(FileDetailsView), findsNothing);
    });

    testWidgets('GivenARow_WhenItsDetailsButtonIsPressed_ThenTheDetailsOpen', (
      tester,
    ) async {
      // Renaming, metadata, collections and deletion all live in the details,
      // so the way in is on every row rather than behind a gesture.
      await openListing(tester, listings: aDocument(), type: FileType.document);

      await tester.tap(find.byType(FileDetailsButton));
      await tester.pumpAndSettle();

      expect(find.byType(FileDetailsView), findsOneWidget);
      expect(find.byType(DocumentViewerScreen), findsNothing);
    });

    testWidgets('GivenAMissingFile_WhenItsRowIsTapped_ThenTheDetailsOpen', (
      tester,
    ) async {
      // A file the last refresh could not find has nothing to open. The
      // details are where that is explained and where the rescan is (UC-37),
      // so that is where the tap goes rather than into a reader that would
      // only fail.
      await openListing(
        tester,
        listings: aDocument(missing: true),
        type: FileType.document,
      );

      await tester.tap(find.text('Solaris.epub'));
      await tester.pumpAndSettle();

      expect(find.byType(FileDetailsView), findsOneWidget);
      expect(find.byType(DocumentViewerScreen), findsNothing);
    });

    testWidgets('GivenTheGrid_WhenATileIsTapped_ThenTheFileItselfOpens', (
      tester,
    ) async {
      // The tile is the row in another shape; it opens what the row opens.
      final container = await openListing(
        tester,
        listings: aDocument(),
        type: FileType.document,
      );
      await container
          .read(libraryViewPreferencesProvider.notifier)
          .chooseLayout(ViewLayout.grid);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Solaris.epub'));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentViewerScreen), findsOneWidget);
    });
  });

  group('the rows (FR-CT-10)', () {
    testWidgets('GivenALargeListing_WhenItIsShown_ThenRowsAreBuiltOnDemand', (
      tester,
    ) async {
      // FR-CT-10: the scroll cost must not grow with the library. A builder
      // materializes only what fits, which is what this asserts.
      await openListing(
        tester,
        listings: {
          FileType.video: loadedDetails([
            for (var index = 0; index < 500; index++)
              aFile(
                uuid: '$index',
                type: FileType.video,
                name: 'Clip $index.mp4',
              ),
          ]),
        },
      );

      expect(find.byType(ListTile), findsWidgets);
      expect(
        tester.widgetList(find.byType(ListTile)).length,
        lessThan(100),
        reason: 'a listing that built all 500 rows would defeat FR-CT-10',
      );
    });

    testWidgets('GivenAMissingFile_WhenItIsListed_ThenItIsMarked', (
      tester,
    ) async {
      await openListing(
        tester,
        listings: {
          FileType.video: loadedDetails([
            aFile(type: FileType.video, missingAt: DateTime.utc(2026, 8, 19)),
          ]),
        },
      );

      final l10n = AppLocalizations.of(
        tester.element(find.byType(ShellScreen)),
      );
      expect(find.text(l10n.catalogFileMissing), findsOneWidget);
    });
  });

  group('one height per list (Bifrost)', () {
    /// A plain file, a tagged track with its byline and duration, a missing
    /// file, and one whose name and path are long enough to wrap.
    Map<FileType, CatalogListing> mixed() => {
      FileType.audio: loadedDetails([
        aFile(uuid: 'plain', name: 'A plain clip.mp4', type: FileType.video),
        aFile(
          uuid: 'track',
          name: 'b.flac',
          type: FileType.audio,
          tags: const MusicMetadata(
            title: 'B track',
            artist: 'Band',
            album: 'Record',
            track: 1,
          ),
          durationSeconds: 245,
        ),
        aFile(
          uuid: 'missing',
          name: 'C missing.epub',
          type: FileType.document,
          missingAt: DateTime.utc(2026, 8, 19),
        ),
        aFile(
          uuid: 'long',
          name:
              'D a recording whose name goes on and on, well past what one '
              'line of any listing could hold at this width.mp4',
          path:
              '/home/owner/videos/a folder with a long name/and another '
              'inside it/and one more, so that the path wraps/D.mp4',
          type: FileType.video,
        ),
      ]),
    };

    for (final (name, layout, height) in [
      ('AList', ViewLayout.list, FileRow.listHeight),
      ('ADetailedList', ViewLayout.detailedList, FileRow.detailedListHeight),
    ]) {
      testWidgets(
        'GivenFilesWithAndWithoutABylineADurationAPathThatWrapsOrAMissingMark'
        '_WhenDrawnAs${name}_ThenEveryRowHasOneHeight',
        (tester) async {
          final container = await openListing(
            tester,
            listings: mixed(),
            type: FileType.audio,
          );
          await container
              .read(libraryViewPreferencesProvider.notifier)
              .chooseLayout(layout);
          await tester.pumpAndSettle();

          final rows = tester.widgetList(find.byType(FileRow)).toList();
          expect(rows, hasLength(4));
          for (final row in find.byType(FileRow).evaluate()) {
            expect(
              (row.renderObject! as RenderBox).size.height,
              height,
              reason: '${(row.widget as FileRow).file.name} in $name',
            );
          }
          expect(height, greaterThanOrEqualTo(BifrostSizes.row));
          expect(tester.takeException(), isNull);
        },
      );
    }

    // In the smallest window each list is drawn in: the list at the
    // minimum, the detailed list at the narrowest that is not substituted
    // (its listing needs 900 pixels).
    for (final (name, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (layout, size) in [
        (ViewLayout.list, const Size(1024, 640)),
        (ViewLayout.detailedList, const Size(1028, 640)),
      ]) {
        testWidgets(
          'GivenTextAt${name}ItsSize_WhenEitherListIsDrawnInItsSmallestWindow'
          '_ThenItsRowsGrowAndKeepOneHeight (${layout.name})',
          (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final container = await openListing(
              tester,
              listings: mixed(),
              type: FileType.audio,
              surfaceSize: size,
            );
            await container
                .read(libraryViewPreferencesProvider.notifier)
                .chooseLayout(layout);
            await tester.pumpAndSettle();
            final l10n = AppLocalizations.of(
              tester.element(find.byType(ShellScreen)),
            );
            expect(
              find.text(l10n.layoutSubstituted),
              findsNothing,
              reason: 'the layout under test is the one drawn',
            );

            final heights = {
              for (final row in find.byType(FileRow).evaluate())
                (row.renderObject! as RenderBox).size.height,
            };
            expect(heights, hasLength(1));
            expect(heights.single, greaterThan(FileRow.listHeight));
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    for (final layout in [ViewLayout.list, ViewLayout.grid]) {
      testWidgets(
        'GivenAMissingFile_WhenItsTileOrRowIsDrawn_ThenItCarriesItsMissingIconInTheErrorColour'
        ' (${layout.name})',
        (tester) async {
          final container = await openListing(
            tester,
            listings: {
              FileType.video: loadedDetails([
                aFile(
                  type: FileType.video,
                  missingAt: DateTime.utc(2026, 8, 19),
                ),
              ]),
            },
          );
          await container
              .read(libraryViewPreferencesProvider.notifier)
              .chooseLayout(layout);
          await tester.pumpAndSettle();

          final drawn = find.byType(
            layout == ViewLayout.grid ? FileTile : FileRow,
          );
          final icon = find.descendant(
            of: drawn,
            matching: find.byIcon(Icons.report_gmailerrorred_outlined),
          );
          expect(icon, findsOneWidget);
          expect(
            tester.widget<Icon>(icon).color,
            BifrostColors.of(tester.element(drawn)).error,
          );
        },
      );
    }
  });

  group('the Music panel', () {
    Map<FileType, CatalogListing> twoTracks() => {
      FileType.audio: loadedDetails([
        aFile(
          uuid: 't2',
          name: '02 - b.flac',
          type: FileType.audio,
          tags: const MusicMetadata(
            title: 'Second',
            artist: 'Band',
            album: 'Record',
            track: 2,
          ),
          durationSeconds: 125,
        ),
        aFile(
          uuid: 't1',
          name: '01 - a.flac',
          type: FileType.audio,
          tags: const MusicMetadata(
            title: 'First',
            artist: 'Band',
            album: 'Record',
            track: 1,
          ),
          durationSeconds: 245,
        ),
      ]),
    };

    testWidgets(
      'GivenTheMusicPanel_WhenListed_ThenRowsShowTitleBylineDuration',
      (tester) async {
        await openListing(tester, listings: twoTracks(), type: FileType.audio);

        expect(find.text('First'), findsOneWidget);
        expect(find.text('01 - a.flac'), findsNothing);
        expect(find.text('Band · Record'), findsNWidgets(2));
        expect(find.text('4:05'), findsOneWidget);
      },
    );
  });
}
