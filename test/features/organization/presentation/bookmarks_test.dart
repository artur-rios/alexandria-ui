import 'package:alexandria_ui/core/bindings/alexandria_bindings.dart';
import 'package:alexandria_ui/core/di/providers.dart';
import 'package:alexandria_ui/core/failures/core_status.dart';
import 'package:alexandria_ui/core/failures/failure.dart';
import 'package:alexandria_ui/core/l10n/generated/app_localizations.dart';
import 'package:alexandria_ui/core/theme/breakpoints.dart';
import 'package:alexandria_ui/features/catalog/presentation/file_tiles.dart';
import 'package:alexandria_ui/features/organization/domain/bookmark.dart';
import 'package:alexandria_ui/features/organization/domain/bookmark_gateway.dart';
import 'package:alexandria_ui/features/organization/presentation/bookmarks_view.dart';
import 'package:alexandria_ui/features/shell/domain/shell_destination.dart';
import 'package:alexandria_ui/features/shell/presentation/async_state_view.dart';
import 'package:alexandria_ui/features/shell/presentation/icon_beside_text.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_empty_view.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_menu_bar.dart';
import 'package:alexandria_ui/features/shell/presentation/shell_screen.dart';
import 'package:bifrost_ui/bifrost_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart';

import '../../../support/busy_shell.dart';
import '../../../support/fake_bookmarks.dart';
import '../../../support/keyboard.dart';
import '../../../support/shell_harness.dart';

