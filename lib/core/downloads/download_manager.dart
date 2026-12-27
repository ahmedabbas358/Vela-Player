import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/legacy.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/network/domain/models/download_task.dart';

/// Real HTTP streaming download manager with live progress, speed calculation, and cancellation.
class DownloadManagerNotifier extends StateNotifier<List<DownloadTask>> {
  DownloadManagerNotifier() : super(const []);

  final Map<String, HttpClient> _activeClients = {};
  final Set<String> _cancelledIds = {};

  Future<DownloadTask?> startDownload({
    required String url,
    required String title,
    bool wifiOnly = false,
  }) async {
    final trimmedUrl = url.trim();
    if (trimmedUrl.isEmpty) return null;

    final docs = await getApplicationDocumentsDirectory();
    final dlDir = Directory('${docs.path}${Platform.pathSeparator}VelaDownloads');
    if (!await dlDir.exists()) {
      await dlDir.create(recursive: true);
    }

    final safeTitle = title
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .trim();
    final fileName = safeTitle.isEmpty
        ? 'vela_${DateTime.now().millisecondsSinceEpoch}.mp4'
        : safeTitle;
    final destPath = '${dlDir.path}${Platform.pathSeparator}$fileName';

    final id = 'dl_${DateTime.now().millisecondsSinceEpoch}';
    final initial = DownloadTask(
      id: id,
      title: fileName,
      remoteUrl: trimmedUrl,
      localDestinationPath: destPath,
      bytesDownloaded: 0,
      totalBytes: 0,
      speedKbps: 0,
      status: DownloadStatus.downloading,
      wifiOnly: wifiOnly,
      createdAt: DateTime.now(),
    );
    state = [initial, ...state];

    unawaited(_performDownload(id, trimmedUrl, destPath));
    return initial;
  }

  Future<void> _performDownload(String id, String url, String destPath) async {
    HttpClient? client;
    IOSink? sink;
    try {
      client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 15);
      _activeClients[id] = client;

      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'VelaPlayer/2.0');
      final res = await req.close();

      if (res.statusCode < 200 || res.statusCode >= 300) {
        _updateTask(id, status: DownloadStatus.failed, speedKbps: 0);
        return;
      }

      final totalBytes = res.contentLength > 0 ? res.contentLength : 0;
      final file = File(destPath);
      sink = file.openWrite();

      int received = 0;
      final sw = Stopwatch()..start();
      int lastReportedMs = 0;

      await for (final chunk in res) {
        if (_cancelledIds.contains(id)) {
          await sink.close();
          if (await file.exists()) await file.delete();
          _updateTask(id, status: DownloadStatus.canceled, speedKbps: 0);
          return;
        }
        sink.add(chunk);
        received += chunk.length;

        final elapsed = sw.elapsedMilliseconds;
        if (elapsed - lastReportedMs >= 200) {
          lastReportedMs = elapsed;
          final kbps = elapsed > 0 ? (received / 1024.0) / (elapsed / 1000.0) : 0.0;
          _updateTask(
            id,
            bytesDownloaded: received,
            totalBytes: totalBytes,
            speedKbps: kbps,
          );
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;
      _updateTask(
        id,
        bytesDownloaded: received,
        totalBytes: totalBytes > 0 ? totalBytes : received,
        speedKbps: 0,
        status: DownloadStatus.completed,
      );
    } catch (_) {
      _updateTask(
        id,
        status: _cancelledIds.contains(id)
            ? DownloadStatus.canceled
            : DownloadStatus.failed,
        speedKbps: 0,
      );
    } finally {
      await sink?.close();
      _activeClients.remove(id)?.close(force: true);
      _cancelledIds.remove(id);
    }
  }

  void cancelDownload(String id) {
    _cancelledIds.add(id);
    _activeClients[id]?.close(force: true);
    _updateTask(id, status: DownloadStatus.canceled, speedKbps: 0);
  }

  void removeTask(String id) {
    _cancelledIds.add(id);
    _activeClients.remove(id)?.close(force: true);
    state = state.where((t) => t.id != id).toList();
  }

  void _updateTask(
    String id, {
    int? bytesDownloaded,
    int? totalBytes,
    double? speedKbps,
    DownloadStatus? status,
  }) {
    state = [
      for (final t in state)
        if (t.id == id)
          t.copyWith(
            bytesDownloaded: bytesDownloaded ?? t.bytesDownloaded,
            totalBytes: totalBytes ?? t.totalBytes,
            speedKbps: speedKbps ?? t.speedKbps,
            status: status ?? t.status,
          )
        else
          t,
    ];
  }
}

final downloadManagerProvider =
    StateNotifierProvider<DownloadManagerNotifier, List<DownloadTask>>(
  (ref) => DownloadManagerNotifier(),
);
