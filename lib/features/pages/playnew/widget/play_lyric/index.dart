import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_lyric/lyrics_log.dart';
import 'package:flutter_lyric/lyrics_model_builder.dart';
import 'package:flutter_lyric/lyrics_reader_model.dart';
import 'package:m/core/theme/theme_data.dart';
import 'package:m/data/services/star_player.dart';
import 'package:m/features/pages/playnew/widget/play_lyric/lyric_ui.dart';
import 'package:m/features/pages/playnew/widget/play_lyric/star_lyrics_reader.dart';
import 'package:m/features/pages/playnew/widget/play_lyric/tran.dart';

class LyricWidget extends StatefulWidget {
  final String? lyric; // 歌词
  final String? lrc; // 标准歌词
  final String? assLyric; // 高级歌词
  final Size? size; // 歌词大小
  final double fontSize; // 歌词字体大小（普通行），当前行自动放大 4px
  const LyricWidget(
      {super.key,
      this.lyric,
      this.lrc,
      this.assLyric,
      this.size,
      this.fontSize = LyricUI.cDefaultSize});

  @override
  State<LyricWidget> createState() => _LyricWidgetState();
}

class _LyricWidgetState extends State<LyricWidget> {
  StarPlayerAbstract player = StarPlayer.to;

  Stream<Duration?> get positionStream => player.positionStream;
  Stream<Duration?> get durationStream => player.durationStream;
  Stream<bool> get playingStream => player.playingStream;
  bool playing = false;
  Duration duration = Duration.zero;
  Duration position = Duration.zero;
  bool isLRC = false;
  LyricsReaderModel? lyricModel;
  var lyricUI = LyricUI();

  /// lrc 是否为有效内容
  bool get _hasLrc => widget.lrc != null && widget.lrc!.trim().isNotEmpty;