/// Managing bookmarks (UC-28, FR-OG-08 … FR-OG-12).
void main() {
  const article = Bookmark(
    uuid: 'bm-1',
    url: 'https://example.com/article',
    title: 'An article',
  );

  /// Signs in and opens the bookmarks area.
  Future<
    ({
      ProviderContainer container,
      FakeBookmarkGateway gateway,
      FakeBrowserLauncher browser,
    })
  >
  openBookmarks(
    WidgetTester tester, {
    List<Bookmark> bookmarks = const [article],
    BookmarkListing? listing,
    List<BookmarkWrite> writeOutcomes = const [],
    bool browserOpens = true,
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    final gateway = FakeBookmarkGateway(bookmarks: bookmarks)
      ..listing = listing
      ..writeOutcomes.addAll(writeOutcomes);
    final browser = FakeBrowserLauncher(opens: browserOpens);

    final container = await tester.pumpShell(
      locale: locale,
      themeMode: themeMode,
      surfaceSize: const Size(1440, 1000),
      extraOverrides: <Override>[
        bookmarkGatewayProvider.overrideWithValue(gateway),
        browserLauncherProvider.overrideWithValue(browser),
      ],
    );

    await tester.goTo(const BookmarksDestination());

    return (container: container, gateway: gateway, browser: browser);
  }

  AppLocalizations messages(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ShellScreen)));

  /// Fills the open form.
  Future<void> fill(WidgetTester tester, {String? title, String? url}) async {
    if (title != null) {
      await tester.enterText(
        find.ancestor(
          of: find.text(messages(tester).bookmarkTitleLabel),
          matching: find.byType(TextField),
        ),
        title,
      );
    }
    if (url != null) {
      await tester.enterText(
        find.ancestor(
          of: find.text(messages(tester).bookmarkUrlLabel),
          matching: find.byType(TextField),
        ),
        url,
      );
    }
    await tester.pump();
  }

  Future<void> openForm(WidgetTester tester) async {
    await tester.tap(find.text(messages(tester).bookmarkAdd));
    await tester.pumpAndSettle();
  }

  /// The form's own fields. Scoped, because the shell above it carries the
  /// catalog search.
  final formFields = find.descendant(
    of: find.byType(BookmarksView),
    matching: find.byType(TextField),
  );

  Future<void> submit(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(FilledButton, label));
    await tester.pumpAndSettle();
  }

  testWidgets('GivenTheTitleField_WhenReturnIsPressed_ThenTheBookmarkIsSaved', (
    tester,
  ) async {
    // FR-UX-11: Return submits from any field, not only from the last one
    // — the address field always did, and the title beside it did not.
    final opened = await openBookmarks(tester);
    await openForm(tester);
    await fill(tester, title: 'Flutter', url: 'https://flutter.dev');

    await tester.pressReturnIn(formFields.first);

    expect(opened.gateway.writes, hasLength(1));
    expect(opened.gateway.writes.single.title, 'Flutter');
  });

  group('the main flow', () {
    // Steps 1 and 2.
    testWidgets('GivenBookmarks_WhenTheAreaIsOpened_ThenTheyAreListed', (
      tester,
    ) async {
      final opened = await openBookmarks(tester);

      expect(find.text('An article'), findsOneWidget);
      expect(find.text('https://example.com/article'), findsOneWidget);
      // FR-OG-10: unfiltered, which is what the area opens on.
      expect(opened.gateway.filters, [null]);
    });

    testWidgets('GivenNoBookmarks_WhenTheAreaIsOpened_ThenItSaysSo', (
      tester,
    ) async {
      await openBookmarks(tester, bookmarks: const []);

      expect(find.text(messages(tester).bookmarksNone), findsOneWidget);
    });

    // Steps 3 and 4.
    testWidgets('GivenTheForm_WhenABookmarkIsCreated_ThenItGoesToTheCore', (
      tester,
    ) async {
      final opened = await openBookmarks(tester, bookmarks: const []);

      await openForm(tester);
      await fill(tester, title: 'Solaris', url: 'https://example.com/solaris');
      await submit(tester, messages(tester).bookmarkCreate);

      expect(opened.gateway.writes, hasLength(1));
      expect(opened.gateway.writes.single.uuid, isNull);
      expect(opened.gateway.writes.single.title, 'Solaris');
      expect(opened.gateway.writes.single.url, 'https://example.com/solaris');
    });

    testWidgets('GivenACreatedBookmark_WhenItIsStored_ThenTheListingShowsIt', (
      tester,
    ) async {
      await openBookmarks(tester, bookmarks: const []);

      await openForm(tester);
      await fill(tester, title: 'Solaris', url: 'https://example.com/solaris');
      await submit(tester, messages(tester).bookmarkCreate);

      expect(find.text('Solaris'), findsOneWidget);
      expect(formFields, findsNothing);
    });

    // Step 5.
    testWidgets('GivenABookmark_WhenItIsEdited_ThenTheChangeGoesToTheCore', (
      tester,
    ) async {
      final opened = await openBookmarks(tester);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await fill(tester, title: 'A better title');
      await submit(tester, messages(tester).bookmarkSave);

      expect(opened.gateway.writes.single.uuid, 'bm-1');
      expect(opened.gateway.writes.single.title, 'A better title');
    });

    testWidgets('GivenTheEditForm_WhenItOpens_ThenItHoldsTheCurrentValues', (
      tester,
    ) async {
      await openBookmarks(tester);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      expect(find.text('An article'), findsWidgets);
      expect(find.text('https://example.com/article'), findsWidgets);
    });

    // A bookmark already filed keeps its collection through an update, since
    // this application cannot offer one to change it to.
    testWidgets('GivenAFiledBookmark_WhenItIsEdited_ThenItStaysFiled', (
      tester,
    ) async {
      final opened = await openBookmarks(
        tester,
        bookmarks: const [
          Bookmark(
            uuid: 'bm-2',
            url: 'https://example.com/filed',
            title: 'Filed',
            collectionUuid: 'collection-1',
          ),
        ],
      );

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await fill(tester, title: 'Still filed');
      await submit(tester, messages(tester).bookmarkSave);

      expect(opened.gateway.writes.single.collection, 'collection-1');
    });

    // Step 6.
    testWidgets('GivenABookmark_WhenItIsOpened_ThenTheBrowserGetsTheUrl', (
      tester,
    ) async {
      final opened = await openBookmarks(tester);

      await tester.tap(find.text('An article'));
      await tester.pumpAndSettle();

      expect(opened.browser.opened, ['https://example.com/article']);
    });
  });

  // AF-01: the URL does not parse, or the title is blank.
  group('a bookmark the form refuses', () {
    testWidgets('GivenABlankTitle_WhenSubmitted_ThenTheCoreIsNotCalled', (
      tester,
    ) async {
      final opened = await openBookmarks(tester, bookmarks: const []);

      await openForm(tester);
      await fill(tester, url: 'https://example.com');
      await submit(tester, messages(tester).bookmarkCreate);

      expect(opened.gateway.writes, isEmpty);
      expect(find.text(messages(tester).bookmarkFieldEmpty), findsOneWidget);
    });

    testWidgets('GivenAnAddressThatIsNotOne_WhenSubmitted_ThenItIsMarked', (
      tester,
    ) async {
      final opened = await openBookmarks(tester, bookmarks: const []);

      await openForm(tester);
      await fill(tester, title: 'Something', url: 'not an address');
      await submit(tester, messages(tester).bookmarkCreate);

      expect(opened.gateway.writes, isEmpty);
      expect(find.text(messages(tester).bookmarkUrlUnopenable), findsOneWidget);
    });

    testWidgets('GivenAMarkedField_WhenItIsEditedAgain_ThenTheMarkIsDropped', (
      tester,
    ) async {
      await openBookmarks(tester, bookmarks: const []);

      await openForm(tester);
      await fill(tester, title: 'Something', url: 'not an address');
      await submit(tester, messages(tester).bookmarkCreate);
      await fill(tester, url: 'https://example.com');

      expect(find.text(messages(tester).bookmarkUrlUnopenable), findsNothing);
    });
  });

  // AF-02: the core rejects the bookmark.
  group('a bookmark the core refuses', () {
    const rejection = BookmarkWrite.failed(
      failure: Failure.invalidInput(
        family: CoreStatusFamily.bookmark,
        code: BOOKMARK_ERR_INVALID_INPUT,
      ),
    );

    testWidgets('GivenTheCoreRefuses_WhenItAnswers_ThenTheFormStaysOpen', (
      tester,
    ) async {
      await openBookmarks(
        tester,
        bookmarks: const [],
        writeOutcomes: const [rejection],
      );

      await openForm(tester);
      await fill(tester, title: 'Solaris', url: 'https://example.com/solaris');
      await submit(tester, messages(tester).bookmarkCreate);

      expect(formFields, findsWidgets);
      expect(find.text('Solaris'), findsWidgets);
    });

    testWidgets('GivenTheCoreRefusesOnce_WhenTheOwnerRetries_ThenItIsSent', (
      tester,
    ) async {
      final opened = await openBookmarks(
        tester,
        bookmarks: const [],
        writeOutcomes: const [rejection],
      );

      await openForm(tester);
      await fill(tester, title: 'Solaris', url: 'https://example.com/solaris');
      await submit(tester, messages(tester).bookmarkCreate);
      await submit(tester, messages(tester).bookmarkCreate);

      expect(opened.gateway.writes, hasLength(2));
      expect(formFields, findsNothing);
    });
  });

  // AF-04: no default browser can be launched.
  group('a browser that will not open', () {
    testWidgets('GivenNoBrowser_WhenABookmarkIsOpened_ThenTheOwnerIsTold', (
      tester,
    ) async {
      await openBookmarks(tester, browserOpens: false);

      await tester.tap(find.text('An article'));
      await tester.pumpAndSettle();

      expect(find.text(messages(tester).bookmarkNoBrowser), findsOneWidget);
    });

    // The only useful thing left: the owner takes the address elsewhere.
    testWidgets(
      'GivenNoBrowser_WhenTheOwnerCopies_ThenTheUrlIsOnTheClipboard',
      (tester) async {
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied =
                  (call.arguments as Map<Object?, Object?>)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        await openBookmarks(tester, browserOpens: false);

        await tester.tap(find.text('An article'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(messages(tester).bookmarkCopyUrl));
        await tester.pumpAndSettle();

        expect(copied, 'https://example.com/article');
      },
    );
  });

  group('drawn from Bifrost', () {
    /// Bookmarks with titles and addresses from short to long.
    List<Bookmark> mixed(int count) => [
      for (var i = 0; i < count; i++)
        Bookmark(
          uuid: 'bm-$i',
          title: i.isEven
              ? 'Bookmark ${i.toString().padLeft(2, '0')}'
              : 'A bookmark whose title is long enough to be cut at the end '
                    'of its row, number ${i.toString().padLeft(2, '0')}',
          url: i.isEven
              ? 'https://example.org/$i'
              : 'https://example.org/a-very-long-address/that/goes/on/and/on/'
                    'past/the/edge/of/any/row/$i',
        ),
    ];

    /// Opens the bookmarks area in a window of [size], text at [scale].
    Future<ProviderContainer> open(
      WidgetTester tester, {
      List<Bookmark> bookmarks = const [article],
      Size size = const Size(1440, 1000),
      double scale = 1,
      List<BookmarkWrite> writeOutcomes = const [],
      List<Override> extraOverrides = const [],
    }) async {
      if (scale != 1) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      final container = await tester.pumpShell(
        surfaceSize: size,
        extraOverrides: <Override>[
          bookmarkGatewayProvider.overrideWithValue(
            FakeBookmarkGateway(bookmarks: bookmarks)
              ..writeOutcomes.addAll(writeOutcomes),
          ),
          browserLauncherProvider.overrideWithValue(
            FakeBrowserLauncher(opens: true),
          ),
          ...extraOverrides,
        ],
      );
      await tester.goTo(const BookmarksDestination());

      return container;
    }

    Finder inBookmarks(Finder finder) =>
        find.descendant(of: find.byType(BookmarksView), matching: finder);

    Finder pagePanel() => find
        .ancestor(
          of: find.byType(ShellContentArea),
          matching: find.byType(BifrostPanel),
        )
        .first;

    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'GivenBookmarksWithLongAndShortTitles_WhenListed_ThenEveryRowHasOneHeight'
        ' (text at ${scale}x)',
        (tester) async {
          await open(
            tester,
            bookmarks: mixed(2),
            size: Breakpoint.minimumWindowSize,
            scale: scale,
          );

          final rows = inBookmarks(find.byType(ListTile));
          expect(rows, findsNWidgets(2));
          final heights = {
            for (var i = 0; i < 2; i++) tester.getSize(rows.at(i)).height,
          };
          expect(heights, hasLength(1));
          final row = heights.single;
          expect(row, greaterThanOrEqualTo(BifrostSizes.row));
          expect(
            row,
            FileRow.heightIn(tester.element(rows.first), detailed: false),
            reason: "a bookmark's row is as high as a file's",
          );
          if (scale > 1) expect(row, greaterThan(BifrostSizes.row));
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('GivenNoBookmarks_WhenDrawn_ThenItIsTheOneSentenceEmptyView', (
      tester,
    ) async {
      await open(tester, bookmarks: const []);

      final view = inBookmarks(find.byType(ShellEmptyView));
      expect(view, findsOneWidget);
      final drawn = tester.widget<ShellEmptyView>(view);
      expect(drawn.message, messages(tester).bookmarksNone);
      expect(drawn.icon, isNull, reason: 'it has none today');
      expect(drawn.action, isNull);
      expect(
        find.ancestor(of: view, matching: find.byType(ShellStateScroll)),
        findsOneWidget,
      );
      expect(find.byType(BifrostEmptyState), findsNothing);
    });

    testWidgets(
      'GivenNoBrowser_WhenABookmarkIsOpened_ThenTheToastCarriesTheCopyAction',
      (tester) async {
        await openBookmarks(tester, browserOpens: false);
        final l10n = messages(tester);

        await tester.tap(find.text('An article'));
        await tester.pumpAndSettle();

        final toast = find.byType(SnackBar);
        expect(toast, findsOneWidget);
        expect(
          find.descendant(
            of: toast,
            matching: find.text(l10n.bookmarkNoBrowser),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: toast,
            matching: find.widgetWithText(SnackBarAction, l10n.bookmarkCopyUrl),
          ),
          findsOneWidget,
        );
        final drawn = find
            .descendant(of: toast, matching: find.byType(Material))
            .first;
        expect(
          tester.getSize(drawn).width,
          lessThanOrEqualTo(BifrostSizes.dialogMax),
          reason: "Bifrost's toast, not a bar across the window",
        );
      },
    );

    testWidgets(
      'GivenTheForm_WhenOpened_ThenItsTwoFieldsAndActionsAreOnACard',
      (tester) async {
        await open(tester);
        await openForm(tester);
        final l10n = messages(tester);

        final card = inBookmarks(find.byType(Card));
        expect(card, findsOneWidget);
        for (final part in [
          find.widgetWithText(TextField, l10n.bookmarkTitleLabel),
          find.widgetWithText(TextField, l10n.bookmarkUrlLabel),
          find.widgetWithText(TextButton, l10n.cancel),
          find.widgetWithText(FilledButton, l10n.bookmarkCreate),
        ]) {
          expect(find.descendant(of: card, matching: part), findsOneWidget);
        }
      },
    );

    testWidgets(
      'GivenTheCoreRefuses_WhenItAnswers_ThenItsReasonIsAFailuresLineOnTheCard',
      (tester) async {
        await open(
          tester,
          bookmarks: const [],
          writeOutcomes: const [
            BookmarkWrite.failed(
              failure: Failure.invalidInput(
                family: CoreStatusFamily.bookmark,
                code: BOOKMARK_ERR_INVALID_INPUT,
              ),
            ),
          ],
        );
        await openForm(tester);
        await fill(
          tester,
          title: 'Solaris',
          url: 'https://example.com/solaris',
        );
        await submit(tester, messages(tester).bookmarkCreate);

        final line = find.descendant(
          of: inBookmarks(find.byType(Card)),
          matching: find.byType(IconBesideText),
        );
        expect(line, findsOneWidget);
        final drawn = tester.widget<IconBesideText>(line);
        expect(drawn.icon, Icons.error_outline);
        expect(drawn.colour, isNull, reason: "a failure's line");
      },
    );

    for (final (tier, size) in [
      ('Icons', Breakpoint.minimumWindowSize),
      ('Labels', const Size(1280, 800)),
      ('Wide', const Size(1700, 1000)),
    ]) {
      testWidgets(
        'GivenThe${tier}Tier_WhenBookmarksAreDrawn_ThenTheirFirstLineStartsWhereTheBarsTitleDoes',
        (tester) async {
          await open(tester, size: size);
          final l10n = messages(tester);
          final title = tester.getTopLeft(
            find.descendant(
              of: find.byType(ShellMenuBar),
              matching: find.text(l10n.destinationBookmarks),
            ),
          );

          expect(
            tester
                .getTopLeft(
                  inBookmarks(
                    find.widgetWithText(FilledButton, l10n.bookmarkAdd),
                  ),
                )
                .dx,
            title.dx,
          );
          await openForm(tester);
          expect(
            tester.getTopLeft(inBookmarks(find.byType(Card))).dx,
            title.dx,
          );
        },
      );
    }

    testWidgets(
      'GivenBookmarksScrolledToTheirEnd_WhenDrawn_ThenTheLastRowEnds24PixelsAboveThePanelsEdge',
      (tester) async {
        await open(
          tester,
          bookmarks: mixed(20),
          size: Breakpoint.minimumWindowSize,
        );

        final list = tester.state<ScrollableState>(
          inBookmarks(find.byType(Scrollable)).last,
        );
        expect(list.position.maxScrollExtent, greaterThan(0));
        list.position.jumpTo(list.position.maxScrollExtent);
        await tester.pumpAndSettle();

        final last = find
            .ancestor(
              of: inBookmarks(find.textContaining('number 19')),
              matching: find.byType(ListTile),
            )
            .first;
        expect(
          tester.getRect(pagePanel()).bottom - tester.getRect(last).bottom,
          BifrostSpace.s24,
        );
      },
    );

    for (final (given, scale) in [('OneAndAHalfTimes', 1.5), ('Twice', 2.0)]) {
      for (final (state, bookmarks, form, busy) in [
        ('Listed', mixed(20), false, false),
        ('None', const <Bookmark>[], false, false),
        ('ListedWithTheFormOpen', mixed(20), true, false),
        ('ListedWithTheFormOpenAndTheFooterFull', mixed(20), true, true),
      ]) {
        testWidgets('GivenTheMinimumWindowWithTextAt${given}ItsSize'
            '_WhenBookmarks${state}AreDrawn_ThenNothingOverflows', (
          tester,
        ) async {
          final container = await open(
            tester,
            bookmarks: bookmarks,
            size: Breakpoint.minimumWindowSize,
            scale: scale,
            extraOverrides: busy ? busyShellOverrides() : const [],
          );
          if (busy) {
            // A run is polled: the container is disposed even when an
            // expectation below fails.
            addTearDown(container.dispose);
            await tester.playATrack(container);
            await tester.startARun(container);
          }
          if (form) await openForm(tester);

          expect(tester.takeException(), isNull);
          if (form) {
            // What does not fit is reached by scrolling: the form's
            // actions, and the list's first row under it.
            final create = inBookmarks(
              find.widgetWithText(
                FilledButton,
                messages(tester).bookmarkCreate,
              ),
            );
            await tester.ensureVisible(create);
            await tester.pumpAndSettle();
            expect(
              tester.getRect(create).bottom,
              lessThanOrEqualTo(tester.getRect(pagePanel()).bottom),
            );
            expect(inBookmarks(find.byType(ListTile)), findsWidgets);
            expect(tester.takeException(), isNull);
          }
        });
      }
    }

    for (final (given, busy) in [
      ('MusicPlayingAndARunGoing', true),
      ('NothingPlaying', false),
    ]) {
      testWidgets('GivenTheMinimumWindowWith$given'
          '_WhenTheFormIsOpened_ThenTheHeadShowsWholeOrShowsItsScrollbar', (
        tester,
      ) async {
        final container = await open(
          tester,
          bookmarks: mixed(20),
          size: Breakpoint.minimumWindowSize,
          extraOverrides: busy ? busyShellOverrides() : const [],
        );
        addTearDown(container.dispose);
        if (busy) {
          await tester.playATrack(container);
          await tester.startARun(container);
        }
        await openForm(tester);

        // The head's scroll view: the first in the page, above the list's.
        final head = inBookmarks(find.byType(Scrollable)).first;
        final position = tester.state<ScrollableState>(head).position;
        final scrollbar = find
            .ancestor(of: head, matching: find.byType(Scrollbar))
            .first;
        final box = tester.getSize(scrollbar);
        // The thumb: a bar at the box's end, as narrow as a scrollbar is
        // and as long as at least its minimum. Nothing else the head
        // draws is that shape there.
        final thumb = paints
          ..something((method, arguments) {
            final Rect? rect = switch (arguments.firstOrNull) {
              final RRect rrect => rrect.outerRect,
              final Rect rect => rect,
              _ => null,
            };
            return (method == #drawRRect || method == #drawRect) &&
                rect != null &&
                rect.width <= BifrostSpace.s16 &&
                rect.right >= box.width - BifrostSpace.s16 &&
                rect.height >= BifrostSpace.s16 &&
                rect.height < box.height;
          });
        final painted = tester.renderObject(
          find
              .descendant(of: scrollbar, matching: find.byType(CustomPaint))
              .first,
        );

        if (position.maxScrollExtent > 0) {
          expect(painted, thumb, reason: 'the fold is shown');
        } else {
          expect(painted, isNot(thumb), reason: 'nothing to show');
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('themes and languages', () {
    for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'GivenThe${themeMode == ThemeMode.light ? 'Light' : 'Dark'}Theme_WhenBookmarksOpen_ThenTheyRenderInThatBrightness',
        (tester) async {
          await openBookmarks(tester, themeMode: themeMode);

          expect(
            Theme.of(tester.element(find.byType(BookmarksView))).brightness,
            themeMode == ThemeMode.light ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    for (final locale in [const Locale('en'), const Locale('pt', 'BR')]) {
      testWidgets(
        'Given${locale.languageCode == 'en' ? 'English' : 'Portuguese'}_WhenBookmarksOpen_ThenNoStringRendersAsItsKey',
        (tester) async {
          await openBookmarks(tester, locale: locale, bookmarks: const []);

          await openForm(tester);
          await submit(tester, messages(tester).bookmarkCreate);

          expect(
            find.textContaining(RegExp('bookmark[A-Z]'), findRichText: true),
            findsNothing,
          );
        },
      );
    }
  });
}
