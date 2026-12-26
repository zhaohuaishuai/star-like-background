import 'package:flutter/material.dart';
import 'package:m/features/pages/bible/model/bible_model.dart';
class BibleFontSize extends StatefulWidget {
  final double fontSize;
  final Function(double) onFontSizeChanged;
  const BibleFontSize({super.key, required this.fontSize,required this.onFontSizeChanged}); 

  @override
  State<BibleFontSize> createState() => _BibleFontSizeState();
}

/// 字号调节按钮状态：点击后弹出字号滑块对话框
class _BibleFontSizeState extends State<BibleFontSize> {
  /// 弹出字号调整对话框，拖动滑块时实时回调字号变化
  void _showFontSizeDialog(BuildContext context) {
       
      
    showDialog(
      context: context,
      builder: (BuildContext context) { 
        return AlertDialog(
          title: const Text('调整字体大小'),
          content: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Slider(
                    value: widget.fontSize,
                    min: BibleModel.fontSizeMin,
                    max: BibleModel.fontSizeMax,
                    divisions: 14,
                    label: '${widget.fontSize.round()}',
                    onChanged: (double value) { 
                     widget.onFontSizeChanged(value);
                     setState(() {
                      
                     });
                    },
                  ),
                  const SizedBox(height: 16),
                  
                ],
              );
            },
          ),
          actions: [
            TextButton(
              child: const Text('确定'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  /// 构建字号按钮：使用紧凑尺寸，避免挤占顶栏标题（书卷名 + 章数）的显示空间
  @override
  Widget build(BuildContext context) {
    return IconButton(
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: const Icon(Icons.format_size),
      onPressed: () => _showFontSizeDialog(context),
      tooltip: '调整字体大小',
    );
  }
}