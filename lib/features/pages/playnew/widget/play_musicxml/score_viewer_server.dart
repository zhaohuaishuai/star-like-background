import 'dart:async';
import 'dart:convert';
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
/// - 查看器壳包（html/js）支持热更新：启动时优先读本地缓存的新版壳包，否则用随包
///   assets；后台对比 H5 站点上的版本清单（壳包随 H5 生产构建一起发布），
///   有新版则下载缓存，下次打开生效，无需发版；
/// - 未随包分发的音源（如 YDP 钢琴）由 Dio 下载到应用支持目录缓存，下次直接读缓存；
/// - 优先绑定固定回环端口，origin 稳定后页面 localStorage（缩放/音色等偏好）可跨次保留；
/// - 不再依赖 OSS 放开 CORS，也不受 file:// 跨域限制。
class ScoreViewerServer {
  ScoreViewerServer._(this._server, this._cacheDir, this._shellRoot);

  /// 随包查看器资源路径前缀
  static const String _assetRoot = 'assets/score_viewer';

  /// 线上音源目录（Dio 原生下载不受浏览器跨域限制）
  static const String _ossBase = 'https://oss.top237.top/lib/score-viewer';

  /// 线上壳包目录：随 H5 生产构建发布到站点 dist/score-viewer/，改壳只需重新发布 H5
  static const String _shellBase = 'https://star.top237.top/score-viewer';

  /// 首选固定回环端口：被占用时回退随机端口
  static const int _preferredPort = 18686;

  /// 本地 HTTP 服务实例
  final HttpServer _server;

  /// 音源本地缓存目录
  final Directory _cacheDir;

  /// 壳包热更新缓存根目录（按版本子目录存放 index.html/score_viewer.js/manifest.json）
  final Directory _shellRoot;

  /// 当前生效的壳包缓存版本目录（null 表示使用随包资源）
  Directory? _shellDir;

  /// 当前生效的壳包缓存版本号
  String? _shellVersion;

  /// 本次会话定格的查看器页面字节：热更新只写磁盘，下次打开才生效
  late final Uint8List _viewerHtml;
  late final Uint8List _viewerJs;

  /// 全局壳包更新检查任务（多实例共享，避免并发重复下载）
  static Future<void>? _shellUpdateTask;

  /// 正在进行的音源下载任务（按文件名去重，避免并发重复下载）
  final Map<String, Future<File?>> _downloads = {};

  /// 当前服务监听的端口
  int get port => _server.port;

  /// 查看器页面地址
  String get pageUrl => 'http://127.0.0.1:${_server.port}/index.html';

