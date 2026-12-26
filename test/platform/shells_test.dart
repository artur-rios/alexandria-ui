/// The platform packaging: the Windows runner's icon, the Linux packages' icon
/// and the MSIX logo, with the icon set Bifrost renders for Alexandria. Only
/// some of those builds run on a pull request, so these tests read the files
/// and keep what the others would show true.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../support/icon_fingerprints.dart';

/// The text of [path].
String _read(String path) => File(path).readAsStringSync();

/// The widths of the frames an `.ico` holds, in the order it lists them (a
/// width byte of 0 is 256).
List<int> _icoFrames(List<int> bytes) {
  final data = ByteData.sublistView(Uint8List.fromList(bytes));
  expect(data.getUint16(0, Endian.little), 0, reason: 'reserved');
  expect(data.getUint16(2, Endian.little), 1, reason: 'type: icon');
  final count = data.getUint16(4, Endian.little);
  return [
    for (var i = 0; i < count; i++)
      data.getUint8(6 + i * 16) == 0 ? 256 : data.getUint8(6 + i * 16),
  ];
}

/// The directories, relative to the repository's root and written with `/`,
/// that the generator's scan leaves out: what a build, a tool or a checkout
/// writes (none of it is committed), this plan's own scratch and plan, which
/// name the generator to remove it, and the tests, which name it to check
/// it is gone.
const _skippedPaths = {
  '.git',
  '.superpowers',
  '.worktrees',
  '.idea',
  '.pub',
  '.pub-cache',
  '.dev',
  'core',
  'coverage',
  'dist',
  'stage',
  'thumbnails',
  'docs/superpowers/plans',
  'test',
  'linux/flutter/ephemeral',
  'windows/flutter/ephemeral',
  'packaging/linux/bundle',
  'third_party/webview_cef/third/cef',
  'third_party/webview_cef/macos/third/cef',
};

/// The directory names skipped wherever they are: what a package's own tool
/// or build writes beside it.
const _skippedNames = {'.dart_tool', 'build', 'failures'};

/// The file endings skipped: the logs and the core's built library, which the
/// repository ignores.
const _skippedEndings = ['.log', '.so', '.dll'];

