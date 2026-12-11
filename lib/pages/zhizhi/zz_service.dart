import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/search/search_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/pages/zhizhi/zz_data.dart';
import 'package:PiliPlus/pages/zhizhi/zz_settings.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:dio/dio.dart';
import 'package:get/get.dart';

/// 搜索 + 取流。只做「给小朋友放得出来」这一件事，其余能力一律不接。
abstract final class ZzService {
  /// 最高按 1080P 取，低码率机器也扛得住
  static const int _maxQn = 80;

  static const int _avcCodecId = 7;

  static final Map<String, ZzSource> _sourceCache = {};

  static void clearCache() {
    _sourceCache.clear();
    _partCache.clear();
  }

  /// 本次启动后已经推荐给用户的视频
  ///
  /// 需求：同一个 app 进程里连点「换一批」不能推重复的；
  /// 关掉 app 再打开允许重复 —— 所以这里刻意只放内存、不落盘。
  static final Set<String> _shown = <String>{};

  static bool isShown(String bvid) => _shown.contains(bvid);

  static void markShown(Iterable<String> bvids) => _shown.addAll(bvids);

  /// 太短的片段（片花/预告/广告）直接不要
  static const Duration _minDuration = Duration(seconds: 60);

  /// 默认排序：空串 = 不带 order 参数 = B 站「综合」排序（按相关度）
  ///
  /// 之前用的 click（按播放量）是列表跑偏的主因：真人带娃视频动辄上百万播放，
  /// 会把二十几万播放的正片剪辑全压下去，和 B 站 App 看到的完全不一样。
  static const String orderDefault = '';

  /// 「换一批」时轮换的排序方式：综合 / 播放量 / 最新
  static const List<String> orders = [orderDefault, 'click', 'pubdate'];

  /// 搜索一页结果，并做两件事：
  /// 1. 只留下和 [mustMatch] 真相关的结果（搜迪迦就不会把别的奥特曼全塞进来）
  /// 2. 剔除不适合小朋友看的内容（规则见「我的 → 内容过滤」）
  ///
  /// [keyword] 是实际请求词（建议带上儿童向标签），[mustMatch] 是判定相关性的名字。
  /// [page] 从 1 开始，下滑加载更多时递增。
  static Future<List<ZzVideoItem>> searchVideos(
    String keyword, {
    String? mustMatch,
    int page = 1,
    String order = orderDefault,
  }) async {
    final name = (mustMatch == null || mustMatch.isEmpty) ? keyword : mustMatch;

    final collected = <ZzVideoItem>[];
    void take(List<ZzVideoItem> raw) {
      final seen = collected.map((e) => e.bvid).toSet();
      collected.addAll(_clean(raw).where((e) => seen.add(e.bvid)));
    }

    take(await _rawSearch(keyword, page: page, order: order));

    // 第一页加了儿童标签后「相关的结果」太少，就退回原词再搜一轮补充
    // （这里看的是相关条数，不是总条数：宁可少，也不能拿别的动画片凑数）
    if (page == 1 && _countRelated(collected, name) < 6 && keyword != name) {
      try {
        take(await _rawSearch(name, page: page, order: order));
      } catch (_) {
        // 第二轮失败就用第一轮的结果，别把已经拿到的东西也弄丢
      }
    }

    return _relateFirst(collected, name);
  }

  static Future<List<ZzVideoItem>> _rawSearch(
    String keyword, {
    int page = 1,
    String order = 'click',
  }) async {
    final res = await SearchHttp.searchByType<SearchVideoData>(
      searchType: SearchType.video,
      keyword: keyword,
      page: page,
      // click = 按播放量排序，也就是热度；换一批时轮换成 pubdate / scores
      order: order,
      onSuccess: (_) {},
    );
    switch (res) {
      case Success(:final response):
        final list = response.list;
        if (list == null || list.isEmpty) return const [];
        return list
            .map(ZzVideoItem.fromSearch)
            .whereType<ZzVideoItem>()
            .toList();
      case Error(:final errMsg):
        throw ZzException(errMsg ?? '搜索失败，请重试');
      case Loading():
        throw ZzException('搜索失败，请重试');
    }
  }

