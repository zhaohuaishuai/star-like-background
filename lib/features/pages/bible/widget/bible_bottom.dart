import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:m/features/pages/bible/model/bible_model.dart';
import 'package:m/plugins/star_provider/index.dart';

/// 选中经文时悬浮操作条（复制/加入书签/清空选择）的固定高度：
/// 图标按钮 48 + 文案约 17，取 68 保证内容不溢出；
/// 正文区依据该值在底部额外让位，避免滚到底时最后一节被操作条遮挡
const double kBibleSelectBarHeight = 68;

/// 选中经文时浮出的底部操作条，位于常驻底部导航上方 8dp 处
class BibleBottom extends StatelessWidget {
  final Color? bgColor;
  final bool isShow;
  const BibleBottom({super.key, this.bgColor, required this.isShow});
  @override
  Widget build(BuildContext context) {
    double bottom = MediaQuery.of(context).padding.bottom;
    final bibleModel = context.watch<BibleModel>();
    bottom = bibleModel.isSelect ? bottom + kToolbarHeight + 8 : -100.0;
    bottom = isShow ? bottom : -kToolbarHeight;
    final textColor = context.isDarkMode ? Colors.white : Colors.black;
    return AnimatedPositioned(
      left: 0,
      right: 0,
      bottom: bottom,
      duration: const Duration(milliseconds: 300),
      child: Padding(
        padding: const EdgeInsets.only(left: 8.0, right: 8.0),
        child: Container(
          height: kBibleSelectBarHeight,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.5),
                spreadRadius: 1,
                blurRadius: 3,
                offset: const Offset(0, 3), // changes position of shadow
              ),
            ],
          ),
          child: DefaultTextStyle(
            style: TextStyle(fontSize: 12, color: textColor),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    IconButton(
                        onPressed: () {
                          bibleModel.copy();
                        },
                        icon: const Icon(Icons.copy)),
                    Text(bibleModel.uiText.copy)
                  ],
                ),
                Column(
                  children: [
                    IconButton(
                        onPressed: () {
                          bibleModel.addBookmark();
                        },
                        icon: const Icon(Icons.bookmark_add_outlined)),
                    Text(bibleModel.uiText.addBookmark)
                  ],
                ),
                Column(
                  children: [
                    IconButton(
                        onPressed: () {
                          bibleModel.clearSelect();
                        },
                        icon: const Icon(Icons.clear_all_outlined)),
                    Text(bibleModel.uiText.clearSelect)
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
