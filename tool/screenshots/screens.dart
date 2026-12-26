// The screens the screenshot harness draws, and the library they are drawn
// over.
//
// Every screen is the real `AlexandriaApp` in an `UncontrolledProviderScope`
// over the suite's own fakes (`test/support/`), as `pumpApp` and `pumpShell`
// pump it: the core, the settings and every gateway faked, so no capture
// reads a disk the fixture did not write, loads the native core, opens libmpv
// or CEF, or reaches a network, and a capture changes only when the app does.
// Each screen is brought to its state the way the suite's tests bring it
// there: through the fakes, the controllers, and the taps an owner makes.
//
// Fixed for every screen: `pageEngineEnabledProvider` false (no CEF: an HTML
// page shows its markup fallback), the video surface an empty box, the window
// placement faked, the clock at [_now], English.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:alexandria_ui/app.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/settings/settings_store.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_file.dart';
import 'package:alexandria_ui/features/catalog/domain/catalog_gateway.dart';
import 'package:alexandria_ui/features/catalog/domain/file_details.dart';
import 'package:alexandria_ui/features/catalog/domain/file_type.dart';
import 'package:alexandria_ui/features/catalog/domain/music_metadata.dart';
import 'package:alexandria_ui/features/catalog/domain/video_metadata.dart';
import 'package:alexandria_ui/features/catalog/domain/view_layout.dart';
import 'package:alexandria_ui/features/catalog/presentation/catalog_search_view.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_tiles.dart';
import 'package:alexandria_ui/features/catalog/presentation/music_display_name.dart';
import 'package:alexandria_ui/features/editing/presentation/text_editor_screen.dart';
import 'package:alexandria_ui/features/indexing/domain/index_gateway.dart';
import 'package:alexandria_ui/features/indexing/domain/index_run.dart';
import 'package:alexandria_ui/features/libraries/domain/catalog_stats.dart';
import 'package:alexandria_ui/features/libraries/domain/library.dart';
import 'package:alexandria_ui/features/libraries/domain/library_gateway.dart';
import 'package:alexandria_ui/features/libraries/presentation/library_view.dart';
import 'package:alexandria_ui/features/organization/domain/bookmark.dart';
import 'package:alexandria_ui/features/organization/domain/collection.dart';
import 'package:alexandria_ui/features/organization/domain/collection_gateway.dart';
import 'package:alexandria_ui/features/playback/domain/media_player.dart';
import 'package:alexandria_ui/features/playback/domain/playback_position_store.dart';
import 'package:alexandria_ui/features/playback/presentation/player_bar.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/background_activity_strip.dart';
import 'package:alexandria_ui/features/shell/presentation/confirmation_dialog.dart';
import 'package:alexandria_ui/features/shell/presentation/library_menu.dart';
import 'package:alexandria_ui/features/shell/presentation/settings_menu.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_menu_bar.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:alexandria_ui/features/tracking/domain/reading_list.dart';
import 'package:alexandria_ui/features/tracking/domain/watchlist.dart';
import 'package:alexandria_ui/features/viewers/domain/comic_gateway.dart';
import 'package:alexandria_ui/features/viewers/domain/document_gateway.dart';
import 'package:alexandria_ui/features/viewers/domain/file_viewer.dart';
import 'package:alexandria_ui/features/viewers/domain/page_content.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../test/support/failing_settings_store.dart';
import '../../test/support/fake_bookmarks.dart';
import '../../test/support/fake_catalog_gateway.dart';
import '../../test/support/fake_collection_gateway.dart';
import '../../test/support/fake_comic_gateway.dart';
import '../../test/support/fake_document_gateway.dart';
import '../../test/support/fake_folder_picker.dart';
import '../../test/support/fake_index_gateway.dart';
import '../../test/support/fake_library_gateway.dart';
import '../../test/support/fake_lifecycle_gateway.dart';
import '../../test/support/fake_media_player.dart';
import '../../test/support/fake_page_gateway.dart';
import '../../test/support/fake_playback.dart';
import '../../test/support/fake_reading_list_gateway.dart';
import '../../test/support/fake_text_content_gateway.dart';
import '../../test/support/fake_updates.dart';
import '../../test/support/fake_watch_progress_gateway.dart';
import '../../test/support/fake_watchlist_gateway.dart';
import '../../test/support/fake_window_placement.dart';
import '../../test/support/file_row.dart';
import '../../test/support/in_memory_settings_store.dart';
import '../../test/support/test_container.dart';
import 'screenshot_support.dart';

/// Pumps the app into a screen's state, its stored theme [mode], and returns
/// the world it runs over.
typedef OpenScreen =
    Future<World> Function(WidgetTester tester, ThemeMode mode);

/// What a screen measures of its window: lines for `measures.txt`.
typedef Measure = List<String> Function(WidgetTester tester, Size window);

/// One screen of the set: how it is reached, and what it must show.
class Screen {
  /// Creates a screen.
  const Screen(
    this.name, {
    required this.open,
    required this.expects,
    this.expectsAt,
    this.measure,
    this.platformTheme = false,
  });

  /// The capture's name, as the file names it.
  final String name;

  /// Pumps the app and brings it to this screen.
  final OpenScreen open;

  /// What the screen shows only in its state, each looked for in the window
  /// once the screen is open: a [String] is a text (or part of one), an
  /// [IconData] an icon, a [Type] a widget, a [Finder] what it finds. A
  /// capture without one of them fails, so a wrong state is never drawn as if
  /// it were the screen.
  final List<Object> expects;

  /// What the screen shows only at a window this many pixels wide, looked
  /// for as [expects] are: what depends on the width, such as the layout a
  /// listing is drawn in.
  final List<Object> Function(double width)? expectsAt;

  /// What the screen measures, written to `measures.txt` (light theme only).
  final Measure? measure;

  /// Whether the screen is drawn before the preferences are read (startup):
  /// its theme is then the platform's, which the capture sets to the theme
  /// asked for instead of the opposite one.
  final bool platformTheme;
}

/// The English strings, as the app shows them.
final AppLocalizations _en = lookupAppLocalizations(const Locale('en'));

// --- The fixture ------------------------------------------------------------
//
// Four libraries: "Media" and "Music" pinned, "Films" a favourite, and one
// whose name no left menu shows whole. Media holds folders and a file of
// every type, with long and short names, one of them missing on disk; Music
// holds an album with tags. Bookmarks sit in two collections; a watchlist
// and a reading list carry progress; a file and a bookmark are deleted; one
// index run failed. Covers, comic pages and images are painted here.

/// The moment the fixture is set at.
final DateTime _now = DateTime.utc(2026, 12, 20, 18);

const Library _media = Library(
  uuid: 'lib-media',
  name: 'Media',
  rootPath: '/home/owner/Media',
  pinned: true,
);

const Library _music = Library(
  uuid: 'lib-music',
  name: 'Music',
  rootPath: '/home/owner/Music',
  pinned: true,
);

