import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:m/features/pages/playnew/widget/play_musicxml/index.dart';

/// MusicXML 矢量歌谱页面
///
/// 从歌谱页的「XML谱」入口进入，整页承载 WebView 查看器（与 H5 共用渲染管线）。
/// 页面不放 AppBar、也不套 SafeArea：WebView 铺满全屏，状态栏与底部横条的
/// 安全区由查看器按 `setInsets` 下发的数值自行留白，避免多出一截空白背景。
class MusicXmlPage extends StatelessWidget {
  /// MusicXML 文件地址，为空时页面展示「暂无歌谱」
  final String? url;

  /// 谱面标题（当前歌曲的「序号.标题」），替代 XML 自带标题
  final String? title;

  /// 所属专辑名称（shijiName），展示在谱面左上角
  final String? album;

  const MusicXmlPage({super.key, required this.url, this.title, this.album});

  @override
  Widget build(BuildContext context) {
    // 无 AppBar 时状态栏图标不会自动跟随主题，按明暗主题显式设置为白色/深色
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDarkMode ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: MusicXmlScoreWidget(isShow: true, url: url, title: title, album: album),
      ),
    );
  }
}
