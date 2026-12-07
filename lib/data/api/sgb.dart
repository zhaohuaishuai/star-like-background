import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:m/data/api/common.dart';
import 'package:m/data/module/sgb_data.dart';
import 'package:m/data/module/shiji_type.dart';
import 'package:m/data/module/song.dart';

class SgbProvider extends CommonGetConnect {
  Future<String> getVersion() async {
    Response<dynamic> res = await get('/start/zanmei/version');
    return res.body['msg'];
  }

  Future<List<SgbData>> getSgbList() async {
    Response<dynamic> res = await get('/start/zanmei/sgbList',isCache: true);
    final List<dynamic> rows = res.body['rows'];
    return rows.map((json) => SgbData.fromJson(json)).toList();
  }

  Future<List<ShijiType>> getShijiType() async {
    Response<dynamic> res =
        await get('/start/shijidb/list?pageNum=1&pageSize=100&isUpper=1',isCache: true);
    final List<dynamic> rows = res.body['rows'];
    return rows.map((json) => ShijiType.fromJson(json)).toList();
  }

  /// 获取歌曲详情（含实时播放地址，不做缓存，避免链接更新后仍播放旧资源）
  Future<Song> getSgbDetail(String id) async {
    const String url = '/start/zanmei/sgb';
    debugPrint('【歌曲详情】发起请求 id=$id url=$url/$id isCache=false');

    Response<dynamic> res = await get('$url/$id', isCache: false);

    final dynamic body = res.body;
    final dynamic data = body is Map ? body['data'] : null;
    if (data is Map) {
      final dynamic dmturl = data['dmturl'];
      final dynamic lyric = dmturl is Map ? dmturl['lyric'] : null;
      final dynamic lrc = dmturl is Map ? dmturl['lrc'] : null;
      final dynamic assLyric = dmturl is Map ? dmturl['assLyric'] : null;
      debugPrint('【歌曲详情】响应 id=$id code=${body['code']} '
          'statusCode=${res.statusCode} title=${data['full_title']} '
          'dmturl字段=${dmturl is Map ? dmturl.keys.toList() : dmturl} '
          'lyric长度=${lyric?.toString().length ?? 0} '
          'lrc长度=${lrc?.toString().length ?? 0} '
          'assLyric长度=${assLyric?.toString().length ?? 0}');
    } else {
      debugPrint(
          '【歌曲详情】响应异常 id=$id code=${body is Map ? body['code'] : null} body=$body');
    }

    return Song.fromJson(data);
  }

  Future<List<Song>> searchByLryic(String keyword) async {
    Response<dynamic> res =
        await get('/start/zanmei/searchByLryic', query: {'keyword': keyword});
    final List<dynamic> rows = res.body['data'];
    return rows.map((json) => Song.fromJson(json)).toList();
  }

  /// 上报播放事件（开始/完成/中断）
  Future<void> reportPlayEvent(String songId, String eventType,
      {int? duration, int? playDuration}) async {
    await post('/start/zanmei/play/report', {
      'songId': songId,
      'eventType': eventType,
      'clientType': '2',
      'duration': duration,
      'playDuration': playDuration,
    });
  }
}