const Library _films = Library(
  uuid: 'lib-films',
  name: 'Films',
  rootPath: '/media/archive/Films',
  favorite: true,
);

const Library _letters = Library(
  uuid: 'lib-letters',
  name:
      'Scanned letters, postcards and family papers from the nineteen-seventies',
  rootPath: '/media/archive/Letters',
);

const List<Library> _libraries = [_media, _music, _films, _letters];

/// A file of the Media library.
CatalogFile _file(
  String uuid,
  String name,
  FileType type, {
  String folder = '',
  int sizeBytes = 2400000,
  double? seconds,
  MusicMetadata? tags,
  DateTime? missingAt,
  String? path,
}) => aFile(
  uuid: uuid,
  name: name,
  type: type,
  path: path ?? '${_media.rootPath}/${folder.isEmpty ? '' : '$folder/'}$name',
  libraryUuid: _media.uuid,
  sizeBytes: sizeBytes,
  mtime: DateTime.utc(2026, 11, 3, 9, 30),
  indexedAt: DateTime.utc(2026, 11, 4, 8),
  durationSeconds: seconds,
  tags: tags,
  missingAt: missingAt,
);

/// The album the Music folder holds: (track, title, seconds).
const List<(int, String, int)> _album = [
  (1, 'Maré Alta', 244),
  (2, 'Cartas ao Vento', 198),
  (
    3,
    'A Very Long Song Title That Goes On Well Past Where Any Row Can Show It',
    412,
  ),
  (4, 'Sal', 175),
];

final List<CatalogFile> _tracks = [
  for (final (track, title, seconds) in _album)
    _file(
      'audio-$track',
      '0$track - $title.flac',
      FileType.audio,
      folder: 'Music',
      seconds: seconds.toDouble(),
      sizeBytes: 31000000,
      tags: MusicMetadata(
        title: title,
        artist: 'Ana Lua',
        albumArtist: 'Ana Lua',
        album: 'Cartas ao Vento',
        year: 2022,
        genre: 'MPB',
        track: track,
      ),
    ),
];

final CatalogFile _video = _file(
  'video-1',
  'Stalker (1979).mkv',
  FileType.video,
  seconds: 9660,
  sizeBytes: 4200000000,
);
final CatalogFile _longVideo = _file(
  'video-2',
  'The Long Afternoon of a Quiet Summer Holiday - Episode 01 - Director\'s Cut.mp4',
  FileType.video,
  seconds: 2710,
);
final CatalogFile _book = _file('doc-1', 'Solaris.epub', FileType.document);
final CatalogFile _longBook = _file(
  'doc-2',
  'A Very Long Book Title About the History of Libraries and Their Keepers.pdf',
  FileType.document,
);
final CatalogFile _comic = _file('comic-1', 'Watchmen 01.cbz', FileType.comic);
final CatalogFile _note = _file(
  'text-1',
  'Notes.md',
  FileType.text,
  sizeBytes: 812,
);
final CatalogFile _list = _file(
  'text-2',
  'Shopping list.txt',
  FileType.text,
  sizeBytes: 96,
);
final CatalogFile _page = _file(
  'html-1',
  'Saved article.html',
  FileType.html,
  sizeBytes: 48000,
);
final CatalogFile _missing = _file(
  'image-9',
  'Lost photo.jpg',
  FileType.image,
  missingAt: DateTime.utc(2026, 12, 18, 7),
);

/// The two images, painted at [World]'s start into its folder (the viewer
/// reads an image from its path).
CatalogFile _image(String folder, int index) => _file(
  'image-$index',
  index == 1 ? 'Beach.png' : 'Forest at dawn.png',
  FileType.image,
  path: '$folder/${index == 1 ? 'Beach.png' : 'Forest at dawn.png'}',
  sizeBytes: 120000,
);

/// The file deleted from the catalog.
final CatalogFile _deleted = aFile(
  uuid: 'doc-gone',
  name: 'Old tax notes.pdf',
  type: FileType.document,
  path: '${_media.rootPath}/Old tax notes.pdf',
  libraryUuid: _media.uuid,
  isDeleted: true,
  deletedAt: _now.subtract(const Duration(days: 4)),
);

const String _note1 = '''
# Notes

Things to read this winter:

- *Solaris*, again
- The comics in the attic
- Everything in **Saved article**

> A library is a hospital for the mind.
''';

/// The bookmarks' collections.
const List<Collection> _collections = [
  Collection(
    uuid: 'col-1',
    name: 'Reading',
    kind: CollectionKind.bookmark,
    itemCount: 2,
  ),
  Collection(
    uuid: 'col-2',
    name: 'Recipes',
    kind: CollectionKind.bookmark,
    itemCount: 1,
  ),
  Collection(
    uuid: 'col-3',
    name: 'Winter films',
    kind: CollectionKind.file,
    itemCount: 2,
  ),
];

const List<Bookmark> _bookmarks = [
  Bookmark(
    uuid: 'bm-1',
    url: 'https://example.org/articles/the-quiet-library',
    title: 'The quiet library',
    collectionUuid: 'col-1',
  ),
  Bookmark(
    uuid: 'bm-2',
    url:
        'https://example.org/a-very-long-address/that/goes/on/and/on/past/the/edge/of/any/row',
    title:
        'A bookmark whose title is long enough to be cut at the end of its row',
    collectionUuid: 'col-1',
  ),
  Bookmark(
    uuid: 'bm-3',
    url: 'https://example.com/recipes/bread',
    title: 'Bread',
    collectionUuid: 'col-2',
  ),
];

// --- Pictures ----------------------------------------------------------------

/// An RGB PNG of [width] by [height], each pixel `0xRRGGBB` as [rgb] says.
Uint8List _png(int width, int height, int Function(int x, int y) rgb) {
  final raw = BytesBuilder(copy: false);
  for (var y = 0; y < height; y++) {
    raw.addByte(0);
    for (var x = 0; x < width; x++) {
      final colour = rgb(x, y);
      raw
        ..addByte(colour >> 16 & 0xFF)
        ..addByte(colour >> 8 & 0xFF)
        ..addByte(colour & 0xFF);
    }
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, 2);
  return (BytesBuilder(copy: false)
        ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        ..add(_chunk('IHDR', header.buffer.asUint8List()))
        ..add(_chunk('IDAT', ZLibEncoder().convert(raw.takeBytes())))
        ..add(_chunk('IEND', const [])))
      .takeBytes();
}

