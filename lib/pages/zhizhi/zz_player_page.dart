import 'dart:async';

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/pages/zhizhi/zz_data.dart';
import 'package:PiliPlus/pages/zhizhi/zz_service.dart';
import 'package:PiliPlus/pages/zhizhi/zz_settings.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 儿童全屏播放页
///
/// - 直接横屏全屏，只有播放/暂停/退出/投屏
/// - 左上常驻片名，多 P 时左下给上一集/下一集
/// - 从第一条开始累计观看时长，一集放完接下一集、整部放完接下一条，到了时长就停
/// - 不放弹幕、评论、推荐
class ZzPlayerPage extends StatefulWidget {
  const ZzPlayerPage({
    super.key,
    required this.videos,
    required this.startIndex,
    required this.limit,
    this.keyword = '',
  });

  final List<ZzVideoItem> videos;
  final int startIndex;
  final Duration limit;
  final String keyword;

  @override
  State<ZzPlayerPage> createState() => _ZzPlayerPageState();
}

class _ZzPlayerPageState extends State<ZzPlayerPage>
    with WidgetsBindingObserver {
  Player? _player;
  VideoController? _videoController;
  final List<StreamSubscription> _subs = [];

  late int _index;
  bool _ready = false;
  bool _resolving = false;
  bool _ended = false;

  /// 到点后的第二屏：确认是否退出 app
  bool _exiting = false;
  bool _showOverlay = true;
  String? _error;
  int _token = 0;

  ZzSource? _source;

  /// 当前视频的分集列表（单 P 视频只有一条或为空）
  List<ZzPart> _parts = const [];

  /// 正在放第几集，从 0 开始
  int _partIndex = 0;

  /// 空降助手给的片头/片尾/广告片段，播放时自动跳过
  List<ZzSkipSegment> _segments = const [];

  /// 正在跳往的位置（毫秒）：跳过去的路上不计观看时长
  int _skipTargetMs = 0;

  final ValueNotifier<bool> _playing = ValueNotifier(false);
  final ValueNotifier<bool> _buffering = ValueNotifier(true);
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _duration = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> _watched = ValueNotifier(Duration.zero);

  DateTime _lastTick = DateTime.now();
  Timer? _limitTimer;
  Timer? _hideTimer;

  Duration get _remaining {
    final left = widget.limit - _watched.value;
    return left.isNegative ? Duration.zero : left;
  }

  ZzVideoItem? get _item =>
      widget.videos.isEmpty ? null : widget.videos[_index];

  ZzPart? get _part =>
      _partIndex >= 0 && _partIndex < _parts.length ? _parts[_partIndex] : null;

  /// 多 P 视频才有上一集/下一集
  bool get _hasParts => _parts.length > 1;

  String get _title => _item?.title ?? '';

  String? get _partLabel {
    if (!_hasParts) return null;
    final part = _part;
    final name = part?.title ?? '';
    return name.isEmpty
        ? '第 ${_partIndex + 1}/${_parts.length} 集'
        : '第 ${_partIndex + 1}/${_parts.length} 集 · $name';
  }

  @override
  void initState() {
    super.initState();
    _index = widget.videos.isEmpty
        ? 0
        : widget.startIndex.clamp(0, widget.videos.length - 1);
    WidgetsBinding.instance.addObserver(this);
    landscapeLeftMode();
    hideSystemBar();
    WakelockPlus.enable();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    final player = await Player.create(
      configuration: const PlayerConfiguration(),
    );
    final videoController = await VideoController.create(player);
    if (!mounted) {
      await player.dispose();
      return;
    }
    player
      ..setMediaHeader(userAgent: BrowserUa.pc, referer: HttpString.baseUrl)
      ..setPlaylistMode(PlaylistMode.single);
    _subs.addAll([
      player.stream.playing.listen((playing) {
        _playing.value = playing;
        _lastTick = DateTime.now();
        if (playing) _scheduleHide();
      }),
      player.stream.buffering.listen((buffering) {
        _buffering.value = buffering;
      }),
      player.stream.position.listen((position) {
        _position.value = position;
        _maybeSkip(position);
      }),
      player.stream.duration.listen((duration) {
        _duration.value = duration;
      }),
      player.stream.completed.listen((completed) {
        if (completed) _onCompleted();
      }),
      player.stream.error.listen((_) {
        if (!mounted || _ended) return;
        _fail('这条视频放不出来，换一条吧');
      }),
    ]);
    _player = player;
    _videoController = videoController;
    _lastTick = DateTime.now();
    _limitTimer = Timer.periodic(const Duration(milliseconds: 500), _tick);
    setState(() => _ready = true);
    await _playAt(_index);
  }

  /// 只统计「真正在播」的时间，缓冲、暂停都不算
  void _tick(Timer timer) {
    final now = DateTime.now();
    final delta = now.difference(_lastTick);
    _lastTick = now;
    if (_ended || !_playing.value) return;
    // 正片头/广告跳转途中：跳过去的这段内容不算看过了，不占时长
    if (_skipTargetMs > 0) {
      if (_position.value.inMilliseconds < _skipTargetMs) return;
      _skipTargetMs = 0;
    }
    _watched.value += delta;
    if (_watched.value >= widget.limit) {
      _finish();
    }
  }

  Future<void> _playAt(int index, {int? partIndex}) async {
    final player = _player;
    if (player == null || _ended) return;
    final token = ++_token;
    setState(() {
      _index = index;
      _partIndex = partIndex ?? 0;
      _parts = const [];
      _resolving = true;
      _error = null;
      _source = null;
    });
    _position.value = Duration.zero;
    _duration.value = Duration.zero;
    _segments = const [];
    _skipTargetMs = 0;
    await player.pause();
    try {
      // 先看这个视频有没有分集：有就按这一集的 cid 取流
      List<ZzPart> parts = const [];
      try {
        parts = await ZzService.fetchParts(widget.videos[index].bvid);
      } catch (_) {
        // 分集信息拿不到就当单 P 播，别连正片都不放
      }
      if (!mounted || token != _token || _ended) return;
      // 没指定第几集时：点开的若是合集里的某一集，就从那一集开始，不要从头播
      var start = partIndex ?? 0;
      if (partIndex == null && parts.length > 1) {
        final current = widget.videos[index].bvid;
        final hit = parts.indexWhere((e) => e.bvid == current);
        if (hit > 0) start = hit;
      }
      final safePart = parts.isEmpty
          ? 0
          : start.clamp(0, parts.length - 1);
      setState(() {
        _parts = parts;
        _partIndex = safePart;
      });
      // 合集里每集是独立视频，得用它自己的 bvid 取流
      final part = parts.isEmpty ? null : parts[safePart];
      final bvid = part?.bvid ?? widget.videos[index].bvid;
      final source = await ZzService.resolve(bvid, cid: part?.cid);
      if (!mounted || token != _token || _ended) return;
      _source = source;
      String url = source.video;
      if (source.audio case final audio? when audio.isNotEmpty) {
        // 与 PiliPlus 一致：用 edl 把 DASH 的音视频合成一个媒体
        url =
            'edl://!no_chapters;%${url.length}%$url;'
            '!new_stream;!no_chapters;%${audio.length}%$audio';
      }
      await player.open(Media(url), play: true);
      if (!mounted || token != _token) return;
      setState(() => _resolving = false);
      // 空降助手：和播放并行去查，查到了就自动跳
      _loadSegments(token, bvid, source.cid);
    } catch (e) {
      if (!mounted || token != _token) return;
      _fail(e is ZzException ? e.message : '这条视频放不出来，换一条吧');
    }
  }

  /// 上一集 / 下一集：只在同一个视频的分集之间走
  void _prevPart() {
    if (_partIndex <= 0) return;
    _playAt(_index, partIndex: _partIndex - 1);
  }

  void _nextPart() {
    if (_partIndex + 1 >= _parts.length) return;
    _playAt(_index, partIndex: _partIndex + 1);
  }

  Future<void> _loadSegments(int token, String bvid, int cid) async {
    if (!ZzSettings.skipSegments.value) return;
    final list = await ZzService.fetchSkipSegments(bvid: bvid, cid: cid);
    if (!mounted || token != _token || _ended || list.isEmpty) return;
    _segments = list;
    // 片段可能还没到（开头片头），先按当前位置补一次判断
    _maybeSkip(_position.value);
  }

  /// 落在片头/片尾/广告里就跳到结尾
  void _maybeSkip(Duration position) {
    final player = _player;
    if (player == null || _ended || _segments.isEmpty) return;
    final ms = position.inMilliseconds;
    for (final segment in _segments) {
      if (segment.skipped) continue;
      if (ms < segment.start) break;
      if (ms >= segment.end) continue;
      segment.skipped = true;
      _skipTargetMs = segment.end;
      player.seek(Duration(milliseconds: segment.end));
      SmartDialog.showToast('已跳过${segment.label}');
      break;
    }
  }

  void _fail(String message) {
    setState(() {
      _resolving = false;
      _error = message;
    });
  }

  void _onCompleted() {
    if (_ended) return;
    if (_remaining <= Duration.zero) {
      _finish();
      return;
    }
    if (widget.videos.isEmpty) return;
    // 有下一集就接着放下一集，整部放完才换列表里的下一条
    if (_partIndex + 1 < _parts.length) {
      _playAt(_index, partIndex: _partIndex + 1);
      return;
    }
    _playAt((_index + 1) % widget.videos.length);
  }

  void _finish() {
    if (_ended) return;
    _limitTimer?.cancel();
    _hideTimer?.cancel();
    _player?.pause();
    setState(() {
      _ended = true;
      _exiting = false;
      _showOverlay = false;
    });
  }

  void _togglePlay() {
    final player = _player;
    if (player == null) return;
    if (_playing.value) {
      player.pause();
    } else {
      player.play();
    }
    _scheduleHide();
  }

  void _toggleOverlay() {
    if (_ended) return;
    setState(() => _showOverlay = !_showOverlay);
    if (_showOverlay) _scheduleHide();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _playing.value && !_ended) {
        setState(() => _showOverlay = false);
      }
    });
  }

  Future<void> _cast() async {
    final source = _source;
    final item = widget.videos[_index];
    if (source == null) return;
    // 合集里每集是独立视频，投屏也要用它自己的 aid
    final aid = _part?.aid ?? item.aid;
    final title = _part?.title.isNotEmpty == true ? _part!.title : item.title;
    SmartDialog.showLoading();
    final res = await VideoHttp.tvPlayUrl(
      cid: source.cid,
      objectId: aid,
      playurlType: 1,
      qn: 80,
    );
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      final first = response.durl?.firstOrNull;
      if (first == null || first.playUrls.isEmpty) {
        SmartDialog.showToast('这条视频不支持投屏');
        return;
      }
      final url = VideoUtils.getCdnUrl(first.playUrls);
      final wasPlaying = _playing.value;
      await _player?.pause();
      // 投屏页在竖屏下更好操作
      await portraitUpMode();
      showSystemBar();
      await Get.toNamed(
        '/dlna',
        parameters: {'url': url, 'title': title},
      );
      if (!mounted) return;
      await landscapeLeftMode();
      hideSystemBar();
      if (wasPlaying && !_ended) _player?.play();
    } else {
      res.toast();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _player?.pause();
    }
  }

  @override
  void dispose() {
    _limitTimer?.cancel();
    _hideTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    for (final sub in _subs) {
      sub.cancel();
    }
    _player?.dispose();
    _playing.dispose();
    _buffering.dispose();
    _position.dispose();
    _duration.dispose();
    _watched.dispose();
    WakelockPlus.disable();
    if (Pref.horizontalScreen) {
      fullMode();
    } else {
      portraitUpMode();
    }
    showSystemBar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleOverlay,
              child: _buildVideo(),
            ),
          ),
          if (!_ended)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_showOverlay,
                child: AnimatedOpacity(
                  opacity: _showOverlay ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: _buildOverlay(context),
                ),
              ),
            ),
          if (_ended) Positioned.fill(child: _buildEnded(context)),
        ],
      ),
    );
  }

  /// 片名 + 第几集：跟着控制条一起显隐
  Widget _buildTitle() {
    const titleStyle = TextStyle(
      color: Colors.white,
      fontSize: 17,
      fontWeight: FontWeight.w600,
      shadows: [Shadow(blurRadius: 8, color: Colors.black87)],
    );
    final partLabel = _partLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: titleStyle,
        ),
        if (partLabel != null) ...[
          const SizedBox(height: 2),
          Text(
            partLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: Colors.white70,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildVideo() {
    final videoController = _videoController;
    if (!_ready || videoController == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white70),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.contain,
          child: SimpleVideo(controller: videoController),
        ),
        if (_resolving || _error != null)
          Container(
            color: Colors.black54,
            alignment: Alignment.center,
            child: _error == null
                ? const CircularProgressIndicator(color: Colors.white70)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error!,
                        style: const TextStyle(color: Colors.white, fontSize: 18),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton(
                            onPressed: () =>
                                _playAt(_index, partIndex: _partIndex),
                            child: const Text('重试'),
                          ),
                          const SizedBox(width: 12),
                          FilledButton(
                            onPressed: () => _onCompleted(),
                            child: const Text('下一条'),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ValueListenableBuilder<bool>(
          valueListenable: _buffering,
          builder: (context, buffering, _) {
            if (!buffering || _resolving || _error != null) {
              return const SizedBox.shrink();
            }
            return const Center(
              child: CircularProgressIndicator(color: Colors.white70),
            );
          },
        ),
      ],
    );
  }

  Widget _buildOverlay(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    const textStyle = TextStyle(
      color: Colors.white,
      shadows: [Shadow(blurRadius: 6, color: Colors.black54)],
    );
    return Stack(
      children: [
        Positioned(
          top: padding.top + 12,
          left: padding.left + 16,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.6,
            ),
            child: _buildTitle(),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 140,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: padding.top + 4,
          right: padding.right + 8,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton.icon(
                onPressed: Get.back,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.black38,
                ),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                label: const Text('退出'),
              ),
              const SizedBox(width: 10),
              ValueListenableBuilder<Duration>(
                valueListenable: _watched,
                builder: (context, _, _) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '还能看 ${DurationUtils.formatDuration(_remaining.inSeconds)}',
                    style: textStyle.copyWith(fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
        Center(
          child: ValueListenableBuilder<bool>(
            valueListenable: _playing,
            builder: (context, playing, _) => IconButton(
              onPressed: _togglePlay,
              iconSize: 56,
              style: IconButton.styleFrom(
                backgroundColor: Colors.black38,
                foregroundColor: Colors.white,
              ),
              icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
            ),
          ),
        ),
        // 有分集时，左下角给上一集/下一集
        if (_hasParts)
          Positioned(
            left: padding.left + 8,
            bottom: padding.bottom + 46,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _partButton(
                  icon: Icons.skip_previous_rounded,
                  label: '上一集',
                  enabled: _partIndex > 0,
                  onTap: _prevPart,
                ),
                const SizedBox(width: 8),
                _partButton(
                  icon: Icons.skip_next_rounded,
                  label: '下一集',
                  enabled: _partIndex + 1 < _parts.length,
                  onTap: _nextPart,
                ),
              ],
            ),
          ),
        Positioned(
          left: padding.left + 8,
          right: padding.right + 8,
          bottom: padding.bottom + 4,
          child: Row(
            children: [
              ValueListenableBuilder<Duration>(
                valueListenable: _position,
                builder: (context, position, _) => Text(
                  DurationUtils.formatDuration(position.inSeconds),
                  style: textStyle.copyWith(fontSize: 12),
                ),
              ),
              Expanded(
                child: ValueListenableBuilder<Duration>(
                  valueListenable: _position,
                  builder: (context, position, _) =>
                      ValueListenableBuilder<Duration>(
                        valueListenable: _duration,
                        builder: (context, duration, _) {
                          final max = duration.inMilliseconds.toDouble();
                          return SliderTheme(
                            data: SliderThemeData(
                              trackHeight: 2,
                              thumbShape: RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              activeTrackColor: Colors.white,
                              inactiveTrackColor: Colors.white24,
                              thumbColor: Colors.white,
                              overlayShape: SliderComponentShape.noOverlay,
                            ),
                            child: Slider(
                              value: max <= 0
                                  ? 0
                                  : position.inMilliseconds
                                        .clamp(0, max)
                                        .toDouble(),
                              max: max <= 0 ? 1 : max,
                              onChanged: max <= 0
                                  ? null
                                  : (value) {
                                      _player?.seek(
                                        Duration(milliseconds: value.round()),
                                      );
                                      _scheduleHide();
                                    },
                            ),
                          );
                        },
                      ),
                ),
              ),
              ValueListenableBuilder<Duration>(
                valueListenable: _duration,
                builder: (context, duration, _) => Text(
                  DurationUtils.formatDuration(duration.inSeconds),
                  style: textStyle.copyWith(fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: '投屏',
                onPressed: _cast,
                color: Colors.white,
                icon: const Icon(Icons.cast_rounded),
              ),
              IconButton(
                tooltip: '退出全屏',
                onPressed: Get.back,
                color: Colors.white,
                icon: const Icon(Icons.fullscreen_exit_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _partButton({
    required IconData icon,
    required String label,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return TextButton.icon(
      onPressed: enabled ? onTap : null,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white24,
        backgroundColor: Colors.black38,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        textStyle: const TextStyle(fontSize: 13),
      ),
      icon: Icon(icon, size: 20),
      label: Text(label),
    );
  }

  Widget _buildEnded(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: _exiting
                ? [
                    const Text(
                      '即将退出，欢迎下次观看！',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 40),
                    FilledButton(
                      onPressed: _exitApp,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 56,
                          vertical: 18,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('确认'),
                    ),
                  ]
                : [
                    const Text(
                      '时长到了哦，注意一下！！',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 40),
                    IconButton(
                      onPressed: () => setState(() => _exiting = true),
                      iconSize: 36,
                      style: IconButton.styleFrom(
                        foregroundColor: Colors.white38,
                      ),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ],
          ),
        ),
      ),
    );
  }

  /// 确认退出：停播 -> 转回竖屏 -> 还系统栏 -> 结束 app
  Future<void> _exitApp() async {
    _limitTimer?.cancel();
    _hideTimer?.cancel();
    await _player?.pause();
    await portraitUpMode();
    showSystemBar();
    SystemNavigator.pop();
  }
}
