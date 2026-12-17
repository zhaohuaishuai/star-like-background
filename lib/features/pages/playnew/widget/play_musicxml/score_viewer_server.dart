import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 歌谱查看器本地服务
///
/// WebView 加载本地资源页面时来源为 file://（Origin: null），页面内 fetch 音源文件
/// 会被 WebView 安全策略和 OSS 跨域规则拦截。这里在 App 内启动 127.0.0.1 回环 HTTP
/// 服务承载查看器页面与音源文件，使页面与音源同源：
/// - 查看器 html/js 与随包音源直接从 Flutter assets 读取；
/// - 未随包分发的音源（如 YDP 钢琴）由 Dio 下载到应用支持目录缓存，下次直接读缓存；
/// - 不再依赖 OSS 放开 CORS，也不受 file:// 跨域限制。
class ScoreViewerServer {
  ScoreViewerServer._(this._server, this._cacheDir);

  /// 随包查看器资源路径前缀
  static const String _assetRoot = 'assets/score_viewer';

  /// 线上音源目录（Dio 原生下载不受浏览器跨域限制）
  static const String _ossBase = 'https://oss.top237.top/lib/score-viewer';

  /// 本地 HTTP 服务实例
  final HttpServer _server;

  /// 音源本地缓存目录
  final Directory _cacheDir;

  /// 正在进行的音源下载任务（按文件名去重，避免并发重复下载）
  final Map<String, Future<File?>> _downloads = {};

  /// 当前服务监听的端口
  int get port => _server.port;

  /// 查看器页面地址
  String get pageUrl => 'http://127.0.0.1:${_server.port}/index.html';

  /// 启动本地服务：绑定随机回环端口并创建音源缓存目录
  static Future<ScoreViewerServer> start() async {
    final supportDir = await getApplicationSupportDirectory();
    final cacheDir = Directory(p.join(supportDir.path, 'soundfonts'));
    await cacheDir.create(recursive: true);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final instance = ScoreViewerServer._(server, cacheDir);
    server.listen(instance._handleRequest, onError: (_) {});
    return instance;
  }

  /// 关闭本地服务（释放端口）
  Future<void> close() => _server.close(force: true);