List<int> _chunk(String type, List<int> data) {
  final body = [...type.codeUnits, ...data];
  final length = ByteData(4)..setUint32(0, data.length);
  final crc = ByteData(4)..setUint32(0, _crc32(body));
  return [...length.buffer.asUint8List(), ...body, ...crc.buffer.asUint8List()];
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

/// The album's cover: a sun over the sea.
final Uint8List _cover = _png(240, 240, (x, y) {
  final dx = x - 120;
  final dy = y - 240;
  if (dx * dx + dy * dy < 112 * 112) return 0xF2C14E;
  return y > 170 ? 0x1F6F8B : 0x8ECAE6;
});

/// A comic page: panels in a grid, with gutters.
Uint8List _comicPage(int page) => _png(400, 600, (x, y) {
  final gutter = x % 200 < 12 || y % 200 < 12;
  if (gutter) return 0xF5F0E1;
  final panel = (x ~/ 200) + 2 * (y ~/ 200) + page;
  return const [0xE4572E, 0x29335C, 0xF3A712, 0x669BBC, 0xA8C686][panel % 5];
});

/// A landscape: sky, a hill and a sun, in two moods.
Uint8List _landscape(int index) => _png(640, 400, (x, y) {
  final hill = 260 + 40 * ((x - 320) * (x - 320)) ~/ (320 * 320);
  if (y > hill) return index == 1 ? 0xE9D8A6 : 0x2D6A4F;
  final dx = x - (index == 1 ? 480 : 160);
  final dy = y - 120;
  if (dx * dx + dy * dy < 50 * 50) return index == 1 ? 0xFFB703 : 0xFFE5D9;
  return index == 1 ? 0x48CAE4 : 0x9D8189;
});

/// A comic gateway whose pages are painted, so the viewer shows a page
/// rather than the suite's one pixel.
class _PaintedComics extends FakeComicGateway {
  _PaintedComics() : super(pageCount: 24);

  @override
  Future<ComicPageOutcome> readPage({
    required String uuid,
    required int page,
  }) async {
    final read = await super.readPage(uuid: uuid, page: page);
    return switch (read) {
      ComicPageRead() => ComicPageRead(
        page: ComicPage(
          number: page,
          pageCount: pageCount,
          bytes: _comicPage(page),
        ),
      ),
      _ => read,
    };
  }
}

// --- The world ---------------------------------------------------------------

/// Where the images are painted: one fixed name under the temporary
/// directory, because their path is on screen (the detailed list, the file's
/// details) and a random one would make two runs differ by more than the look.
final String _picturesFolder = '${Directory.systemTemp.path}/alexandria_shots';

/// [_picturesFolder], emptied of what an earlier screen or an interrupted
/// run left there.
Directory _freshPicturesFolder() {
  final folder = Directory(_picturesFolder);
  if (folder.existsSync()) folder.deleteSync(recursive: true);
  return folder..createSync(recursive: true);
}

/// The fakes one screen runs over, and the container they are bound in.
class World {
  /// Creates the world the fixture describes, its preferences stored with
  /// the theme [mode]; [empty] is a first launch: no library, no file.
  World(this.mode, {bool empty = false, this.failingSettings = false})
    : folder = _freshPicturesFolder() {
    addTearDown(() {
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    });
    for (final index in [1, 2]) {
      File(
        '${folder.path}/${_image(folder.path, index).name}',
      ).writeAsBytesSync(_landscape(index));
    }
    if (empty) return;

    libraries.libraries.addAll(_libraries);
    libraries.statsOutcome = CatalogStats(
      libraries: _libraries.length,
      filesByType: {
        FileType.video: 412,
        FileType.audio: 12264,
        FileType.document: 318,
        FileType.comic: 96,
        FileType.text: 57,
        FileType.html: 23,
        FileType.image: 4180,
      },
    );
    for (final file in files) {
      final listing = catalog.listings[file.type];
      catalog.listings[file.type] = CatalogListing.loaded(
        files: [
          if (listing case CatalogListingLoaded(:final files)) ...files,
          FileDetails(file: file),
        ],
      );
      catalog.details[file.uuid] = FileDetailsOutcome.read(
        details: _details(file),
      );
    }
    catalog.deleted[FileType.document] = loadedDetails([_deleted]);
    libraries.readers[_media.uuid] = (path) =>
        _mediaFolder(path, [_image(folder.path, 1), _image(folder.path, 2)]);
    libraries.readers[_music.uuid] = (path) => _listing(
      _music,
      path,
      const [],
      [for (final track in _tracks) LibraryFile(file: track)],
    );
    libraries.readers[_films.uuid] = (path) => _listing(
      _films,
      path,
      const [],
      [LibraryFile(file: _video), LibraryFile(file: _longVideo)],
    );
    libraries.readers[_letters.uuid] = (path) =>
        _listing(_letters, path, const [], const []);

    bookmarks.bookmarks.addAll(_bookmarks);
    bookmarks.deletedBookmarks.add(
      Bookmark(
        uuid: 'bm-gone',
        url: 'https://example.net/old-news',
        title: 'Old news',
        isDeleted: true,
        deletedAt: _now.subtract(const Duration(days: 1)),
      ),
    );
    collections.collections.addAll(_collections);
    collections.membership['col-3'] = [
      CollectionMember(uuid: _video.uuid, name: _video.name),
      CollectionMember(uuid: _longVideo.uuid, name: _longVideo.name),
    ];
    watchlists.watchlists.add(
      Watchlist(
        uuid: 'wl-1',
        name: 'Winter evenings',
        items: [
          WatchProgress(
            watchlistUuid: 'wl-1',
            videoUuid: _video.uuid,
            state: WatchState.watched,
          ),
          WatchProgress(
            watchlistUuid: 'wl-1',
            videoUuid: _longVideo.uuid,
            state: WatchState.watching,
            currentEpisode: 3,
            totalEpisodes: 8,
          ),
        ],
      ),
    );
    readingLists.readingLists.add(
      ReadingList(
        uuid: 'rl-1',
        name: 'This year',
        items: [
          ReadingProgress(
            readingListUuid: 'rl-1',
            itemUuid: _book.uuid,
            targetKind: ReadingTargetKind.document,
            state: ReadingState.reading,
          ),
          ReadingProgress(
            readingListUuid: 'rl-1',
            itemUuid: _comic.uuid,
            targetKind: ReadingTargetKind.comic,
            state: ReadingState.reading,
            currentIssue: 1,
            totalIssues: 12,
          ),
        ],
      ),
    );
    index.failures[_failedRunId] = RunFailuresOutcome.read(
      failures: [
        RunFailure(
          path: '${_media.rootPath}/Documents/Damaged scan.pdf',
          reason: 'The file ended before its last page.',
        ),
        RunFailure(
          path:
              '${_media.rootPath}/Music/A file whose name goes on and on and on past the edge.flac',
          reason: 'The tags could not be read.',
        ),
      ],
    );
  }

  /// The theme stored in the preferences.
  final ThemeMode mode;

  /// Whether the settings refuse every write.
  final bool failingSettings;

  /// The folder the images are painted into: [_picturesFolder], made afresh
  /// for each screen.
  final Directory folder;

  /// Every file of the Media library, in the catalog too.
  late final List<CatalogFile> files = [
    ..._tracks,
    _video,
    _longVideo,
    _book,
    _longBook,
    _comic,
    _note,
    _list,
    _page,
    _image(folder.path, 1),
    _image(folder.path, 2),
    _missing,
  ];

  /// The settings store.
  late final SettingsStore settings = failingSettings
      ? FailingSettingsStore(
          themeMode: mode,
          locale: const Locale('en'),
          rechecksAtStartup: true,
        )
      : InMemorySettingsStore(
          themeMode: mode,
          locale: const Locale('en'),
          rechecksAtStartup: false,
        );

  // The suite's fakes, one per outward dependency, bound in [overrides]. The
  // music and the video each have a player of their own, as in the app.
  final FakeLibraryGateway libraries = FakeLibraryGateway();
  final FakeCatalogGateway catalog = FakeCatalogGateway();
  final FakeIndexGateway index = FakeIndexGateway();
  final FakeMediaPlayer music = FakeMediaPlayer();
  final FakeMediaPlayer videoPlayer = FakeMediaPlayer();
  final FakeCoverGateway covers = FakeCoverGateway();
  final FakePlaybackPositionStore positions = FakePlaybackPositionStore();
  final FakeTextContentGateway texts = FakeTextContentGateway(content: _note1);
  final FakeComicGateway comics = _PaintedComics();
  final FakeDocumentGateway documents = FakeDocumentGateway(
    outcome: const DocumentIsBook(
      title: 'Solaris',
      chapters: [
        DocumentChapter(
          title: 'The Newcomer',
          html:
              '<h1>The Newcomer</h1><p>At 19.00 hours, ship\'s time, I '
              'made my way to the launching bay.</p><p>The men around the '
              'shaft made way for me, and I climbed down into the capsule.</p>',
        ),
        DocumentChapter(title: 'The Solarists', html: '<p>Two.</p>'),
        DocumentChapter(title: 'The Visitors', html: '<p>Three.</p>'),
      ],
    ),
  );
  final FakeReadingPositionStore readingPositions = FakeReadingPositionStore();
  final FakePageGateway pages = FakePageGateway(
    outcome: const PageRead(
      content: PageContent(
        html:
            '<h1>The quiet library</h1><p><em>Saved on a winter evening.</em></p>'
            '<p>Most of a library is silence: shelves nobody visits for '
            'years, then one afternoon a hand reaches for exactly the book '
            'it needs.</p><ul><li>Keep what you love.</li>'
            '<li>Label what you keep.</li></ul>',
      ),
    ),
  );
  final FakeBookmarkGateway bookmarks = FakeBookmarkGateway();
  final FakeCollectionGateway collections = FakeCollectionGateway();
  final FakeWatchlistGateway watchlists = FakeWatchlistGateway();
  final FakeReadingListGateway readingLists = FakeReadingListGateway();
  final FakeLifecycleGateway lifecycle = FakeLifecycleGateway();
  final FakeFolderPicker picker = FakeFolderPicker(
    path: '/home/owner/Podcasts',
  );
  final FakeReleaseSource releases = FakeReleaseSource();
  final FakeDownloader downloader = FakeDownloader();

  /// The paths the file probe says are not on disk.
  final Set<String> absent = {_missing.path};

  /// Whether the update check runs as in a release build.
  bool releaseBuild = false;

  /// The container, once [pump] built it.
  late final ProviderContainer container;

  /// Reads [provider] from the container.
  T read<T>(ProviderListenable<T> provider) => container.read(provider);

  /// Every override, the suite's fakes in place of the core's gateways.
  List<Override> get overrides => [
    ...fakeCoreOverrides(settings: settings),
    pageEngineEnabledProvider.overrideWithValue(false),
    windowPlacementProvider.overrideWithValue(FakeWindowPlacement()),
    videoSurfaceProvider.overrideWithValue(
      (context) => const SizedBox.expand(),
    ),
    clockProvider.overrideWithValue(() => _now),
    libraryGatewayProvider.overrideWithValue(libraries),
    catalogGatewayProvider.overrideWithValue(catalog),
    indexGatewayProvider.overrideWithValue(index),
    runPollIntervalProvider.overrideWithValue(const Duration(hours: 1)),
    audioPlayerProvider.overrideWithValue(music),
    videoPlayerProvider.overrideWithValue(videoPlayer),
    playbackSourceGatewayProvider.overrideWithValue(
      FakePlaybackSourceGateway()
        ..pathFor = (uuid) =>
            files.firstWhere((file) => file.uuid == uuid).path,
    ),
    coverGatewayProvider.overrideWithValue(covers),
    playbackPositionsProvider.overrideWithValue(positions),
    textContentGatewayProvider.overrideWithValue(texts),
    comicGatewayProvider.overrideWithValue(comics),
    documentGatewayProvider.overrideWithValue(documents),
    readingPositionsProvider.overrideWithValue(readingPositions),
    pageGatewayProvider.overrideWithValue(pages),
    fileProbeProvider.overrideWithValue((path) => !absent.contains(path)),
    bookmarkGatewayProvider.overrideWithValue(bookmarks),
    browserLauncherProvider.overrideWithValue(FakeBrowserLauncher()),
    collectionGatewayProvider.overrideWithValue(collections),
    watchlistGatewayProvider.overrideWithValue(watchlists),
    readingListGatewayProvider.overrideWithValue(readingLists),
    lifecycleGatewayProvider.overrideWithValue(lifecycle),
    watchProgressGatewayProvider.overrideWithValue(
      FakeWatchProgressGateway(recordsEpisodes: true),
    ),
    folderPickerProvider.overrideWithValue(picker),
    appVersionProvider.overrideWithValue('3.0.1'),
    isReleaseBuildProvider.overrideWithValue(releaseBuild),
    releaseSourceProvider.overrideWithValue(releases),
    downloaderProvider.overrideWithValue(downloader),
    installKindProbeProvider.overrideWithValue(FakeInstallKindProbe()),
    pendingUpdateStoreProvider.overrideWith(
      (ref) async => pendingStoreIn(folder),
    ),
  ];

  /// Pumps the application over this world; startup runs and settles unless
  /// [start] is false.
  Future<World> pump(
    WidgetTester tester, {
    bool start = true,
    bool settles = true,
    List<Override>? replace,
  }) async {
    container = ProviderContainer(overrides: replace ?? overrides);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AlexandriaApp(),
      ),
    );
    if (!start) {
      await _frames(tester);
      return this;
    }
    await container.read(startupControllerProvider.notifier).start();
    await (settles ? _settle(tester) : _frames(tester));
    return this;
  }

  /// Starts the album's first track playing, a minute and twelve seconds in.
  Future<void> play() async {
    covers.covers[_tracks.first.uuid] = _cover;
    await read(
      audioPlaybackControllerProvider.notifier,
    ).play(_tracks.first, _tracks);
    music.report(
      const PlaybackStatus(
        isPlaying: true,
        position: Duration(minutes: 1, seconds: 12),
        duration: Duration(minutes: 4, seconds: 4),
      ),
    );
  }

  /// Has the strip follow a run of the Music library, two thirds through.
  Future<void> startIndexing() async {
    index.activeRunsOutcome = const ActiveRunsOutcome.read(runs: [_runningRun]);
    await read(activeRunsControllerProvider.notifier).refresh();
  }
}

