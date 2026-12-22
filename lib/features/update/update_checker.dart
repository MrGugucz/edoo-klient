import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

const _repo = 'MrGugucz/edoo-klient';
const _releasesApi = 'https://api.github.com/repos/$_repo/releases?per_page=20';
const _downloadPrefix = 'https://github.com/$_repo/releases/download/';

/// Verze z buildu na GitHubu (`--dart-define=APP_VERSION`); lokálně prázdná
/// a aktualizace se nekontrolují.
const appVersion = String.fromEnvironment('APP_VERSION');

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.fileName,
    required this.url,
    required this.size,
    required this.sha256,
  });

  final String version;
  final String fileName;
  final Uri url;
  final int size;
  final String sha256;
}

class UpdateException implements Exception {
  const UpdateException(this.message);
  final String message;
  @override
  String toString() => 'UpdateException: $message';
}

final _version = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?$');

/// Porovnání podle SemVer: 0.1.0-beta.4 < 0.1.0-beta.10 < 0.1.0.
/// Nečitelná verze → false (raději nic nenabízet).
bool isNewer(String remote, String current) {
  final r = _version.firstMatch(remote), c = _version.firstMatch(current);
  if (r == null || c == null) return false;
  for (var i = 1; i <= 3; i++) {
    final d = int.parse(r[i]!).compareTo(int.parse(c[i]!));
    if (d != 0) return d > 0;
  }
  final rp = r[4]?.split('.'), cp = c[4]?.split('.');
  if (rp == null || cp == null) return rp == null && cp != null;
  for (var i = 0; i < rp.length && i < cp.length; i++) {
    final rn = int.tryParse(rp[i]), cn = int.tryParse(cp[i]);
    final d = rn != null && cn != null
        ? rn.compareTo(cn)
        : rn != null
        ? -1 // číslo je v SemVer nižší než text
        : cn != null
        ? 1
        : rp[i].compareTo(cp[i]);
    if (d != 0) return d > 0;
  }
  return rp.length > cp.length;
}

/// Nejnovější vydání, které má soubor pro tento systém. Bety se nabízejí
/// jen tomu, kdo sám betu používá. Soubor musí být z našeho repozitáře
/// a mít otisk, jinak by se po stažení nedal ověřit.
UpdateInfo? pickUpdate(
  List<Object?> releases, {
  required String currentVersion,
  required bool android,
}) {
  final betas = currentVersion.contains('-');
  UpdateInfo? best;
  for (final r in releases.whereType<Map<Object?, Object?>>()) {
    final tag = r['tag_name'];
    if (tag is! String || r['draft'] == true) continue;
    if (r['prerelease'] == true && !betas) continue;
    if (!isNewer(tag, best?.version ?? currentVersion)) continue;
    for (final a
        in (r['assets'] as List? ?? const [])
            .whereType<Map<Object?, Object?>>()) {
      final name = a['name'], url = a['browser_download_url'];
      final digest = a['digest'], size = a['size'];
      if (name is! String || url is! String || digest is! String) continue;
      if (!name.endsWith(android ? '.apk' : '-setup.exe')) continue;
      if (name.contains('/') || name.contains(r'\')) continue;
      if (!url.startsWith(_downloadPrefix)) continue;
      if (!digest.startsWith('sha256:') || size is! int) continue;
      best = UpdateInfo(
        version: tag.replaceFirst(RegExp('^v'), ''),
        fileName: name,
        url: Uri.parse(url),
        size: size,
        sha256: digest.substring('sha256:'.length),
      );
      break;
    }
  }
  return best;
}

Future<UpdateInfo?> checkForUpdate({
  required String currentVersion,
  required bool android,
  required Dio dio,
}) async {
  final res = await dio.get<List<dynamic>>(
    _releasesApi,
    options: Options(headers: {'accept': 'application/vnd.github+json'}),
  );
  return pickUpdate(
    res.data ?? const [],
    currentVersion: currentVersion,
    android: android,
  );
}

Future<bool> _matches(File f, UpdateInfo u) async =>
    await f.exists() &&
    (await sha256.bind(f.openRead()).first).toString() == u.sha256;

/// Stáhne soubor do [dir] a ověří otisk. Už stažený a ověřený použije znovu.
Future<File> downloadUpdate(
  UpdateInfo u, {
  required Directory dir,
  required Dio dio,
  void Function(double progress)? onProgress,
}) async {
  final target = File('${dir.path}/${u.fileName}');
  if (await _matches(target, u)) return target;
  // Složka slouží jen aktualizacím – starší verze už nejsou potřeba.
  if (await dir.exists()) await dir.delete(recursive: true);
  await dir.create(recursive: true);
  final part = File('${target.path}.part');
  await dio.downloadUri(
    u.url,
    part.path,
    onReceiveProgress: (n, _) => onProgress?.call((n / u.size).clamp(0, 1)),
  );
  if (!await _matches(part, u)) {
    await part.delete();
    throw const UpdateException('Stažený soubor nesouhlasí s vydáním');
  }
  return part.rename(target.path);
}