  /// 处理单个 HTTP 请求：分发查看器资源与音源文件
  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        request.response.statusCode = HttpStatus.methodNotAllowed;
        await request.response.close();
        return;
      }
      final path = Uri.decodeComponent(request.uri.path);
      if (path == '/' || path == '/index.html') {
        final bytes = await _loadAsset('index.html');
        await _serveBytes(request, bytes, 'text/html; charset=utf-8');
      } else if (path == '/score_viewer.js') {
        final bytes = await _loadAsset('score_viewer.js');
        await _serveBytes(request, bytes, 'application/javascript; charset=utf-8');
      } else if (path.startsWith('/soundfonts/')) {
        await _serveSoundFont(request, path.substring('/soundfonts/'.length));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      }
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {
        // 连接已断开时忽略
      }
    }
  }

  /// 读取随包查看器资源
  Future<Uint8List> _loadAsset(String relativePath) async {
    final data = await rootBundle.load('$_assetRoot/$relativePath');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// 提供音源文件：本地缓存 → 随包资源 → Dio 下载并缓存
  Future<void> _serveSoundFont(HttpRequest request, String name) async {
    // 仅接受纯文件名，防止路径穿越
    if (name.isEmpty || name.contains('/') || name.contains('\\') || name.contains('..')) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }
    // 1. 命中本地缓存直接返回，后续播放不再发网络请求
    final cached = File(p.join(_cacheDir.path, name));
    if (await _isUsableFile(cached)) {
      await _serveFile(request, cached, 'application/octet-stream');
      return;
    }
    // 2. 使用随包音源（C5 钢琴 / GM 音源），无需联网
    try {
      final bundled = await _loadAsset('soundfonts/$name');
      await _serveBytes(request, bundled, 'application/octet-stream');
      return;
    } catch (_) {
      // 未随包分发（如 YDP 钢琴），继续走线上下载
    }
    // 3. 通过 Dio 下载并缓存到本地（原生请求不受 CORS 限制）
    final downloaded = await _downloadSoundFont(name);
    if (downloaded != null && await _isUsableFile(downloaded)) {
      await _serveFile(request, downloaded, 'application/octet-stream');
      return;
    }
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
  }

  /// 判断缓存文件是否可用（存在且非空）
  Future<bool> _isUsableFile(File file) async {
    try {
      return await file.exists() && await file.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// 下载音源并写入本地缓存：同文件名的并发请求共享同一个下载任务
  Future<File?> _downloadSoundFont(String name) {
    final running = _downloads[name];
    if (running != null) return running;
    final task = _doDownloadSoundFont(name);
    _downloads[name] = task;
    return task.whenComplete(() => _downloads.remove(name));
  }

  /// 执行音源下载：先写临时文件，校验成功后再原子重命名，避免留下半截缓存
  Future<File?> _doDownloadSoundFont(String name) async {
    final target = File(p.join(_cacheDir.path, name));
    final temp = File('${target.path}.tmp');
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      await dio.download('$_ossBase/$name', temp.path);
      if (!await _isUsableFile(temp)) {
        await _deleteQuietly(temp);
        return null;
      }
      if (await target.exists()) await target.delete();
      return await temp.rename(target.path);
    } catch (_) {
      await _deleteQuietly(temp);
      return null;
    }
  }

  /// 静默删除临时文件
  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 忽略清理失败
    }
  }

  /// 解析 Range 请求头，返回 [start, end]；不合法或不存在时返回 null
  List<int>? _parseRange(String? header, int total) {
    if (header == null || !header.startsWith('bytes=') || total <= 0) return null;
    final spec = header.substring('bytes='.length).split(',').first.trim();
    final parts = spec.split('-');
    if (parts.length != 2) return null;
    int? start;
    int? end;
    if (parts[0].isEmpty) {
      final suffix = int.tryParse(parts[1]);
      if (suffix == null || suffix <= 0) return null;
      start = total - suffix;
      if (start < 0) start = 0;
      end = total - 1;
    } else {
      start = int.tryParse(parts[0]);
      end = parts[1].isEmpty ? total - 1 : int.tryParse(parts[1]);
    }
    if (start == null || end == null || start < 0 || start >= total || end < start) return null;
    if (end >= total) end = total - 1;
    return [start, end];
  }

  /// 输出内存字节响应（支持 Range 分段请求）
  Future<void> _serveBytes(HttpRequest request, Uint8List bytes, String contentType) async {
    final response = request.response;
    response.headers.set(HttpHeaders.contentTypeHeader, contentType);
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    final range = _parseRange(request.headers.value(HttpHeaders.rangeHeader), bytes.length);
    if (range == null) {
      response.contentLength = bytes.length;
      if (request.method != 'HEAD') response.add(bytes);
    } else {
      final start = range[0];
      final end = range[1];
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/${bytes.length}');
      response.contentLength = end - start + 1;
      if (request.method != 'HEAD') response.add(Uint8List.sublistView(bytes, start, end + 1));
    }
    await response.close();
  }

  /// 流式输出磁盘文件响应（支持 Range 分段请求，大文件不占内存）
  Future<void> _serveFile(HttpRequest request, File file, String contentType) async {
    final total = await file.length();
    final response = request.response;
    response.headers.set(HttpHeaders.contentTypeHeader, contentType);
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    final range = _parseRange(request.headers.value(HttpHeaders.rangeHeader), total);
    var start = 0;
    var end = total - 1;
    if (range != null) {
      start = range[0];
      end = range[1];
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$total');
    }
    response.contentLength = total == 0 ? 0 : end - start + 1;
    if (request.method != 'HEAD' && total > 0) {
      await response.addStream(file.openRead(start, end + 1));
    }
    await response.close();
  }
}
