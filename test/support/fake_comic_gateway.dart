import 'package:alexandria_ui/features/viewers/domain/comic_gateway.dart';
import 'package:alexandria_ui/features/viewers/domain/file_viewer.dart';

import 'images.dart';

/// A [ComicGateway] that never reaches the core (Testing Specification §2.3).
class FakeComicGateway implements ComicGateway {
  /// Creates a gateway over an archive of [pageCount] pages.
  FakeComicGateway({this.pageCount = 3});

  /// How many pages the archive holds.
  int pageCount;

  /// Pages that will not decode (UC-23 AF-04).
  final Set<int> undecodable = {};

  /// What the whole archive answers, when it refuses (AF-01 … AF-03).
  ViewerFailure? archiveFailure;

  /// Every page asked for, in order.
  final List<int> requested = [];

  @override
  Future<ComicPageOutcome> readPage({
    required String uuid,
    required int page,
  }) async {
    requested.add(page);

    final failure = archiveFailure;
    if (failure != null) return ComicPageFailed(failure: failure);

    if (undecodable.contains(page)) {
      return const ComicPageFailed(failure: ViewerFailure.unreadable);
    }

    // A one-pixel PNG is enough: what is asserted is which page came back,
    // never what it looks like.
    return ComicPageRead(
      page: ComicPage(number: page, pageCount: pageCount, bytes: onePixelPng),
    );
  }
}
