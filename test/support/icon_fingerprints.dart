/// Alexandria's icon set, pinned by length and fingerprint, so a test that
/// needs nothing outside this repository can tell Bifrost's mark from the
/// blue-and-amber icon `tools/make-icons.py` drew (or from any other file put
/// in its place). The fingerprint is 64-bit FNV-1a, written out below: it
/// tells files apart, it is no security check, and it needs no package.
///
/// The files come from the design system: Bifrost renders them into
/// `logos/alexandria/dist/` and this repository keeps a byte-for-byte copy of
/// each ([iconSources] says which file goes where; the application does not
/// fetch them at build time). The table below was generated from that
/// `dist/`, not from the copies, at the Bifrost commit [iconSetCommit] names,
/// so the tests show each copy is still Bifrost's file. That commit is on an
/// unmerged Bifrost branch (`feature/alexandria`) and must survive until it
/// is merged.
///
/// When Bifrost renders the set again: copy the files of its
/// `logos/alexandria/dist/` here as [iconSources] maps them, then refresh the
/// table (between the markers below) with, from this repository's root and
/// with Bifrost's checkout beside it:
///
///     dart test/support/icon_fingerprints.dart --write [<dist>]
///     dart format test/support/icon_fingerprints.dart
///
/// (`dart`, not `dart run`, which would first run the build hooks of the
/// application's native dependencies.)
/// `<dist>` defaults to `../bifrost/logos/alexandria/dist`. Without `--write`
/// it prints the table instead of rewriting this file.
library;

import 'dart:io';

void main(List<String> arguments) {
  final paths = arguments.where((a) => !a.startsWith('--')).toList();
  final dist = paths.isEmpty ? '../bifrost/logos/alexandria/dist' : paths.first;
  final commit = Process.runSync('git', [
    '-C',
    dist,
    'log',
    '-1',
    '--format=%H',
    '--',
    '.',
  ]).stdout.toString().trim();

  final table = StringBuffer()
    ..writeln(
      '/// The Bifrost commit whose `logos/alexandria/dist/` the table was',
    )
    ..writeln('/// generated from.')
    ..writeln("const iconSetCommit = '$commit';")
    ..writeln()
    ..writeln(
      "/// Each file's path here to the length and fingerprint of Bifrost's.",
    )
    ..writeln('const iconFingerprints = <String, ({int length, String fnv})>{');
  for (final MapEntry(key: path, value: source) in iconSources.entries) {
    final bytes = File('$dist/$source').readAsBytesSync();
    table.writeln(
      "  '$path': (length: ${bytes.length}, fnv: '${fingerprint(bytes)}'),",
    );
  }
  table.writeln('};');

  if (!arguments.contains('--write')) {
    stdout.write(table);
    return;
  }
  final file = File('test/support/icon_fingerprints.dart');
  final source = file.readAsStringSync();
  const begin = '// BEGIN TABLE\n';
  const end = '// END TABLE';
  final start = source.lastIndexOf(begin);
  final stop = source.lastIndexOf(end);
  file.writeAsStringSync(
    '${source.substring(0, start + begin.length)}$table'
    '${source.substring(stop)}',
  );
}

/// Where the Windows icon lives.
const windowsIcon = 'windows/runner/resources/app_icon.ico';

/// Where the Linux packages' icon lives.
const linuxIcon = 'packaging/linux/io.github.artur_rios.Alexandria.png';

/// Where the MSIX packager's square master lives.
const msixLogo = 'packaging/windows/app_icon.png';

/// Every file of the set: its path in this repository to its path in
/// Bifrost's `logos/alexandria/dist/`.
const iconSources = <String, String>{
  windowsIcon: 'windows/app_icon.ico',
  linuxIcon: 'linux/icon-512.png',
  msixLogo: 'windows/msix-logo.png',
  'assets/brand/mark.png': 'flutter/mark.png',
  'assets/brand/2.0x/mark.png': 'flutter/2.0x/mark.png',
  'assets/brand/3.0x/mark.png': 'flutter/3.0x/mark.png',
};

/// 64-bit FNV-1a of [bytes], as 16 hex digits.
String fingerprint(List<int> bytes) {
  var hash = 0xcbf29ce484222325;
  for (final byte in bytes) {
    hash = (hash ^ byte) * 0x100000001b3;
  }
  String half(int value) =>
      (value & 0xffffffff).toRadixString(16).padLeft(8, '0');
  return '${half(hash >>> 32)}${half(hash)}';
}

/// The width and height a PNG's header (IHDR) declares.
(int, int) pngSize(List<int> bytes) {
  int word(int at) =>
      bytes[at] << 24 |
      bytes[at + 1] << 16 |
      bytes[at + 2] << 8 |
      bytes[at + 3];
  return (word(16), word(20));
}

/// The fingerprints of the three files `tools/make-icons.py` drew, the blue
/// plate with the off-white A: none may remain in the application.
const makeIconsOutputs = {
  // windows/runner/resources/app_icon.ico
  'd333bfbccc042b37',
  // packaging/linux/io.github.artur_rios.Alexandria.png
  '706e6aec8628a002',
  // packaging/windows/app_icon.png
  'fb187388a17f66db',
};

// BEGIN TABLE
/// The Bifrost commit whose `logos/alexandria/dist/` the table was
/// generated from.
const iconSetCommit = 'b19174450eca509b72e32c85adb8f45854dc27c6';

/// Each file's path here to the length and fingerprint of Bifrost's.
const iconFingerprints = <String, ({int length, String fnv})>{
  'windows/runner/resources/app_icon.ico': (
    length: 48063,
    fnv: '3d53e34c4ae731b1',
  ),
  'packaging/linux/io.github.artur_rios.Alexandria.png': (
    length: 10387,
    fnv: '66dffaea2ff75e22',
  ),
  'packaging/windows/app_icon.png': (length: 37669, fnv: '7a18a804272ce87d'),
  'assets/brand/mark.png': (length: 768, fnv: '1c557e578cb36ca2'),
  'assets/brand/2.0x/mark.png': (length: 1300, fnv: '1cb11c4499144132'),
  'assets/brand/3.0x/mark.png': (length: 1835, fnv: 'ee34a8a8a3904e1d'),
};
// END TABLE