  /// 剔除太短的片段和不该给小朋友看的内容（规则见「我的 → 内容过滤」）
  static List<ZzVideoItem> _clean(List<ZzVideoItem> list) {
    final level = ZzSettings.filterLevel.value;
    final blocks = ZzSettings.blockWords;
    final allows = ZzSettings.allowWords;
    return list
        // duration 拿不到时先留着，别因为解析不出来就全筛没
        .where((e) => e.duration <= 0 || e.duration >= _minDuration.inSeconds)
        .where(
          (e) => !zzShouldBlock(
            e,
            level: level,
            blockWords: blocks,
            allowWords: allows,
          ),
        )
        .toList();
  }

  static int _countRelated(List<ZzVideoItem> list, String name) =>
      list.where((e) => zzIsRelated(e, name)).length;

  /// 和名字相关的排在前面，不相关的只用来兜底，不顶掉正主
  ///
  /// 组内尽量保持 B 站「综合」返回的顺序（那套排序已经很准），
  /// 只把「有明显正片特征」的往前挪、把「既短又不像正片」的沉底，
  /// 这样又贴近 App 的结果，又不会被片花占住前排。
  static List<ZzVideoItem> _relateFirst(List<ZzVideoItem> list, String name) {
    final related = <ZzVideoItem>[];
    final others = <ZzVideoItem>[];
    for (final item in list) {
      (zzIsRelated(item, name) ? related : others).add(item);
    }
    return [..._rankWithinGroup(related), ..._rankWithinGroup(others)];
  }

  /// 组内排序：正片信号多的在前，同分时保持原顺序（稳定）
  static List<ZzVideoItem> _rankWithinGroup(List<ZzVideoItem> group) {
    if (group.length < 2) return group;
    final indexed = group.asMap().entries.toList();
    indexed.sort((a, b) {
      final byWeight = _weight(b.value).compareTo(_weight(a.value));
      if (byWeight != 0) return byWeight;
      // 同权按原始下标，保证可预期（List.sort 不保证稳定）
      return a.key.compareTo(b.key);
    });
    return indexed.map((e) => e.value).toList();
  }

  /// 越像正片分越高；只是用来在同组内微调，不改分组
  static int _weight(ZzVideoItem item) {
    var score = item.positiveHits * 10;
    // 3 分钟以上更像正片/合集，1 分钟出头多半是片段
    if (item.duration >= 180) score += 3;
    if (item.duration >= 600) score += 3;
    return score;
  }

