import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:m/core/constants/constants.dart';
import 'package:m/core/theme/theme_data.dart';
import 'package:m/shared/widgets/empty.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'score_viewer_server.dart';

/// MusicXML 矢量歌谱组件
///
/// 通过 WebView 加载 assets/score_viewer（与 H5 共用 OSMD + jpFun 渲染管线），
/// 支持五线谱/简谱/混排切换与缩放，解决图片歌谱在移动端缩放后看不清的问题。
/// 查看器由 mobile-ui/web 的 `pnpm run build:score-viewer` 构建产出。
class MusicXmlScoreWidget extends StatefulWidget {
  /// MusicXML 文件地址，为空时展示「暂无歌谱」
  final String? url;

  /// 当前是否可见；不可见时不初始化 WebView，避免后台常驻占用内存
  final bool isShow;

  /// 谱面标题（当前歌曲的「序号.标题」），替代 XML 自带标题
  final String? title;

  /// 所属专辑名称（shijiName），展示在谱面左上角
  final String? album;

  const MusicXmlScoreWidget({super.key, this.url, required this.isShow, this.title, this.album});

  @override
  State<MusicXmlScoreWidget> createState() => _MusicXmlScoreWidgetState();
}

class _MusicXmlScoreWidgetState extends State<MusicXmlScoreWidget> with WidgetsBindingObserver {
  WebViewController? _controller;

  /// 查看器 HTML 是否加载完成
  bool _pageReady = false;

  /// 已下载的 MusicXML 文本
  String? _xmlText;

  /// 本地查看器服务：承载页面与音源文件，避免 file:// 与跨域限制
  ScoreViewerServer? _viewerServer;

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isShow) _init();
  }

  /// App 生命周期回调：进入后台/失去焦点时暂停歌谱播放，
  /// 避免 WebView 内节拍器在后台继续调度发出持续异响
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _controller?.runJavaScript('window.ScoreViewer && ScoreViewer.pause && ScoreViewer.pause();');
    }
  }

  @override
  void didUpdateWidget(MusicXmlScoreWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isShow) return;
    if (_controller == null) {
      _init();
    } else if (oldWidget.url != widget.url) {
      _downloadXml();
    } else if (oldWidget.title != widget.title || oldWidget.album != widget.album) {
      // 同一歌谱切换歌曲时标题/专辑变化，直接同步到查看器标题栏
      if (_pageReady) _pushMeta();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 跟随 App 明暗主题切换查看器配色，横竖屏切换时同步安全区高度
    if (_pageReady) {
      _pushTheme();
      _pushInsets();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // 退出页面时主动停掉 WebView 内的播放并跳转空白页：
    // 平台 WebView 要等控制器被 GC 才真正销毁，不主动清理的话
    // 页面里的 AudioContext（旋律/节拍器）会在退出后继续发声
    final controller = _controller;
    _controller = null;
    if (controller != null && _pageReady) {
      controller.runJavaScript('window.ScoreViewer && ScoreViewer.pause && ScoreViewer.pause();');
      controller.loadRequest(Uri.parse('about:blank'));
    }
    final server = _viewerServer;
    _viewerServer = null;
    if (server != null) server.close();
    super.dispose();
  }

  /// 初始化 WebView 并加载本地查看器页面，同时开始下载 MusicXML
  Future<void> _init() async {
    if (widget.url == null || widget.url!.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    // 通过 App 内回环 HTTP 服务承载查看器：页面与音源同源，
    // WebView 可直接读取随包/本地缓存的 SoundFont，不再受 file:// 跨域限制
    final ScoreViewerServer server;
    try {
      server = await ScoreViewerServer.start();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '歌谱加载失败，请稍后重试';
      });
      return;
    }
    if (!mounted) {
      await server.close();
      return;
    }
    _viewerServer = server;
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // 查看器工具条内的返回按钮通过该通道回到上一页（页面无 AppBar，省出纵向空间给谱面）
      ..addJavaScriptChannel(webViewJsLet, onMessageReceived: (JavaScriptMessage message) {
        if (message.message == WebViewMethodEnum.back.toString()) WebViewMethodEnum.back.call();
      })
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {
        _pageReady = true;
        _pushToWebView();
      }));
    _controller = controller;
    await controller.loadRequest(Uri.parse(server.pageUrl));
    await _downloadXml();
  }

  /// 下载 MusicXML 文本（原生网络请求，不受浏览器跨域限制）
  Future<void> _downloadXml() async {
    if (widget.url == null || widget.url!.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Dio().get<String>(widget.url!);
      _xmlText = res.data;
      _loading = false;
      _pushToWebView();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '歌谱加载失败，请稍后重试';
      });
    }
  }

  /// 页面与数据都就绪后，把 XML 文本注入 JS 渲染（jsonEncode 保证字符串转义安全）
  void _pushToWebView() {
    final controller = _controller;
    if (controller == null || !_pageReady || _xmlText == null) return;
    _pushTheme();
    _pushInsets();
    _pushMeta();
    controller.runJavaScript('ScoreViewer.load(${jsonEncode(_xmlText)});');
    if (mounted) setState(() {});
  }

  /// 同步谱面标题栏信息：标题为「序号.标题」，左上角为所属专辑名
  void _pushMeta() {
    _controller?.runJavaScript(
      'ScoreViewer.setMeta(${jsonEncode(widget.title ?? '')}, ${jsonEncode(widget.album ?? '')});',
    );
  }

  /// 下发状态栏与底部安全区高度，页面全屏承载时由查看器自行留白
  void _pushInsets() {
    final padding = MediaQuery.of(context).padding;
    _controller?.runJavaScript('ScoreViewer.setInsets(${padding.top}, ${padding.bottom});');
  }

  /// 同步当前明暗主题与 App 主题色到查看器（主题色用于模式选中态、播放键与高亮描边）
  void _pushTheme() {
    final theme = context.isDarkMode ? 'dark' : 'light';
    final accent = '#${StarThemeData.primaryColor.value.toRadixString(16).padLeft(8, '0').substring(2)}';
    _controller?.runJavaScript('ScoreViewer.setTheme(${jsonEncode(theme)}, ${jsonEncode(accent)});');
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isShow) return const SizedBox();
    if (widget.url == null || widget.url!.isEmpty) {
      return const Center(child: EmptyWidget(size: 60, desc: '暂无歌谱'));
    }
    if (_error != null) {
      return Center(
        child: Text(_error!, style: TextStyle(color: context.isDarkMode ? Colors.white70 : Colors.black54)),
      );
    }
    final controller = _controller;
    if (controller == null) return const Center(child: _ScoreLoadingIndicator());
    return Stack(
      children: [
        WebViewWidget(controller: controller),
        if (_loading || !_pageReady) const Center(child: _ScoreLoadingIndicator()),
      ],
    );
  }
}