  /// assLyric 是否为有效内容（空字符串不算有值）
  bool get _hasAssLyric =>
      widget.assLyric != null && widget.assLyric!.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    lyricUI = _buildLyricUI(widget.fontSize);
    debugPrint('【歌词组件】init lyric长度=${widget.lyric?.length ?? 0} '
        'lrc长度=${widget.lrc?.length ?? 0} '
        'assLyric原始值=${widget.assLyric == null ? 'null' : '"${widget.assLyric}"'}');
    debugPrint('【歌词组件】lrc原文=\n${widget.lrc}');
    if (_hasLrc || _hasAssLyric) {
      isLRC = true;
      _initLyricModel();
      initEvent();
    } else {
      debugPrint('【歌词组件】无有效 lrc/assLyric，将按纯文本 lyric 展示');
    }
  }

  /// 根据字号构建歌词 UI 实例（当前行比普通行大 4px）
  LyricUI _buildLyricUI(double fontSize) {
    final otherSize =
        (fontSize - 4).clamp(LyricUI.fontSizeMin, LyricUI.fontSizeMax);
    return LyricUI(
      highlight: lyricUI.highlight,
      defaultSize: fontSize,
      otherMainSize: otherSize.toDouble(),
    );
  }

  void initEvent() {
    durationStream.listen((event) {
      if (mounted) {
        setState(() {
          duration = event ?? Duration.zero;
        });
      }
    });

    playingStream.listen((event) {
      if (mounted) {
        setState(() {
          playing = event;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (isLRC) {
      return _lrcBuild(context);
    } else {
      return _lyricBuild(context);
    }
  }

  _initLyricModel() {
    if (_hasAssLyric) {
      lyricUI.highlight = true;
      debugPrint('【歌词组件】使用 ASS 歌词解析，长度=${widget.assLyric!.length}');
      // 转换ASS歌词为高级歌词
      final result = convertAssToAdvancedLyric(widget.assLyric!);
      debugPrint('【歌词组件】ASS 转换结果=\n$result');
      lyricModel =
          LyricsModelBuilder.create().bindLyricToMain(result).getModel();
    } else if (_hasLrc) {
      debugPrint('【歌词组件】使用 LRC 歌词解析，长度=${widget.lrc!.length}');
      lyricModel = LyricsModelBuilder.create()
          .bindLyricToMain(sortText(widget.lrc!))
          .getModel();
    } else {
      debugPrint('【歌词组件】无 lrc 与 assLyric，无法构建时间轴歌词');
    }
  }

  @override
  void didUpdateWidget(covariant LyricWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 字号变化时重建歌词 UI 并刷新
    if (widget.fontSize != oldWidget.fontSize) {
      lyricUI = _buildLyricUI(widget.fontSize);
      setState(() {});
      return;
    }
    // lrc 发生变化：有 lrc 时按时间轴歌词解析，没有则回退纯文本
    if (oldWidget.lrc != widget.lrc) {
      if (_hasLrc) {
        debugPrint('【歌词组件】lrc 变化，重新解析，lrc原文=\n${widget.lrc}');
        isLRC = true;
        _initLyricModel();
        refreshLyric();
        setState(() {});
      } else if (!_hasAssLyric) {
        isLRC = false;
        setState(() {});
      }
      return;
    }
    // assLyric 发生变化
    if (oldWidget.assLyric != widget.assLyric) {
      if (_hasAssLyric || _hasLrc) {
        debugPrint('【歌词组件】assLyric 变化，重新解析');
        isLRC = true;
        _initLyricModel();
        refreshLyric();
        setState(() {});
      }
      return;
    }

    if (widget.lyric != null && oldWidget.lyric != widget.lyric) {
      isLRC = false;
      setState(() {});
    }
  }

  _lrcBuild(BuildContext context) {
    return SingleChildScrollView(
      child: StreamBuilder(
        stream: positionStream,
        builder: (context, snapshot) {
          if (lyricModel == null) return Container();
          var position = Duration.zero;
          if (snapshot.hasData) {
            position = snapshot.data!;
          }
          return StarLyricsReader(
            padding: EdgeInsets.symmetric(horizontal: StarThemeData.spacing),
            model: lyricModel,
            position: position.inMilliseconds,
            lyricUi: lyricUI,
            playing: playing,
            // 未播放时不允许自动回弹到当前播放行，方便手动翻看歌词
            followPlayingLine: playing,
            size: widget.size ??
                Size(double.infinity, MediaQuery.of(context).size.height),
            emptyBuilder: () => Center(
              child: Text(
                '暂无歌词',
                style: lyricUI.getOtherMainTextStyle(),
              ),
            ),
            selectLineBuilder: (progress, confirm) {
              return Row(
                children: [
                  IconButton(
                      onPressed: () {
                        LyricsLog.logD('点击事件');
                        confirm.call();
                        setState(() {
                          player.seek(Duration(milliseconds: progress));
                          if (!playing) {
                            player.play();
                          }
                        });
                      },
                      icon: Icon(Icons.play_arrow,
                          color: Theme.of(context).colorScheme.secondary)),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.secondary),
                      height: 1,
                      width: double.infinity,
                    ),
                  ),
                  Text(
                    Duration(milliseconds: progress).toString().split('.')[0],
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.secondary),
                  )
                ],
              );
            },
          );
        },
      ),
    );
  }

  _lyricBuild(BuildContext context) {
    if (widget.lyric == null || widget.lyric!.isEmpty) {
      return Center(
        child: Text(
          '暂无歌词',
          style: lyricUI.getOtherMainTextStyle(),
        ),
      );
    }
    var lyricList = widget.lyric!.split('\n').map((element) {
      return element;
    }).toList();

    return ListView.builder(
      itemBuilder: (context, index) {
        return ListTile(
          title: Text(
            lyricList[index],
            textAlign: TextAlign.center,
            // 普通歌词（非 LRC/卡拉OK）固定使用深色文字
            style: TextStyle(
              color: Colors.black87,
              fontSize: lyricUI.otherMainSize,
            ),
          ),
        );
      },
      itemCount: lyricList.length,
    );
  }

  /// 解析和排序歌词
  /// 将多时间戳行展开为单行，按时间排序，并将百分秒转换为毫秒格式
  String sortText(String text) {
    // 提取每一行歌词
    List<String> lines = text.split('\n');

    // 存储时间戳和歌词的映射
    List<Map<String, dynamic>> allTimestamps = [];

    // 提取每行中的时间戳和歌词（同时兼容 [mm:ss.xx] 与 [mm:ss.xxx]）
    for (var line in lines) {
      var timePattern = RegExp(r'\[(\d{1,2}:\d{2}\.\d{2,3})\]');
      var times =
          timePattern.allMatches(line).map((match) => match.group(1)).toList();
      var lyrics = line.replaceAll(timePattern, '').trim();

      // 将时间戳和歌词作为映射加入列表
      for (var time in times) {
        allTimestamps.add({'timestamp': time, 'text': lyrics});
      }
    }

    debugPrint('【歌词组件】时间轴解析到 ${allTimestamps.length} 行（原文本共 ${lines.length} 行）');
    if (allTimestamps.isEmpty) {
      debugPrint('【歌词组件】未解析到时间轴，lrc 可能非标准格式，原文=\n$text');
      return '[00:00.000]\n';
    }

    // 使用毫秒精度进行排序，确保同秒内的多时间戳顺序正确
    allTimestamps.sort((a, b) {
      return _parseTimestampToMs(a['timestamp']!)
          .compareTo(_parseTimestampToMs(b['timestamp']!));
    });

    // 将百分秒时间戳转换为毫秒格式，适配 flutter_lyric 的解析逻辑
    // LRC 标准 [mm:ss.xx] 中 xx 是百分秒（1/100秒），
    // 但 flutter_lyric 的 ParserLrc 将其当作毫秒解析，
    // 因此需将 xx * 10 转换为正确的毫秒值输出
    var sortedLyrics = allTimestamps
        .map((entry) =>
            "[${_centisecondsToMilliseconds(entry['timestamp']!)}]${entry['text']}")
        .toList()
        .join('\n');
    // 在歌词开头插入一个空行占位，时间范围为 [0, 首行实际开始时间)
    // 解决 flutter_lyric 的 getCurrentLine 在 progress=0 时默认选中第一行的问题
    return '[00:00.000]\n$sortedLyrics';
  }

  /// 将 [mm:ss.xx] / [mm:ss.xxx] 统一转换为毫秒格式 [mm:ss.xxx]
  /// 例如：[00:08.48] → [00:08.480]，[00:08.480] 保持不变
  String _centisecondsToMilliseconds(String timestamp) {
    final parts = timestamp.split('.');
    if (parts.length != 2) return timestamp;
    final String fraction = parts[1];
    final int ms;
    if (fraction.length >= 3) {
      // 已是毫秒格式，直接取前 3 位
      ms = int.parse(fraction.substring(0, 3));
    } else {
      // 百分秒转为毫秒
      final centiseconds =
          int.parse(fraction.padRight(2, '0').substring(0, 2));
      ms = centiseconds * 10;
    }
    return '${parts[0]}.${ms.toString().padLeft(3, '0')}';
  }

  /// 将时间戳 [mm:ss.xx] / [mm:ss.xxx] 解析为毫秒数，用于精确排序
  int _parseTimestampToMs(String timestamp) {
    final parts = timestamp.split(':');
    final minutes = int.parse(parts[0]);
    final secParts = parts[1].split('.');
    final seconds = int.parse(secParts[0]);
    final String fraction = secParts.length > 1 ? secParts[1] : '';
    final int fractionMs;
    if (fraction.length >= 3) {
      fractionMs = int.parse(fraction.substring(0, 3));
    } else {
      fractionMs =
          int.parse(fraction.padRight(2, '0').substring(0, 2)) * 10;
    }
    return (minutes * 60 + seconds) * 1000 + fractionMs;
  }

  void refreshLyric() {
    lyricUI = LyricUI.clone(lyricUI);
  }

  @override
  void dispose() {
    super.dispose();
  }
}
