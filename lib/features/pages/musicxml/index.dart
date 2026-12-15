import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:m/features/pages/playnew/widget/play_musicxml/index.dart';

/// MusicXML 矢量歌谱页面
///
/// 从歌谱页的「XML谱」入口进入，整页承载 WebView 查看器（与 H5 共用渲染管线）。
/// 页面不放 AppBar，顶部只保留查看器自带的两行紧凑工具条（含返回按钮），
/// 把纵向空间尽量留给谱面本身。
class MusicXmlPage extends StatelessWidget {
  /// MusicXML 文件地址，为空时页面展示「暂无歌谱」
  final String? url;

  const MusicXmlPage({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    // 无 AppBar 时状态栏图标不会自动跟随主题，按明暗主题显式设置为白色/深色
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDarkMode ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        // 顶部安全区由页面兜住，谱面可一直延伸到屏幕底部
        body: SafeArea(
          bottom: false,
          child: MusicXmlScoreWidget(isShow: true, url: url),
        ),
      ),
    );
  }
}