/// 歌谱加载指示器
///
/// 用三个依次起伏的圆点 + 文字替代单调的圆圈进度条，配色跟随 App 主题，
/// 外层自带圆心定位，避免被父级紧约束撑开后贴到左上角。
class _ScoreLoadingIndicator extends StatefulWidget {
  const _ScoreLoadingIndicator();

  @override
  State<_ScoreLoadingIndicator> createState() => _ScoreLoadingIndicatorState();
}

class _ScoreLoadingIndicatorState extends State<_ScoreLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 构建单个圆点：按相位计算上下位移、缩放与透明度，形成波浪起伏效果
  Widget _buildDot(double phase, Color color) {
    // sin 波映射到 0~1，相位错开使三个点依次起伏
    final wave = (math.sin(phase * math.pi * 2) + 1) / 2;
    return Transform.translate(
      offset: Offset(0, -5 * wave),
      child: Opacity(
        opacity: 0.35 + 0.65 * wave,
        child: Transform.scale(
          scale: 0.7 + 0.3 * wave,
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = context.isDarkMode
        ? StarThemeData.loadingTextColor ?? Colors.white70
        : StarThemeData.primaryColor;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (index) {
                final phase = (_controller.value + index * 0.18) % 1.0;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _buildDot(phase, color),
                );
              }),
            );
          },
        ),
        const SizedBox(height: 14),
        Text(
          '歌谱加载中...',
          style: TextStyle(
            fontSize: 13,
            color: color.withOpacity(context.isDarkMode ? 0.75 : 0.7),
          ),
        ),
      ],
    );
  }
}
