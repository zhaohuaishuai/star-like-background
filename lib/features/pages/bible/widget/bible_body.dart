import 'package:flutter/material.dart';
import 'package:m/features/pages/bible/bible_scroll_view.dart';
import 'package:m/features/pages/bible/model/bible_model.dart';
import 'package:m/features/pages/bible/module/bible_content.dart';
import 'package:m/features/pages/bible/widget/bible_bottom.dart';
import 'package:m/features/pages/bible/widget/bible_font_size.dart';
import 'package:m/features/pages/bible/widget/bible_panel.dart';
import 'package:m/features/pages/bible/widget/bible_text.dart';
import 'package:m/plugins/star_provider/index.dart';
import 'package:m/shared/widgets/loading.dart';

import 'dart:core';

/// 经文页顶栏图标按钮紧凑样式：
/// Material 3 默认给每个 IconButton 保留 48dp 的点击热区，右侧 5 个操作按钮
/// 叠加后会占掉约 250dp，导致中间的“书卷名 + 章数”标题被挤成 0 宽度而不显示，
/// 这里统一收紧为 40dp 宽并去掉额外热区留白。
final ButtonStyle _bibleAppBarIconStyle = IconButton.styleFrom(
  minimumSize: const Size(40, 40),
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// 经文页顶栏语言切换文字按钮紧凑样式，减少左右内边距对标题空间的占用
final ButtonStyle _bibleAppBarTextStyle = TextButton.styleFrom(
  minimumSize: const Size(40, 40),
  padding: const EdgeInsets.symmetric(horizontal: 6),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// 经文正文页：包含顶栏（书卷名/章数、语言切换、目录、字号、书签、播放）、
/// 经文滚动阅读区和侧边目录抽屉
class BibleBody extends StatefulWidget {
  final Color bgColor;
  final Color textColor;
  final void Function(bool)? onDrawerChanged;

  const BibleBody(
      {super.key,
      required this.bgColor,
      required this.textColor,
      this.onDrawerChanged});

  @override
  State<BibleBody> createState() => _BibleBodyState();
}

class _BibleBodyState extends State<BibleBody> {
  @override
  Widget build(BuildContext context) {
    final bibleModel = context.watch<BibleModel>();
    final BibleScrollViewController controller = bibleModel.bibleController;

    return Scaffold(
      appBar: AppBar(
        elevation: 1,
        shadowColor: Colors.grey.withOpacity(0.5),
        // 收紧返回按钮宽度与标题左右间距，给中间的“书卷名 + 章数”多留显示空间
        leadingWidth: 40,
        titleSpacing: 4,
        leading: IconButton(
            style: _bibleAppBarIconStyle,
            onPressed: () {
              Navigator.pop(context);
            },
            icon: const Icon(Icons.arrow_back)),
        // 长书卷名在窄屏上等比缩小显示，避免被裁掉或完全不可见
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '${bibleModel.volumnShortName ?? bibleModel.uiText.defaultBookName} ${bibleModel.chapterSN}',
            maxLines: 1,
            style: const TextStyle(fontSize: 12, color: Colors.red),
          ),
        ),
        backgroundColor: widget.bgColor,
        actions: [
          // 语言切换按钮（三态循环：中 → EN → 中英对照）
          TextButton(
            style: _bibleAppBarTextStyle,
            onPressed: () {
              bibleModel.cycleLang();
            },
            child: Text(
              bibleModel.isBilingual ? '双语' : (bibleModel.isEnglish ? 'EN' : '中'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ),
          DrawerButton(style: _bibleAppBarIconStyle),
          BibleFontSize(
            fontSize: bibleModel.fontSize,
            onFontSizeChanged: (value) {
              bibleModel.fontSize = value;
            },
          ),
          IconButton(
            style: _bibleAppBarIconStyle,
            onPressed: () {
              bibleModel.bookmark(context);
            },
            icon: const Icon(Icons.bookmark_outline, size: 24),
          ),
          IconButton(
            style: _bibleAppBarIconStyle,
            onPressed: () {
              bibleModel.play();
            },
            icon: StreamBuilder<bool>(
                stream: bibleModel.playingStream,
                builder: (context, snapshot) {
                  return Icon(
                    snapshot.data == true ? Icons.pause : Icons.play_arrow,
                    size: 24,
                  );
                }),
          ),
        ],
      ),
      drawer: const BiblePanel(),
      drawerEdgeDragWidth: 50,
      backgroundColor: widget.bgColor,
      onDrawerChanged: (isOpened) {
        widget.onDrawerChanged?.call(isOpened);
        if (!isOpened) {
          int? index = bibleModel.verseNumbers.firstOrNull;
          if (index != null) {
            bibleModel.scrollToIndex(index - 1);
          }
        } else {
          bibleModel.scrollToIndex(0);
        }
      },
      // 底部让位高度 = 安全区 + 常驻底部导航；选中经文时再额外让出
      // 悬浮操作条（复制/加入书签/清空选择）的高度及其 8dp 间距，
      // 保证滚动到底时最后一节不被操作条遮挡
      body: AnimatedPadding(
        duration: const Duration(milliseconds: 300),
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          bottom: MediaQuery.of(context).padding.bottom +
              kToolbarHeight +
              (bibleModel.isSelect ? kBibleSelectBarHeight + 8 : 0),
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 100),
          style: TextStyle(
              fontSize: bibleModel.fontSize,
              color: widget.textColor,
              height: 2.4),
          textAlign: TextAlign.left,
          child: FutureBuilder(
            future: bibleModel.bibleContents,
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                final data = snapshot.data!;

                return BiblePageView(
                  bibleContent: data,
                  controller: controller,
                  bgColor: widget.bgColor,
                );
              }
              return const Center(
                child: LoadingWidget(),
              );
            },
          ),
        ),
      ),
    );
  }
}

class BiblePageView extends StatefulWidget {
  final Color bgColor;
  final List<BibleContent> bibleContent;
  final BibleScrollViewController controller;
  const BiblePageView(
      {super.key,
      required this.bibleContent,
      required this.controller,
      required this.bgColor});

  @override
  State<BiblePageView> createState() => _BiblePageViewState();
}

class _BiblePageViewState extends State<BiblePageView> {
  late BibleModel bibleModel;
  late int chapterSN;
  late int chapterNumber;

  Offset _start = Offset.zero;
  double _distance = 0;
  bool isScroll = true;
  @override
  Widget build(BuildContext context) {
    bibleModel = context.watch<BibleModel>();
    chapterSN = bibleModel.chapterSN;
    chapterNumber = widget.bibleContent.length;
    final data = widget.bibleContent;
    final itemCount = data.length;
    Widget itemBuilder(BuildContext context, int index) {
      return BibleText(
        bibleContent: data[index],
      );
    }

    if (!bibleModel.inited) {
      return const Center(
        child: LoadingWidget(),
      );
    }

    return BibleScrollView(
        itemCount: itemCount,
        itemBuilder: itemBuilder,
        controller: widget.controller);
  }
}