  /// 启动本地服务：优先固定回环端口（占用时回退随机），
  /// 按「缓存优先、随包兜底」加载壳包，并在后台检查热更新
  static Future<ScoreViewerServer> start() async {
    final supportDir = await getApplicationSupportDirectory();
    final cacheDir = Directory(p.join(supportDir.path, 'soundfonts'));
    await cacheDir.create(recursive: true);
    final shellRoot = Directory(p.join(supportDir.path, 'score_viewer_shell'));
    await shellRoot.create(recursive: true);
    HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, _preferredPort);
    } catch (_) {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
    final instance = ScoreViewerServer._(server, cacheDir, shellRoot);
    await instance._pickShellCache();
    instance._viewerHtml = await instance._loadViewerFile('index.html');
    instance._viewerJs = await instance._loadViewerFile('score_viewer.js');
    server.listen(instance._handleRequest, onError: (_) {});
    _shellUpdateTask ??= instance._checkShellUpdate().whenComplete(() => _shellUpdateTask = null);
    unawaited(_shellUpdateTask!);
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
        // 壳包可热更新：禁止 WebView 缓存，避免更新后仍加载旧页面/脚本
        request.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
        await _serveBytes(request, _viewerHtml, 'text/html; charset=utf-8');
      } else if (path == '/score_viewer.js') {
        request.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
        await _serveBytes(request, _viewerJs, 'application/javascript; charset=utf-8');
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

  /// 读取查看器页面文件：优先热更新缓存，缓存缺失/损坏时回退随包资源
  Future<Uint8List> _loadViewerFile(String name) async {
    final dir = _shellDir;
    if (dir != null) {
      try {
        final file = File(p.join(dir.path, name));
        if (await _isUsableFile(file)) return await file.readAsBytes();
      } catch (_) {
        // 缓存读取失败时回退随包
      }
    }
    return _loadAsset(name);
  }

  /// 扫描壳包缓存目录，选出可用版本（manifest 与两个页面文件齐全且非空）
  Future<void> _pickShellCache() async {
    try {
      await for (final entity in _shellRoot.list()) {
        if (entity is! Directory) continue;
        final version = await _readShellVersion(entity);
        if (version == null) continue;
        if (!await _isUsableFile(File(p.join(entity.path, 'index.html')))) continue;
        if (!await _isUsableFile(File(p.join(entity.path, 'score_viewer.js')))) continue;
        _shellDir = entity;
        _shellVersion = version;
        return;
      }
    } catch (_) {
      // 缓存目录不可读时回退随包资源
    }
  }

  /// 读取指定目录内壳包 manifest 的版本号，无效时返回 null
  Future<String?> _readShellVersion(Directory dir) async {
    try {
      final data = jsonDecode(await File(p.join(dir.path, 'manifest.json')).readAsString());
      if (data is Map && data['version'] is String && (data['version'] as String).isNotEmpty) {
        return data['version'] as String;
      }
    } catch (_) {
      // manifest 缺失或损坏视为无效缓存
    }
    return null;
  }

  /// 读取随包壳包版本号（旧安装包没有 manifest，返回 null）
  Future<String?> _bundledShellVersion() async {
    try {
      final data = jsonDecode(await rootBundle.loadString('$_assetRoot/manifest.json'));
      if (data is Map && data['version'] is String) return data['version'] as String;
    } catch (_) {
      // 旧包无 manifest
    }
    return null;
  }

  /// 后台检查 H5 站点上的壳包版本：有新版则下载到缓存目录，下次打开生效；
  /// 线上版本与随包一致时清理缓存，回退到随包版本
  Future<void> _checkShellUpdate() async {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      final res = await dio.get<String>('$_shellBase/manifest.json');
      final manifestText = res.data ?? '';
      final data = jsonDecode(manifestText);
      if (data is! Map || data['version'] is! String) return;
      final remoteVersion = data['version'] as String;
      // 版本号会用作目录名，仅允许字母数字下划线连字符，防路径穿越
      if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(remoteVersion)) return;
      if (remoteVersion == await _bundledShellVersion()) {
        // 线上回退到随包版本：清空缓存（本次会话已定格在内存，不受影响）
        await for (final entity in _shellRoot.list()) {
          await _deleteQuietly(entity);
        }
        _shellDir = null;
        _shellVersion = null;
        return;
      }
      if (remoteVersion == _shellVersion) return;
      await _downloadShell(remoteVersion, manifestText);
    } catch (_) {
      // 网络失败静默忽略，继续使用当前版本
    }
  }

  /// 下载新版壳包到临时目录，校验齐全后原子落盘为版本目录，并清理旧版本
  Future<void> _downloadShell(String version, String manifestText) async {
    final temp = Directory(p.join(_shellRoot.path, '.tmp-$version'));
    final target = Directory(p.join(_shellRoot.path, version));
    try {
      await _deleteQuietly(temp);
      await temp.create(recursive: true);
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(minutes: 2),
        ),
      );
      for (final name in const ['index.html', 'score_viewer.js']) {
        final file = File(p.join(temp.path, name));
        await dio.download('$_shellBase/$name', file.path);
        if (!await _isUsableFile(file)) {
          await _deleteQuietly(temp);
          return;
        }
      }
      await File(p.join(temp.path, 'manifest.json')).writeAsString(manifestText);
      await _deleteQuietly(target);
      await temp.rename(target.path);
      // 只保留最新一份，清理其余旧版本目录
      await for (final entity in _shellRoot.list()) {
        if (entity.path != target.path) await _deleteQuietly(entity);
      }
    } catch (_) {
      await _deleteQuietly(temp);
    }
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

  /// 静默删除临时文件/目录
  Future<void> _deleteQuietly(FileSystemEntity entity) async {
    try {
      if (await entity.exists()) await entity.delete(recursive: true);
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
