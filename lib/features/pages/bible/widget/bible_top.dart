import 'package:flutter/material.dart';
import 'package:m/features/pages/bible/model/bible_model.dart';
import 'package:m/plugins/star_provider/index.dart';

class BibleTop extends StatelessWidget {
  final Color? bgColor;
  final bool isShow;
  const BibleTop({super.key, this.bgColor, required this.isShow});
  @override
  Widget build(BuildContext context) {
    final bibleModel = context.watch<BibleModel>();
    // iOS 底部安全区高度（Home 指示条区域），Android 通常为 0
    final double safeBottom = MediaQuery.of(context).padding.bottom;
    // 显示时贴住屏幕底边，隐藏时整体移出屏幕（含安全区高度）
    final double bottom = isShow ? 0 : -(kToolbarHeight + safeBottom);
    return AnimatedPositioned(
      left: 0,
      right: 0,
      bottom: bottom,
      duration: const Duration(milliseconds: 300),
      child: Container(
          // 背景延伸填满底部安全区，避免 iOS 上导航条与屏幕底边之间出现空隙
          height: kToolbarHeight + safeBottom,
          padding: EdgeInsets.only(bottom: safeBottom),
          decoration: BoxDecoration(
            color: bgColor,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                spreadRadius: 1,
                blurRadius: 1,
                offset: const Offset(0, 1), // 阴影方向：向下偏移1像素
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              TextButton.icon(
                onPressed: () {
                  bibleModel.scrollToIndex(0);
                  bibleModel.preChapter();
                },
                icon: const Icon(
                  Icons.arrow_back_ios,
                  size: 18,
                ),
                label: Text(
                  bibleModel.uiText.prevChapter,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              TextButton.icon(
                iconAlignment: IconAlignment.end,
                onPressed: () {
                  bibleModel.scrollToIndex(0);
                  bibleModel.nextChapter();
                },
                icon: const Icon(
                  Icons.arrow_forward_ios,
                  size: 18,
                ),
                label: Text(
                  bibleModel.uiText.nextChapter,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          )),
    );
  }
}
