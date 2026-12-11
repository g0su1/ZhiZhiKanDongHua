import 'dart:math';

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/pages/zhizhi/zz_data.dart';
import 'package:PiliPlus/pages/zhizhi/zz_player_page.dart';
import 'package:PiliPlus/pages/zhizhi/zz_service.dart';
import 'package:PiliPlus/pages/zhizhi/zz_settings.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum _ZzStep { duration, category, ultraman, results }

/// 播放页（首页）：你要看多久 -> 你要看什么 -> 挑视频
class ZzHomePage extends StatefulWidget {
  const ZzHomePage({super.key});

  @override
  State<ZzHomePage> createState() => _ZzHomePageState();
}

class _ZzHomePageState extends State<ZzHomePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  _ZzStep _step = _ZzStep.duration;

  int? _minutes;

  String? _category;
  String? _sub;
  String? _keyword;

  /// 判定相关性用的名字（界面上也显示它，别把「儿童动画」标签露给小朋友）
  String? _mustMatch;

  List<ZzVideoItem>? _videos;
  bool _loading = false;
  String? _error;

  /// 「这批都看过了」这类温和提示，和搜索失败区分开
  String? _notice;

  // 分页：下滑加载更多 + 换一批
  final ScrollController _scrollCtrl = ScrollController();
  int _page = 1;
  int _orderIndex = 0;
  bool _loadingMore = false;
  bool _hasMore = true;

  String get _order => ZzService.orders[_orderIndex % ZzService.orders.length];

  @override
  void initState() {
    super.initState();
    ZzSettings.ensureLoaded();
    _scrollCtrl.addListener(_onScroll);
    // 「我的」里设过默认时长的话，先把那项选中
    _minutes = ZzSettings.defaultMinutes;
    // 在「我的」里删掉了当前选中项时，及时纠正过来
    ever(ZzSettings.durations, (list) {
      if (_minutes == null || !list.contains(_minutes)) {
        setState(() => _minutes = list.isEmpty ? null : list.first);
      }
    });
    ever(ZzSettings.categories, (list) {
      final category = _category;
      if (category != null &&
          category != zzCategoryUltraman &&
          !list.contains(category)) {
        setState(() => _category = null);
      }
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final max = _scrollCtrl.position.maxScrollExtent;
    // 离底部还有 200px 就提前加载，滑起来不断档
    if (max - _scrollCtrl.position.pixels < 200) _loadMore();
  }

  void _goDuration(int minutes) {
    setState(() {
      _minutes = minutes;
      _step = _ZzStep.category;
    });
  }

  void _goCategory(String category) {
    setState(() {
      _category = category;
      _sub = null;
      _keyword = null;
      _step = category == zzCategoryUltraman
          ? _ZzStep.ultraman
          : _ZzStep.results;
    });
    if (category != zzCategoryUltraman) {
      _search(zzSearchKeyword(category), mustMatch: category);
    }
  }

  void _goUltraman(String name) {
    setState(() {
      _sub = name;
      _step = _ZzStep.results;
    });
    // 按「迪迦奥特曼」这样的具体名字搜，别再拿「奥特曼」搜一遍
    _search(zzSearchKeyword(zzCategoryUltraman, sub: name), mustMatch: name);
  }

  Future<void> _goCustom(String title) async {
    final text = (await _askText(title))?.trim();
    if (text == null || text.isEmpty) return;
    final fromCategoryStep = _step == _ZzStep.category;
    if (fromCategoryStep) {
      _category = text;
      _sub = null;
    } else {
      _sub = text;
    }
    setState(() => _step = _ZzStep.results);
    _search(
      fromCategoryStep
          ? zzSearchKeyword(text)
          : zzSearchKeyword(zzCategoryUltraman, sub: text),
      mustMatch: text,
    );
  }

  Future<String?> _askText(String title) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            hintText: '想看的名字，比如：猫和老鼠',
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('搜一下'),
          ),
        ],
      ),
    );
  }

  Future<void> _search(String keyword, {String? mustMatch}) async {
    _keyword = keyword;
    _mustMatch = mustMatch ?? keyword;
    _page = 1;
    _hasMore = true;
    _loadingMore = false;
    setState(() {
      _loading = true;
      _error = null;
      _notice = null;
      _videos = null;
    });
    try {
      final list = await ZzService.searchVideos(
        keyword,
        mustMatch: _mustMatch,
        page: _page,
        order: _order,
      );
      if (!mounted) return;
      ZzService.markShown(list.map((e) => e.bvid));
      setState(() {
        _videos = list;
        _loading = false;
        if (list.isEmpty) _error = '没搜到合适给小朋友看的视频，换个词试试';
      });
    } catch (e) {
      if (!mounted) return;
      var message = e is ZzException ? e.message : '搜索失败，请重试';
      if (message.contains('风控') || message.contains('412')) {
        message = '搜索被限制了一下，过会儿再点一次就好';
      }
      setState(() {
        _loading = false;
        _error = message;
      });
    }
  }

  Future<void> _loadMore() async {
    final videos = _videos;
    if (videos == null || _loading || _loadingMore || !_hasMore) return;
    final keyword = _keyword;
    if (keyword == null) return;
    _loadingMore = true;
    try {
      final next = await ZzService.searchVideos(
        keyword,
        mustMatch: _mustMatch,
        page: _page + 1,
        order: _order,
      );
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _page++;
        final seen = videos.map((e) => e.bvid).toSet();
        final added = next.where((e) => seen.add(e.bvid)).toList();
        videos.addAll(added);
        ZzService.markShown(added.map((e) => e.bvid));
        // 这一页全是重复的（或者已经到底）就别再往下拉了
        if (added.isEmpty) _hasMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _hasMore = false;
      });
    }
  }

  /// 换一批：换排序 / 换页去捞新的一批，整批替换掉当前列表
  ///
  /// 同一批不能有本次启动已经推荐过的视频（连点「换一批」不会看到重复），
  /// 捞不到新鲜的就再换一轮，最多试 4 次；关掉 app 后这个记录会清空，
  /// 所以下次打开允许重新出现。
  Future<void> _shuffle() async {
    final keyword = _keyword;
    if (keyword == null || _loading || _loadingMore) return;
    setState(() {
      _loading = true;
      _error = null;
      _notice = null;
      _videos = null;
      _hasMore = true;
    });

    final batch = <String, ZzVideoItem>{};
    var lastPage = _page;
    for (var attempt = 0; attempt < 4; attempt++) {
      // 前两轮仍用「综合」排序（和 B 站 App 一致），只换页码；
      // 综合翻不出新内容了，再换排序去捞
      if (attempt >= 2) _orderIndex++;
      final page = 1 + Random().nextInt(4);
      lastPage = page;
      try {
        final list = await ZzService.searchVideos(
          keyword,
          mustMatch: _mustMatch,
          page: page,
          order: _order,
        );
        for (final item in list) {
          if (ZzService.isShown(item.bvid)) continue;
          batch.putIfAbsent(item.bvid, () => item);
        }
      } catch (e) {
        if (attempt == 0 && batch.isEmpty) {
          if (!mounted) return;
          var message = e is ZzException ? e.message : '搜索失败，请重试';
          if (message.contains('风控') || message.contains('412')) {
            message = '搜索被限制了一下，过会儿再点一次就好';
          }
          setState(() {
            _loading = false;
            _error = message;
          });
          return;
        }
      }
      // 够一屏就不再继续请求了
      if (batch.length >= 8) break;
    }

    if (!mounted) return;
    final list = batch.values.toList();
    ZzService.markShown(batch.keys);
    setState(() {
      _videos = list;
      _page = lastPage;
      _loading = false;
      _notice = list.isEmpty ? '这次能搜到的都翻过一遍了\n过会儿再来试试' : null;
      // 空批次别让下滑再拉一次，白白多打一轮接口
      if (list.isEmpty) _hasMore = false;
    });
  }

  void _restart() {
    setState(() {
      _step = _ZzStep.duration;
      _minutes = ZzSettings.defaultMinutes;
      _category = null;
      _sub = null;
      _keyword = null;
      _mustMatch = null;
      _videos = null;
      _page = 1;
      _hasMore = true;
      _loadingMore = false;
      _error = null;
      _notice = null;
      _loading = false;
    });
  }

  void _back() {
    switch (_step) {
      case _ZzStep.duration:
        break;
      case _ZzStep.category:
        setState(() => _step = _ZzStep.duration);
      case _ZzStep.ultraman:
        setState(() => _step = _ZzStep.category);
      case _ZzStep.results:
        setState(() {
          _step = _category == zzCategoryUltraman
              ? _ZzStep.ultraman
              : _ZzStep.category;
        });
    }
  }

  void _openPlayer(List<ZzVideoItem> videos, int index) {
    final minutes = _minutes;
    if (minutes == null) return;
    Get.to(
      () => ZzPlayerPage(
        videos: videos,
        startIndex: index,
        limit: Duration(minutes: minutes),
        keyword: _mustMatch ?? _keyword ?? _category ?? '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  if (_step != _ZzStep.duration)
                    IconButton(
                      onPressed: _back,
                      icon: const Icon(Icons.arrow_back_ios_new_rounded),
                      tooltip: '上一步',
                    )
                  else
                    const SizedBox(width: 16),
                  const Expanded(
                    child: Text(
                      '知知要看动画片',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    onPressed: _restart,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: '重新选',
                  ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: switch (_step) {
                  _ZzStep.duration => _buildDuration(theme),
                  _ZzStep.category => _buildCategory(theme),
                  _ZzStep.ultraman => _buildUltraman(theme),
                  _ZzStep.results => _buildResults(theme),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 第一步：你要看多久 ───────────────────────────────
  Widget _buildDuration(ThemeData theme) {
    return _StepBody(
      key: const ValueKey('duration'),
      title: '你要看多久？',
      hint: '选一个时间，到点了就得休息一下',
      child: Obx(
        () => Column(
          children: [
            for (final minutes in ZzSettings.durations)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _BigOption(
                  label: zzDurationLabel(minutes),
                  selected: _minutes == minutes,
                  onTap: () => setState(() => _minutes = minutes),
                ),
              ),
          ],
        ),
      ),
      onNext: _minutes == null ? null : () => _goDuration(_minutes!),
    );
  }

  // ─── 第二步：你要看什么 ───────────────────────────────
  Widget _buildCategory(ThemeData theme) {
    return _StepBody(
      key: const ValueKey('category'),
      title: '你要看什么？',
      hint: '也可以自己输入想看的名字',
      child: Obx(
        () => Column(
          children: [
            for (final category in [zzCategoryUltraman, ...ZzSettings.categories])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _BigOption(
                  label: category,
                  selected: _category == category,
                  icon: category == zzCategoryUltraman
                      ? Icons.auto_awesome_outlined
                      : null,
                  onTap: () => setState(() => _category = category),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _BigOption(
                label: '自定义',
                selected: false,
                icon: Icons.edit_outlined,
                onTap: () => _goCustom('想看什么动画片？'),
              ),
            ),
          ],
        ),
      ),
      onNext: _category == null ? null : () => _goCategory(_category!),
    );
  }

  // ─── 2.1 奥特曼：你先看什么奥特曼 ─────────────────────
  Widget _buildUltraman(ThemeData theme) {
    return _StepBody(
      key: const ValueKey('ultraman'),
      title: '你想看哪个奥特曼？',
      hint: '挑一个最想看的，先看这个',
      child: Column(
        children: [
          for (final name in zzUltramen)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _BigOption(
                label: name,
                selected: _sub == name,
                onTap: () => setState(() => _sub = name),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _BigOption(
              label: '其他奥特曼',
              icon: Icons.edit_outlined,
              selected: _sub != null && !zzUltramen.contains(_sub),
              onTap: () => _goCustom('你想看哪个奥特曼？'),
            ),
          ),
        ],
      ),
      onNext: _sub == null ? null : () => _goUltraman(_sub!),
    );
  }

  // ─── 第三步：搜索结果 ─────────────────────────────────
  Widget _buildResults(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error case final error?) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                error,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _search(_keyword ?? '', mustMatch: _mustMatch),
                child: const Text('再试一次'),
              ),
            ],
          ),
        ),
      );
    }
    final videos = _videos ?? const <ZzVideoItem>[];
    final filterNote = switch (ZzSettings.filterLevel.value) {
      ZzFilterLevel.loose => '已筛掉不适合小朋友的内容',
      ZzFilterLevel.standard => '已筛掉真人带娃、解说、鬼畜等非正片内容',
      ZzFilterLevel.off => null,
    };
    return Column(
      key: const ValueKey('results'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '挑一个想看的吧',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '“${_mustMatch ?? _keyword}” · 每次 ${_minutes ?? 0} 分钟',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (filterNote != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        filterNote,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: _loadingMore ? null : _shuffle,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('换一批'),
              ),
            ],
          ),
        ),
        Expanded(
          child: videos.isEmpty
              ? _buildEmpty(theme)
              : ListView.separated(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: videos.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index == videos.length) return _buildFooter(theme);
                    return _VideoCard(
                      item: videos[index],
                      onTap: () => _openPlayer(videos, index),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// 列表空的时候：换一批翻不出新内容，别当成「搜索失败」吓人
  Widget _buildEmpty(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _notice ?? '没搜到合适给小朋友看的视频，换个词试试',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: _shuffle,
              child: const Text('换一批'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(ThemeData theme) {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: _hasMore
            ? TextButton(
                onPressed: _loadMore,
                child: const Text('下滑看更多'),
              )
            : TextButton.icon(
                onPressed: _shuffle,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('没有更多了，换一批试试'),
              ),
      ),
    );
  }
}


class _StepBody extends StatelessWidget {
  const _StepBody({
    super.key,
    required this.title,
    required this.hint,
    required this.child,
    required this.onNext,
  });

  final String title;
  final String hint;
  final Widget child;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  hint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                child,
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: SizedBox(
            height: 56,
            child: FilledButton(
              onPressed: onNext,
              child: const Text(
                '下一步',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BigOption extends StatelessWidget {
  const _BigOption({
    required this.label,
    required this.onTap,
    this.selected = false,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer
          : theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? theme.colorScheme.onPrimaryContainer
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (icon != null)
                Icon(
                  icon,
                  size: 22,
                  color: selected
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.item, required this.onTap});

  final ZzVideoItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  NetworkImgLayer(
                    src: item.cover,
                    width: 140,
                    height: 80,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  if (item.duration > 0)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          DurationUtils.formatDuration(item.duration),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.upName ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${NumUtils.numFormat(item.playCount)}播放',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