const String _failedRunId = 'run-failed';

/// A run of the Media library that finished with two files it could not
/// read: the ones [World]'s index names for [_failedRunId].
const IndexRun _unreadableRun = IndexRun(
  runId: _failedRunId,
  root: '/home/owner/Media',
  libraryUuid: 'lib-media',
  status: IndexRunStatus.complete,
  counts: IndexRunCounts(scanned: 40, indexed: 38, failed: 2),
);

const IndexRun _runningRun = IndexRun(
  runId: 'run-music',
  root: '/home/owner/Music',
  libraryUuid: 'lib-music',
  status: IndexRunStatus.running,
  phase: IndexRunPhase.processing,
  total: 12264,
  processed: 8412,
  activeMillis: 60000,
);

/// A file's details: its tags as metadata, a page count or a size where the
/// type has one.
FileDetails _details(CatalogFile file) => FileDetails(
  file: file,
  libraryUuid: file.libraryUuid,
  metadata: {
    if (file.tags case final tags?)
      for (final MapEntry(:key, :value) in tags.toPatch().entries)
        if (key != 'type') key: '$value',
  },
  durationSeconds: file.durationSeconds,
  pageCount: file.type == FileType.document ? 312 : null,
  width: file.type == FileType.image ? 640 : null,
  height: file.type == FileType.image ? 400 : null,
);

