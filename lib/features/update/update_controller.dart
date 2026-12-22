import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../dev/dev_dump.dart';
import 'update_checker.dart';
import 'update_installer.dart';

/// Kroky aktualizace (v testech nahrazené).
class UpdateService {
  const UpdateService({
    required this.currentVersion,
    required this.check,
    required this.download,
    required this.install,
  });

  final String currentVersion;
  final Future<UpdateInfo?> Function() check;
  final Future<File> Function(UpdateInfo, void Function(double)) download;
  final Future<void> Function(File) install;
}

final updateServiceProvider = Provider<UpdateService>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 60),
    ),
  );
  ref.onDispose(dio.close);
  return UpdateService(
    currentVersion: appVersion,
    check: () => checkForUpdate(
      currentVersion: appVersion,
      android: Platform.isAndroid,
      dio: dio,
    ),
    download: (u, onProgress) async => downloadUpdate(
      u,
      dir: Directory('${(await getTemporaryDirectory()).path}/edoo-updates'),
      dio: dio,
      onProgress: onProgress,
    ),
    install: installUpdate,
  );
});

enum UpdatePhase { idle, available, downloading, failed }

class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.info,
    this.progress = 0,
  });

  final UpdatePhase phase;
  final UpdateInfo? info;
  final double progress;
}

class UpdateNotifier extends Notifier<UpdateState> {
  DateTime? _lastCheck;

  UpdateService get _service => ref.read(updateServiceProvider);

  @override
  UpdateState build() => const UpdateState();

  /// Automatická kontrola nejvýš jednou denně; chyby jen do logu.
  Future<void> checkIfDue() async {
    if (_service.currentVersion.isEmpty) return;
    final last = _lastCheck;
    final now = DateTime.now();
    if (last != null && now.difference(last) < const Duration(days: 1)) return;
    _lastCheck = now;
    try {
      await check();
    } catch (e) {
      devLog('update: kontrola selhala $e');
      _lastCheck = null; // zkusí se při příštím návratu do aplikace
    }
  }

  /// Vrací true, když je k dispozici nová verze.
  Future<bool> check() async {
    if (state.phase == UpdatePhase.downloading) return true;
    final info = await _service.check();
    if (info != null && state.phase != UpdatePhase.downloading) {
      state = UpdateState(phase: UpdatePhase.available, info: info);
    }
    return info != null;
  }

  void dismiss() => state = const UpdateState();

  Future<void> start() async {
    final info = state.info;
    if (info == null || state.phase == UpdatePhase.downloading) return;
    state = UpdateState(phase: UpdatePhase.downloading, info: info);
    try {
      var shown = 0;
      final f = await _service.download(info, (p) {
        final percent = (p * 100).floor();
        if (percent == shown) return;
        shown = percent;
        state = UpdateState(
          phase: UpdatePhase.downloading,
          info: info,
          progress: p,
        );
      });
      await _service.install(f);
      // Android: uživatel mohl instalaci zrušit → nabídka zůstane.
      state = UpdateState(phase: UpdatePhase.available, info: info);
    } catch (e) {
      devLog('update: $e');
      state = UpdateState(phase: UpdatePhase.failed, info: info);
    }
  }
}

final updateProvider = NotifierProvider<UpdateNotifier, UpdateState>(
  UpdateNotifier.new,
);