  /// 单独建一个 Dio 探活，不走内核那个：
  /// 那边带着 B 站 cookie，还挂了重试拦截器 —— cookie 不该发给用户自己填的地址，
  /// 失败也不该等三轮重试才给结果。
  static final Dio _probeDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      sendTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
      responseType: ResponseType.plain,
      validateStatus: (_) => true,
      headers: const {'accept': 'text/plain, application/json'},
    ),
  );

  /// 上一次探测的结果：null = 还没测过
  ///
  /// 放在这里而不是页面里，是因为页面在 IndexedStack 里开机就会建好，
  /// 不想在启动时白跑一次网络请求 —— 进「我的」时再测。
  static final Rx<({bool ok, String message})?> blockServerStatus = Rx(null);

  static final RxBool blockServerChecking = false.obs;

  static Future<void> refreshBlockServerStatus() async {
    if (blockServerChecking.value) return;
    blockServerChecking.value = true;
    try {
      blockServerStatus.value = await probeBlockServer(
        ZzSettings.blockServer.value,
      );
    } finally {
      blockServerChecking.value = false;
    }
  }

  /// 检查空降助手服务器是否可用（和真正取片段用的是同一个接口）
  static Future<({bool ok, String message})> probeBlockServer(
    String base,
  ) async {
    final url = '${base.replaceAll(RegExp(r'/+$'), '')}/api/status/uptime';
    final watch = Stopwatch()..start();
    try {
      final res = await _probeDio.get<String>(url);
      watch.stop();
      final code = res.statusCode ?? -1;
      final body = (res.data ?? '').trim();
      if (code == 200) {
        // 正常返回是一串数字（服务器已运行秒数）
        if (RegExp(r'^\d+(\.\d+)?$').hasMatch(body)) {
          return (ok: true, message: '连接正常 · ${watch.elapsedMilliseconds}ms');
        }
        return (ok: false, message: '连上了，但返回的不是空降助手数据');
      }
      if (code == 404) {
        return (ok: false, message: '连上了，但这里没有空降助手接口');
      }
      return (ok: false, message: '服务器返回 $code，重试或换个地址');
    } on DioException catch (e) {
      watch.stop();
      final timeout =
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout;
      return (ok: false, message: timeout ? '连接超时，检查 ip 和端口' : '连不上这个地址，检查 ip 和端口');
    } catch (_) {
      return (ok: false, message: '连不上这个地址，检查 ip 和端口');
    }
  }

  /// 向空降助手拉取这个视频要跳过的片段（片头/片尾/广告）
  ///
  /// 公益服务器偶尔不通是常态，拿不到就当没有，不能影响播放。
  static Future<List<ZzSkipSegment>> fetchSkipSegments({
    required String bvid,
    required int cid,
  }) async {
    try {
      final res = await SponsorBlock.getSkipSegments(bvid: bvid, cid: cid);
      if (res is! Success<List<SegmentItemModel>>) return const [];
      final enabled = ZzSettings.skipCategories.toSet();
      return res.response
          .where((e) => enabled.contains(e.category))
          .where((e) => e.segment.length == 2)
          .where((e) => e.segment[1] - e.segment[0] >= 1000)
          .map(
            (e) => ZzSkipSegment(
              start: e.segment[0],
              end: e.segment[1],
              category: e.category,
            ),
          )
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));
    } catch (_) {
      return const [];
    }
  }

  /// 分集列表，按集数从小到大
  ///
  /// B 站上「52 集合集」有两种形态，都要认：
  /// 1. 分 P（`pages`）：同一个 bvid，不同 cid
  /// 2. 合集（`ugc_season`）：每一集是独立视频，bvid 和 cid 都不一样
  /// 单集视频会返回只有一条的列表，也可能拿不到（网络抖动）——
  /// 拿不到就当单集播，不能因为分集信息失败连正片都不放。
  static final Map<String, List<ZzPart>> _partCache = {};

  static Future<List<ZzPart>> fetchParts(String bvid) async {
    final cached = _partCache[bvid];
    if (cached != null) return cached;
    final parts = await _fetchParts(bvid);
    _partCache[bvid] = parts;
    return parts;
  }

  static Future<List<ZzPart>> _fetchParts(String bvid) async {
    try {
      final res = await VideoHttp.videoIntro(bvid: bvid);
      if (res case Success(:final response)) {
        final fromPages = _partsFromPages(response);
        if (fromPages.length > 1) return fromPages;
        final fromSeason = _partsFromSeason(response);
        if (fromSeason.length > 1) return fromSeason;
        if (fromPages.isNotEmpty) return fromPages;
      }
    } catch (_) {
      // 详情拿不到就退回只认分 P 的老接口
    }
    return _partsFromPagelist(bvid);
  }

  static List<ZzPart> _partsFromPages(VideoDetailData data) {
    final pages = data.pages;
    if (pages == null || pages.isEmpty) return const [];
    final list = <ZzPart>[];
    for (var i = 0; i < pages.length; i++) {
      final cid = pages[i].cid;
      if (cid == null || cid <= 0) continue;
      list.add(
        ZzPart(
          cid: cid,
          index: list.length + 1,
          title: (pages[i].part ?? '').trim(),
          duration: Duration(seconds: pages[i].duration ?? 0),
        ),
      );
    }
    return list;
  }

  static List<ZzPart> _partsFromSeason(VideoDetailData data) {
    final sections = data.ugcSeason?.sections;
    if (sections == null || sections.isEmpty) return const [];
    final list = <ZzPart>[];
    for (final section in sections) {
      for (final episode in section.episodes ?? const <EpisodeItem>[]) {
        final cid = episode.cid ?? episode.page?.cid;
        if (cid == null || cid <= 0) continue;
        list.add(
          ZzPart(
            cid: cid,
            index: list.length + 1,
            title: (episode.title ?? '').trim(),
            duration: Duration(
              seconds: episode.arc?.duration ?? episode.page?.duration ?? 0,
            ),
            bvid: episode.bvid,
            aid: episode.aid ?? episode.arc?.aid,
          ),
        );
      }
    }
    return list;
  }

  static Future<List<ZzPart>> _partsFromPagelist(String bvid) async {
    try {
      final res = await Request().get(Api.ab2c, queryParameters: {'bvid': bvid});
      final data = res.data is Map ? res.data['data'] : null;
      if (res.data is Map && res.data['code'] == 0 && data is List) {
        final list = <ZzPart>[];
        for (final item in data) {
          if (item is! Map) continue;
          final cid = item['cid'];
          if (cid is! int || cid <= 0) continue;
          list.add(
            ZzPart(
              cid: cid,
              index: list.length + 1,
              title: (item['part'] as String?)?.trim() ?? '',
              duration: Duration(
                seconds: (item['duration'] as num?)?.toInt() ?? 0,
              ),
            ),
          );
        }
        return list;
      }
    } catch (_) {}
    return const [];
  }

  /// 取某个视频的可播放地址（附带 cid，投屏要用）
  ///
  /// [cid] 指定分 P；不传就是第一 P。分集播放时每集都要单独取流。
  static Future<ZzSource> resolve(String bvid, {int? cid}) {
    final key = cid == null ? bvid : '$bvid#$cid';
    final cached = _sourceCache[key];
    if (cached != null) return Future.value(cached);
    return _doResolve(bvid, cid).then((source) {
      _sourceCache[key] = source;
      return source;
    });
  }

  static Future<ZzSource> _doResolve(String bvid, int? cid) async {
    var target = cid;
    if (target == null) {
      final page = await SearchHttp.ab2cWithDimension(bvid: bvid);
      target = page?.cid;
    }
    if (target == null) {
      throw ZzException('拿不到这个视频的信息');
    }
    // 1080P 优先，拿不到就降档，尽量别让小朋友卡在“放不出来”
    String? lastErr;
    for (final (qn, tryLook) in const [(80, true), (64, false), (32, false)]) {
      final res = await VideoHttp.videoUrl(
        bvid: bvid,
        cid: target,
        qn: qn,
        tryLook: tryLook,
        videoType: VideoType.ugc,
      );
      switch (res) {
        case Success(:final response):
          final source = _pickSource(response, target);
          if (source != null) return source;
        case Error(:final errMsg):
          lastErr = errMsg;
        case Loading():
          break;
      }
    }
    throw ZzException(lastErr ?? '这个视频没有可播放的地址');
  }

  static ZzSource? _pickSource(PlayUrlModel data, int cid) {
    final dash = data.dash;
    final videos = dash?.video;
    if (videos != null && videos.isNotEmpty) {
      final candidates = videos.where((e) => e.quality.code <= _maxQn);
      final pool = candidates.isEmpty ? videos.toList() : candidates.toList();
      final avc = pool.where((e) => e.codecid == _avcCodecId).toList();
      final video = (avc.isEmpty ? pool : avc).reduce(
        (a, b) => a.quality.code >= b.quality.code ? a : b,
      );
      final audios = dash?.audio;
      final audio = (audios == null || audios.isEmpty)
          ? null
          : audios.reduce((a, b) => a.id >= b.id ? a : b);
      return ZzSource(
        video: VideoUtils.getCdnUrl(video.playUrls),
        audio: audio == null
            ? null
            : VideoUtils.getCdnUrl(audio.playUrls, isAudio: true),
        cid: cid,
      );
    }
    final durl = data.durl;
    if (durl != null && durl.isNotEmpty) {
      return ZzSource(
        video: VideoUtils.getCdnUrl(durl.first.playUrls),
        cid: cid,
      );
    }
    return null;
  }
}