LibraryRead _listing(
  Library library,
  String path,
  List<LibraryFolder> folders,
  List<LibraryFile> files,
) => LibraryRead.loaded(
  listing: LibraryListing(
    library: library,
    path: path,
    folders: folders,
    files: files,
  ),
);

/// The Media library: folders at its root beside a file of every type; the
/// album in its Music folder.
LibraryRead _mediaFolder(String path, List<CatalogFile> images) =>
    switch (path) {
      '' => _listing(
        _media,
        path,
        const [
          LibraryFolder(name: 'Comics', path: 'Comics'),
          LibraryFolder(name: 'Documents', path: 'Documents'),
          LibraryFolder(name: 'Music', path: 'Music'),
          LibraryFolder(
            name: 'Pictures from the long summer of twenty twenty-five',
            path: 'Pictures',
          ),
        ],
        [
          for (final file in [
            _video,
            _longVideo,
            _book,
            _longBook,
            _comic,
            _note,
            _list,
            _page,
            _missing,
          ])
            LibraryFile(file: file),
          ..._tracks.take(2).map((file) => LibraryFile(file: file)),
          ...images.map((file) => LibraryFile(file: file)),
        ],
      ),
      'Music' => _listing(_media, path, const [], [
        for (final track in _tracks) LibraryFile(file: track),
      ]),
      _ => _listing(_media, path, const [], const []),
    };

// --- Driving ----------------------------------------------------------------

/// Waits for the screen to come to rest, for ten seconds of frames at most:
/// a screen that never does is a fault, not a wait.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle(
  const Duration(milliseconds: 100),
  EnginePhase.sendSemanticsUpdate,
  const Duration(seconds: 10),
);

/// A second of frames, for a screen that never rests (a spinner, an
/// indeterminate progress bar).
Future<void> _frames(WidgetTester tester) async {
  for (var frame = 0; frame < 10; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps [target], scrolled into view first only where it is not in view.
Future<void> _tap(
  WidgetTester tester,
  Finder target, {
  bool settle = true,
}) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target);
    await _settle(tester);
  }
  await tester.tap(target);
  if (settle) {
    await _settle(tester);
  } else {
    await _frames(tester);
  }
}

/// The shell over a full world, at [destination].
Future<World> _shell(
  WidgetTester tester,
  ThemeMode mode, {
  ShellDestination destination = const HomeDestination(),
  World? world,
  Future<void> Function(World world)? before,
  bool settles = true,
}) async {
  final opened = await (world ?? World(mode)).pump(tester, settles: settles);
  opened.read(shellControllerProvider.notifier).go(destination);
  await before?.call(opened);
  await (settles ? _settle(tester) : _frames(tester));
  return opened;
}

/// The Media library open, in [layout], at its root or [folder].
Future<World> _inMedia(
  WidgetTester tester,
  ThemeMode mode, {
  ViewLayout layout = ViewLayout.list,
  World? world,
  Future<void> Function(World world)? before,
}) => _shell(
  tester,
  mode,
  world: world,
  destination: LibraryDestination(_media.uuid),
  before: (world) async {
    await world
        .read(libraryViewPreferencesProvider.notifier)
        .chooseLayout(layout);
    await before?.call(world);
  },
);

/// The details of [file], opened from its row in the Media library.
Future<World> _detailsOf(
  WidgetTester tester,
  ThemeMode mode,
  CatalogFile file, {
  World? world,
}) async {
  final opened = await _inMedia(tester, mode, world: world);
  await _reveal(tester, find.text(displayName(file)));
  await openDetailsOf(tester, displayName(file));
  await _settle(tester);
  return opened;
}

/// Scrolls the listing until [target] is built and in view: the listing
/// builds its rows lazily, so a row below the fold is not there to tap.
Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isNotEmpty) return;
  final lists = find.descendant(
    of: find.byType(LibraryView),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
    ),
  );
  await tester.scrollUntilVisible(target, 120, scrollable: lists.first);
  await _settle(tester);
}

/// [file] opened from its row in the Media library, as the owner opens it.
Future<World> _opened(
  WidgetTester tester,
  ThemeMode mode,
  CatalogFile file, {
  World? world,
  bool settle = true,
}) async {
  final opened = await _inMedia(tester, mode, world: world);
  await _reveal(tester, find.text(displayName(file)));
  await _tap(tester, find.text(displayName(file)).first, settle: settle);
  return opened;
}

/// One of the Library menu's entries, chosen as the owner chooses it.
Future<World> _tool(
  WidgetTester tester,
  ThemeMode mode,
  String label, {
  World? world,
}) async {
  final opened = await _shell(tester, mode, world: world);
  await _tap(tester, find.byType(LibraryMenu));
  await _tap(tester, find.text(label).last);
  return opened;
}

/// The Settings menu's Preferences.
Future<World> _preferences(
  WidgetTester tester,
  ThemeMode mode, {
  World? world,
}) async {
  final opened = await _shell(tester, mode, world: world);
  await _tap(tester, find.byType(SettingsMenu));
  await _tap(tester, find.text(_en.preferencesLabel).last);
  return opened;
}

/// Types [term] into the catalog search.
Future<World> _search(WidgetTester tester, ThemeMode mode, String term) async {
  final world = await _shell(tester, mode);
  await tester.enterText(
    find.descendant(
      of: find.byType(CatalogSearchField),
      matching: find.byType(TextField),
    ),
    term,
  );
  await _settle(tester);
  return world;
}