/// Every file of the repository the scan reads, relative to its root and
/// written with `/` on every platform (Windows lists with `\`), less the
/// directories and files above.
List<String> _repositoryFiles() {
  final files = <String>[];
  void walk(Directory directory) {
    for (final entity in directory.listSync(followLinks: false)) {
      var path = entity.path.replaceAll(r'\', '/');
      if (path.startsWith('./')) path = path.substring(2);
      final name = path.split('/').last;
      if (entity is Directory) {
        if (_skippedPaths.contains(path) || _skippedNames.contains(name)) {
          continue;
        }
        walk(entity);
      } else if (entity is File &&
          !_skippedEndings.any((ending) => name.endsWith(ending))) {
        files.add(path);
      }
    }
  }

  walk(Directory('.'));
  return files..sort();
}

void main() {
  group('The icon set', () {
    test('GivenTheIconSetCopiedFromBifrost_WhenEachFileIsRead'
        '_ThenItsLengthAndFingerprintAreBifrosts', () {
      expect(iconFingerprints.keys.toSet(), iconSources.keys.toSet());
      for (final MapEntry(key: path, value: pinned)
          in iconFingerprints.entries) {
        expect(File(path).existsSync(), isTrue, reason: path);
        final bytes = File(path).readAsBytesSync();
        expect(bytes.length, pinned.length, reason: path);
        expect(fingerprint(bytes), pinned.fnv, reason: path);
      }
    });

    test('GivenTheDesignSystemCheckedOutBesideThisRepository'
        '_WhenEachIconFileIsComparedWithItsSource_ThenTheBytesAreEqual', () {
      final dist = Directory('../bifrost/logos/alexandria/dist');
      if (!dist.existsSync()) {
        // Said, not passed in silence: this compared nothing. The pinned
        // fingerprints above are the guarantee wherever Bifrost is absent,
        // as on CI.
        markTestSkipped(
          'No Bifrost icon set at ${dist.path}: the icons were checked by '
          'their pinned fingerprints only',
        );
        return;
      }

      for (final MapEntry(key: path, value: source) in iconSources.entries) {
        final original = File('${dist.path}/$source');
        expect(original.existsSync(), isTrue, reason: source);
        expect(File(path).readAsBytesSync(), original.readAsBytesSync());
      }
    });

    test('GivenTheFilesToolsMakeIconsPyDrew_WhenTheShellsAreRead'
        '_ThenNoneOfThemRemains', () {
      for (final path in [windowsIcon, linuxIcon, msixLogo]) {
        expect(
          makeIconsOutputs,
          isNot(contains(fingerprint(File(path).readAsBytesSync()))),
          reason: path,
        );
      }
    });

    test('GivenTheWindowsIcon_WhenItsFramesAreListed'
        '_ThenThereAreExactlyTheEightBifrostRenders', () {
      expect(_icoFrames(File(windowsIcon).readAsBytesSync()), [
        16,
        20,
        24,
        32,
        40,
        48,
        64,
        256,
      ]);
    });

    test('GivenTheLinuxIconAndTheMsixLogo_WhenTheirHeadersAreRead'
        '_ThenTheIconIs512PxSquareAndTheLogo1240', () {
      expect(pngSize(File(linuxIcon).readAsBytesSync()), (512, 512));
      expect(pngSize(File(msixLogo).readAsBytesSync()), (1240, 1240));
    });
  });

  group('The generator', () {
    test('GivenTheRepository_WhenItsFilesAreSearched'
        '_ThenToolsMakeIconsPyIsGoneAndOnlyTheOldSpecNamesIt', () {
      expect(File('tools/make-icons.py').existsSync(), isFalse);

      final named = <String>[
        for (final path in _repositoryFiles())
          if (latin1
              .decode(File(path).readAsBytesSync())
              .contains('make-icons'))
            path,
      ];
      expect(named, [
        'docs/superpowers/specs/2026-08-21-tagged-release-publishing-design.md',
      ]);
    });
  });

  group('The shells', () {
    test('GivenTheLinuxPackagingAndTheReleaseBuild_WhenTheyAreRead'
        '_ThenTheyStillNameTheOneFiveHundredAndTwelvePxIcon', () {
      const icon = 'io.github.artur_rios.Alexandria.png';

      expect(
        _read('linux/packaging/deb/make_config.yaml'),
        contains(linuxIcon),
      );
      expect(
        _read('packaging/linux/io.github.artur_rios.Alexandria.yaml'),
        allOf(
          contains('install -Dm644 $icon'),
          contains('hicolor/512x512/apps/$icon'),
          contains('path: $icon'),
        ),
      );
      expect(
        _read('packaging/linux/build-appimage.sh'),
        allOf(
          contains(r'"$PAYLOAD/${APP_ID}.png"'),
          contains('hicolor/512x512/apps'),
        ),
      );
      expect(
        _read('packaging/linux/build-flatpak.sh'),
        contains(r'"$HERE/${APP_ID}.png"'),
      );
      expect(
        _read('packaging/linux/install.sh'),
        allOf(
          contains(r'"$prefix/${APP_ID}.png"'),
          contains('hicolor/512x512/apps'),
        ),
      );
      expect(_read('ci/release-build.sh'), contains('cp $linuxIcon stage/'));
    });

    test('GivenTheWindowsRunnerInstallerAndPubspec_WhenTheyAreRead'
        '_ThenTheyStillNameTheIcoAndTheMsixLogo', () {
      expect(
        _read('windows/runner/Runner.rc'),
        contains(r'ICON                    "resources\\app_icon.ico"'),
      );
      expect(
        _read('packaging/windows/installer.iss'),
        contains(r'SetupIconFile=..\..\windows\runner\resources\app_icon.ico'),
      );
      expect(_read('pubspec.yaml'), contains('logo_path: $msixLogo'));
    });
  });

  group('The in-app mark', () {
    test('GivenThePubspec_WhenItIsRead'
        '_ThenItDeclaresTheMarkWhose2xAnd3xVariantsSitBesideIt', () {
      expect(
        _read('pubspec.yaml'),
        contains('  assets:\n    - assets/brand/mark.png\n'),
      );
      for (final (path, side) in [
        ('assets/brand/mark.png', 32),
        ('assets/brand/2.0x/mark.png', 64),
        ('assets/brand/3.0x/mark.png', 96),
      ]) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: path);
        expect(pngSize(file.readAsBytesSync()), (side, side), reason: path);
      }
    });
  });
}
