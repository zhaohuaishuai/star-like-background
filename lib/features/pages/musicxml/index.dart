import 'package:flutter/material.dart';
import 'package:m/features/pages/playnew/widget/play_musicxml/index.dart';

/// MusicXML 矢量歌谱页面
///
/// 从歌谱页的「XML谱」入口进入，整页承载 WebView 查看器（与 H5 共用渲染管线），
/// 相比原弹窗拥有完整的屏幕高度，缩放后谱面可视区域更大，缩放/播放控件也不再拥挤。
class MusicXmlPage extends StatelessWidget {
  /// MusicXML 文件地址，为空时页面展示「暂无歌谱」
  final String? url;

  /// 页面标题，默认「XML谱」
  final String title;

  const MusicXmlPage({super.key, required this.url, this.title = 'XML谱'});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 查看器自带顶部工具条，AppBar 只负责标题与返回，避免与页面内容争夺空间
      appBar: AppBar(title: Text(title)),
      body: MusicXmlScoreWidget(isShow: true, url: url),
    );
  }
}