/// The editor opened on the note, from its details.
Future<World> _editor(WidgetTester tester, ThemeMode mode) async {
  final world = await _detailsOf(tester, mode, _note);
  await _tap(tester, find.byIcon(Icons.edit_note_outlined));
  return world;
}

/// The update to 3.1.0 offered, as a check finds it.
Future<World> _update(
  WidgetTester tester,
  ThemeMode mode, {
  bool downloads = false,
}) async {
  final world = World(mode)..releaseBuild = true;
  await world.pump(tester);
  world.releases.release = aRelease('3.1.0');
  if (downloads) {
    world.downloader
      ..contents['https://example.test/alexandria-installer-3.1.0-linux-x64.sh'] =
          'abc'
      ..gate = Completer<void>();
  }
  await world.read(updateControllerProvider.notifier).checkNow();
  await _settle(tester);
  return world;
}

/// The heights of the shell's bars and content area, and the listing's
/// width, in [window].
List<String> _measureShell(WidgetTester tester, Size window) {
  String height(Type type) {
    final found = find.byType(type);
    return found.evaluate().isEmpty
        ? '$type: absent'
        : '$type: ${tester.getSize(found.first).height} high, top at '
              '${tester.getTopLeft(found.first).dy}';
  }

  final listing = find.byType(LibraryView);
  final panel = find.byType(ShellContentArea);
  return [
    '${window.width.round()} x ${window.height.round()}:',
    '  ${height(ShellMenuBar)}',
    '  ${height(ShellContentArea)}',
    '  ${height(PlayerBar)}',
    '  ${height(BackgroundActivityStrip)}',
    if (listing.evaluate().isNotEmpty)
      '  LibraryView: ${tester.getSize(listing).width} wide, '
          '${tester.getSize(listing).height} high, left at '
          '${tester.getTopLeft(listing).dx}',
    if (panel.evaluate().isNotEmpty)
      '  ShellContentArea: ${tester.getSize(panel).width} wide, left at '
          '${tester.getTopLeft(panel).dx}',
  ];
}

/// A file's row of the listing: the detailed list's, with the path beside
/// the name, or the plain list's.
Finder _fileRow({required bool detailed}) => find.byWidgetPredicate(
  (widget) => widget is FileRow && widget.detailed == detailed,
  description: detailed ? 'a detailed file row' : 'a plain file row',
);

// --- The screens --------------------------------------------------------------

/// The screens, each at three widths and in both themes.
final List<Screen> screens = <Screen>[
  Screen(
    'startup-progress',
    open: (tester, mode) => World(mode).pump(tester, start: false),
    expects: const [CircularProgressIndicator],
    platformTheme: true,
  ),
  Screen(
    'core-unavailable',
    open: (tester, mode) async {
      final world = World(mode);
      // A path with no file behind it: startup's first step checks the disk.
      return world.pump(
        tester,
        replace: [
          ...fakeCoreOverrides(
            libraryPath: 'no/such/library.so',
            settings: world.settings,
          ),
          windowPlacementProvider.overrideWithValue(FakeWindowPlacement()),
        ],
      );
    },
    platformTheme: true,
    expects: [_en.coreUnavailableTitle, _en.retry],
  ),
  Screen(
    'home-first-run',
    open: (tester, mode) =>
        _shell(tester, mode, world: World(mode, empty: true)),
    expects: [_en.catalogEmptyFirstRun],
  ),
  Screen(
    'home',
    open: _shell,
    expects: [_en.homeFavorites, _films.name, _en.homeStatistics],
  ),
  Screen(
    'bookmarks',
    open: (tester, mode) =>
        _shell(tester, mode, destination: const BookmarksDestination()),
    expects: [_bookmarks.first.title, _bookmarks.last.title],
  ),
  Screen(
    'bookmarks-empty',
    open: (tester, mode) => _shell(
      tester,
      mode,
      destination: const BookmarksDestination(),
      world: World(mode)..bookmarks.bookmarks.clear(),
    ),
    expects: [_en.bookmarksNone],
  ),
  Screen(
    'bookmarks-form',
    open: (tester, mode) async {
      final world = await _shell(
        tester,
        mode,
        destination: const BookmarksDestination(),
      );
      await _tap(tester, find.text(_en.bookmarkAdd).first);
      return world;
    },
    expects: [_en.bookmarkUrlLabel, _en.bookmarkTitleLabel],
  ),
  Screen(
    'search',
    open: (tester, mode) => _search(tester, mode, 'ta'),
    expects: [_en.searchResultsFor('ta'), 'Cartas ao Vento'],
  ),
  Screen(
    'search-none',
    open: (tester, mode) => _search(tester, mode, 'zebra'),
    expects: [_en.searchNoResults('zebra')],
  ),
  Screen(
    'library-list',
    open: _inMedia,
    expects: [_media.name, 'Documents', 'Pictures from the long summer'],
  ),
  Screen(
    'library-detailed',
    open: (tester, mode) =>
        _inMedia(tester, mode, layout: ViewLayout.detailedList),
    expects: [_media.name, 'Documents'],
    // At 1024 the listing is under the detailed list's 900 px floor (895 px
    // in the old shell, 896 in Bifrost's), so the plain list is drawn and the
    // notice says so; from 1280 the rows carry their paths.
    expectsAt: (width) => width < 1280
        ? [_en.layoutSubstituted, _fileRow(detailed: false)]
        : [_fileRow(detailed: true), '${_media.rootPath}/'],
  ),
  Screen(
    'library-grid',
    open: (tester, mode) => _inMedia(tester, mode, layout: ViewLayout.grid),
    // The grid has no floor: its file cards at every width.
    expects: [_media.name, 'Documents', FileTile],
  ),
  Screen(
    'library-empty',
    open: (tester, mode) =>
        _shell(tester, mode, destination: LibraryDestination(_letters.uuid)),
    expects: [_en.libraryEmptyRoot],
  ),
  Screen(
    'library-run-unreadable',
    // The header's run line, with the button that names the files under its
    // words.
    open: (tester, mode) async {
      final world = World(mode);
      world.index.readOutcomes = [
        const IndexRunOutcome.read(run: _unreadableRun),
      ];
      await _inMedia(tester, mode, world: world);
      await tester.runAsync(
        () => world
            .read(indexRunsControllerProvider.notifier)
            .follow(_media.uuid, _failedRunId),
      );
      await _settle(tester);
      return world;
    },
    expects: [_en.libraryRunFailedCount(2), _en.runFailuresOpen],
  ),
  Screen(
    'library-menu',
    open: (tester, mode) async {
      final world = await _shell(tester, mode);
      await _tap(tester, find.byType(LibraryMenu));
      return world;
    },
    expects: [_en.libraryMenuManage, _en.deletedItemsOpen],
  ),
  Screen(
    'menu-context',
    open: (tester, mode) async {
      final world = await _shell(tester, mode);
      await tester.tap(
        find.byKey(ValueKey(_media.uuid)),
        buttons: kSecondaryButton,
      );
      await _settle(tester);
      return world;
    },
    expects: [_en.libraryRenameEntry],
  ),
  Screen(
    'menu-load-error',
    open: (tester, mode) => _shell(
      tester,
      mode,
      world: World(mode)
        ..libraries.browseOutcome = const LibraryBrowse.failed(
          failure: Failure.unexpected(
            family: CoreStatusFamily.library,
            code: 99,
          ),
        ),
      // Something on the screen never comes to rest: it is drawn after a
      // second of frames.
      settles: false,
    ),
    expects: const [Icons.sync_problem],
  ),
  Screen(
    'details',
    open: (tester, mode) => _detailsOf(tester, mode, _tracks.first),
    expects: [_en.detailsTitle, 'Ana Lua'],
  ),
  Screen(
    'details-missing',
    open: (tester, mode) => _opened(tester, mode, _missing),
    expects: [_en.detailsMissingHint],
  ),
  Screen(
    'details-deleted',
    // The book deleted from its own details, as the owner deletes it: the
    // details read the record again and say that it is deleted, with
    // Restore.
    open: (tester, mode) async {
      final world = await _detailsOf(tester, mode, _book);
      await _tap(tester, find.text(_en.deleteFile).last);
      world.catalog.details[_book.uuid] = FileDetailsOutcome.read(
        details: _details(_book).copyWith(isDeleted: true),
      );
      await _tap(
        tester,
        find.descendant(
          of: find.byType(ConfirmationDialog),
          matching: find.widgetWithText(FilledButton, _en.deleteFile),
        ),
      );
      return world;
    },
    expects: [_en.detailsStateDeleted, _en.restoreRecord],
  ),
  Screen(
    'rename-file',
    open: (tester, mode) async {
      final world = await _detailsOf(tester, mode, _list);
      await _tap(tester, find.byIcon(Icons.drive_file_rename_outline));
      return world;
    },
    expects: [_en.renameTitle],
  ),
  Screen(
    'music-metadata',
    open: (tester, mode) async {
      final world = await _detailsOf(tester, mode, _tracks.first);
      await _tap(tester, find.text(_en.detailsEditMetadata));
      return world;
    },
    expects: [_en.musicMetadataTitle, _en.musicMetadataFieldAlbumArtist],
  ),
  Screen(
    'video-metadata',
    open: (tester, mode) async {
      final world = await _detailsOf(tester, mode, _video);
      await _tap(tester, find.text(_en.detailsEditMetadata));
      return world;
    },
    expects: [_en.videoMetadataTitle, _en.videoMetadataMovie],
  ),
  Screen(
    'video-marking',
    // The series being followed in the watchlist marked as a movie, then
    // saved: the form asks before the per-episode progress is replaced.
    open: (tester, mode) async {
      final world = World(mode);
      // A record that reads as a real series, so the form's fields are not
      // blank behind the question.
      world.catalog.details[_longVideo.uuid] = FileDetailsOutcome.read(
        details: _details(_longVideo).copyWith(
          metadata: {
            VideoField.title.wireName:
                'The Long Afternoon of a Quiet Summer Holiday',
            VideoField.year.wireName: '2019',
            VideoField.resolution.wireName: '1920x1080',
            VideoField.mediaKind.wireName: MediaKind.series.wireName,
          },
        ),
      );
      await _detailsOf(tester, mode, _longVideo, world: world);
      await _tap(tester, find.text(_en.detailsEditMetadata));
      await _tap(tester, find.text(_en.videoMetadataMovie));
      await _tap(tester, find.text(_en.videoMetadataSave).last);
      return world;
    },
    expects: [
      _en.videoMetadataMarkingWarning,
      _en.videoMetadataMarkingCancel,
      _en.videoMetadataMarkingConfirm,
    ],
  ),
  Screen(
    'library-name',
    open: (tester, mode) => _tool(tester, mode, _en.libraryMenuAdd),
    expects: [_en.libraryNameLabel],
  ),
  Screen(
    'manage-libraries',
    open: (tester, mode) => _tool(tester, mode, _en.libraryMenuManage),
    expects: [_en.libraryAdd, _music.name],
  ),
  Screen(
    'collections',
    open: (tester, mode) => _tool(tester, mode, _en.collectionsOpen),
    expects: [_en.collectionsTitle, 'Winter films'],
  ),
  Screen(
    'collection-members',
    open: (tester, mode) async {
      final world = await _tool(tester, mode, _en.collectionsOpen);
      await _tap(tester, find.text('Winter films').last);
      return world;
    },
    expects: [_video.name],
  ),
  Screen(
    'collection-chooser',
    open: (tester, mode) async {
      final world = await _tool(tester, mode, _en.collectionsOpen);
      await _tap(tester, find.text('Winter films').last);
      await _tap(tester, find.text(_en.collectionAddItems).last);
      return world;
    },
    expects: [_en.collectionAddChosen],
  ),
  Screen(
    'watchlists',
    open: (tester, mode) async {
      final world = await _tool(tester, mode, _en.watchlistsOpen);
      await _tap(tester, find.text('Winter evenings').last);
      return world;
    },
    expects: ['Winter evenings', _video.name],
  ),
  Screen(
    'reading-lists',
    open: (tester, mode) async {
      final world = await _tool(tester, mode, _en.readingListsOpen);
      await _tap(tester, find.text('This year').last);
      return world;
    },
    expects: ['This year', _book.name],
  ),
  Screen(
    'deleted-items',
    open: (tester, mode) => _tool(tester, mode, _en.deletedItemsOpen),
    expects: [_deleted.name, 'Old news'],
  ),
  Screen(
    'missing-files',
    open: (tester, mode) => _tool(tester, mode, _en.missingFilesOpen),
    expects: [_missing.name],
  ),
  Screen(
    'run-failures',
    open: (tester, mode) async {
      final world = World(mode);
      world.index.readOutcomes = [
        const IndexRunOutcome.read(run: _unreadableRun),
      ];
      await _tool(tester, mode, _en.libraryMenuManage, world: world);
      await tester.runAsync(
        () => world
            .read(indexRunsControllerProvider.notifier)
            .follow(_media.uuid, _failedRunId),
      );
      await _settle(tester);
      await _tap(tester, find.text(_en.runFailuresOpen).first);
      return world;
    },
    expects: [_en.runFailuresTitle, 'The file ended before its last page.'],
  ),
  const Screen(
    'editor',
    open: _editor,
    expects: ['Things to read this winter:'],
  ),
  Screen(
    'editor-unsaved',
    open: (tester, mode) async {
      final world = await _editor(tester, mode);
      await tester.enterText(
        find.descendant(
          of: find.byType(TextEditorScreen),
          matching: find.byType(TextField),
        ),
        '$_note1\n- One more thing',
      );
      await _settle(tester);
      await _tap(tester, find.byTooltip(_en.editorClose));
      return world;
    },
    expects: [_en.editorLeaveUnsaved, _en.editorSaveAndClose],
  ),
  Screen(
    'preferences',
    open: _preferences,
    expects: [_en.preferencesThemeLabel, _en.preferencesLanguageLabel],
  ),
  Screen(
    'preferences-unsaved',
    open: (tester, mode) async {
      final world = await _preferences(
        tester,
        mode,
        world: World(mode, failingSettings: true),
      );
      await _tap(tester, find.text(_en.startupRecheckLabel));
      // The notice is at the head of the dialog, scrolled away to reach the
      // switch.
      await tester.ensureVisible(find.text(_en.preferencesUnsaved));
      await _settle(tester);
      return world;
    },
    expects: [_en.preferencesUnsaved],
  ),
  Screen(
    'confirm-on-disk',
    open: (tester, mode) async {
      final world = await _detailsOf(tester, mode, _book);
      await _tap(tester, find.text(_en.deleteFile).last);
      return world;
    },
    expects: [_en.deleteFileOnDisk],
  ),
  Screen(
    'update',
    open: _update,
    expects: [_en.updateAvailableTitle('3.1.0'), _en.updateNow],
  ),
  Screen(
    'update-downloading',
    open: (tester, mode) async {
      final world = await _update(tester, mode, downloads: true);
      await _tap(tester, find.text(_en.updateNow), settle: false);
      return world;
    },
    expects: const [LinearProgressIndicator],
  ),
  Screen(
    'update-failed',
    open: (tester, mode) async {
      final world = await _update(tester, mode);
      await _tap(tester, find.text(_en.updateNow));
      return world;
    },
    expects: [_en.updateDownloadFailed, _en.updateOpenPage],
  ),
  Screen(
    'comic',
    open: (tester, mode) => _opened(tester, mode, _comic),
    expects: [_en.comicPageOf(1, 24)],
  ),
  Screen(
    'comic-skipped',
    // A page that does not decode, met by turning to it: the viewer skips to
    // the next page and says which it could not read, above the page bar.
    open: (tester, mode) async {
      final world = World(mode)..comics.undecodable.add(2);
      await _opened(tester, mode, _comic, world: world);
      await _tap(tester, find.byTooltip(_en.comicNextPage));
      return world;
    },
    expects: [_en.comicPagesSkipped('2'), _en.comicPageOf(3, 24)],
  ),
  Screen(
    'comic-failed',
    open: (tester, mode) => _opened(
      tester,
      mode,
      _comic,
      world: World(mode)..comics.archiveFailure = ViewerFailure.unreadable,
    ),
    expects: [_en.viewerUnreadable],
  ),
  Screen(
    'image',
    open: (tester, mode) async {
      final world = World(mode);
      return _opened(
        tester,
        mode,
        world.files.firstWhere((file) => file.name == 'Beach.png'),
        world: world,
      );
    },
    expects: const ['Beach.png', InteractiveViewer],
  ),
  Screen(
    'image-failed',
    open: (tester, mode) async {
      final world = World(mode);
      final beach = world.files.firstWhere((file) => file.name == 'Beach.png');
      world.absent.add(beach.path);
      return _opened(tester, mode, beach, world: world);
    },
    expects: [_en.viewerFileMissing],
  ),
  Screen(
    'document',
    open: (tester, mode) => _opened(tester, mode, _book),
    expects: [_en.viewerChapterOf(1, 3), 'launching bay'],
  ),
  Screen(
    'page',
    open: (tester, mode) => _opened(tester, mode, _page),
    expects: const ['hand reaches for exactly the book'],
  ),
  Screen(
    'video',
    open: (tester, mode) async {
      final world = await _opened(tester, mode, _video);
      world.videoPlayer.report(
        const PlaybackStatus(
          isPlaying: true,
          position: Duration(minutes: 41, seconds: 5),
          duration: Duration(hours: 2, minutes: 41),
        ),
      );
      await _settle(tester);
      return world;
    },
    expects: const [Slider, Icons.replay_10],
  ),
  Screen(
    'video-resume',
    open: (tester, mode) {
      final world = World(mode);
      unawaited(
        world.positions.record(
          PlaybackPosition(
            fileUuid: _video.uuid,
            position: const Duration(minutes: 41, seconds: 5),
            duration: const Duration(hours: 2, minutes: 41),
            updatedAt: _now.subtract(const Duration(days: 2)),
          ),
        ),
      );
      return _opened(tester, mode, _video, world: world);
    },
    expects: [_en.videoResume, _en.videoStartOver],
  ),
  Screen(
    'playing',
    open: (tester, mode) =>
        _shell(tester, mode, before: (world) => world.play()),
    expects: [_tracks.first.tags!.title!, 'Ana Lua · Cartas ao Vento'],
  ),
  Screen(
    'indexing-failed',
    open: (tester, mode) => _shell(
      tester,
      mode,
      before: (world) async {
        await world.startIndexing();
        world.index
          ..activeRunsOutcome = const ActiveRunsOutcome.read(runs: [])
          ..readOutcomes = [
            IndexRunOutcome.read(
              run: _runningRun.copyWith(
                status: IndexRunStatus.failed,
                error: 'The disk went away.',
              ),
            ),
          ];
        await world.read(activeRunsControllerProvider.notifier).refresh();
      },
    ),
    expects: [_en.activityFailed(_music.name)],
  ),
  Screen(
    'playing-and-indexing',
    open: (tester, mode) => _inMedia(
      tester,
      mode,
      before: (world) async {
        await world.play();
        await world.startIndexing();
      },
    ),
    expects: [
      _media.name,
      'Ana Lua · Cartas ao Vento',
      _en.activityProgress(8412, 12264),
    ],
    measure: _measureShell,
  ),
];

/// Pumps [screen] in the theme [mode], stored in the preferences as the
/// owner stores it.
Future<void> openScreen(
  WidgetTester tester,
  Screen screen,
  ThemeMode mode,
) async {
  final world = await screen.open(tester, mode);
  if (!screen.platformTheme && world.read(themeModeProvider) != mode) {
    throw StateError('The theme preference $mode did not apply.');
  }
}

/// The expectations of [screen] that the window does not show as it is
/// about to be drawn.
List<String> missingFromWindow(WidgetTester tester, Screen screen) {
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  return <String>[
    for (final expected in [
      ...screen.expects,
      ...?screen.expectsAt?.call(width),
    ])
      if (!_finder(
        expected,
      ).evaluate().any((element) => isInWindow(tester, element)))
        '$expected',
  ];
}

Finder _finder(Object expected) => switch (expected) {
  final String text => find.textContaining(text, findRichText: true),
  final IconData icon => find.byIcon(icon),
  final Type type => find.byType(type),
  final Finder finder => finder,
  _ => throw ArgumentError.value(
    expected,
    'expected',
    'a String, an IconData, a Type or a Finder',
  ),
};
