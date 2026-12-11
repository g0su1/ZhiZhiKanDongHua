import 'package:PiliPlus/pages/zhizhi/zz_data.dart';
import 'package:PiliPlus/pages/zhizhi/zz_pin.dart';
import 'package:PiliPlus/pages/zhizhi/zz_service.dart';
import 'package:PiliPlus/pages/zhizhi/zz_settings.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 我的：游客模式 + 基础设置。没有登录、历史、订阅、缓存视频。
class ZzMinePage extends StatefulWidget {
  const ZzMinePage({super.key});

  @override
  State<ZzMinePage> createState() => _ZzMinePageState();
}

class _ZzMinePageState extends State<ZzMinePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  String _cacheSize = '计算中…';

  @override
  void initState() {
    super.initState();
    ZzSettings.ensureLoaded();
    _loadCacheSize();
  }

  Future<void> _checkServer() => ZzService.refreshBlockServerStatus();

  Future<void> _editServer() async {
    final res = await showDialog<({String server, String message})>(
      context: context,
      builder: (context) => _ServerDialog(initial: ZzSettings.blockServer.value),
    );
    if (res == null) return;
    ZzService.blockServerStatus.value = (ok: true, message: res.message);
    SmartDialog.showToast('已保存，${res.message}');
  }

  Future<void> _loadCacheSize() async {
    final size = await CacheManager.loadApplicationCache();
    if (!mounted) return;
    setState(() => _cacheSize = _formatSize(size));
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  Future<void> _pickDefaultMinutes() async {
    final current = ZzSettings.defaultMinutes;
    final res = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('默认观看时长'),
        children: [
          for (final minutes in ZzSettings.durations)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(minutes),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        zzDurationLabel(minutes),
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                    if (minutes == current)
                      Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (res == null) return;
    await ZzSettings.setDefaultMinutes(res);
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _editDurations() async {
    final res = await _showListEditor(
      title: '观看时长选项',
      hint: '输入分钟数，比如 20',
      numeric: true,
      initial: ZzSettings.durations.map((e) => '$e').toList(),
    );
    if (res == null) return;
    await ZzSettings.setDurations(res.map(int.parse).toList());
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _editCategories() async {
    final res = await _showListEditor(
      title: '内容选项',
      hint: '输入动画片名字，比如 猫和老鼠',
      numeric: false,
      initial: List.of(ZzSettings.categories),
    );
    if (res == null) return;
    await ZzSettings.setCategories(res);
    if (!mounted) return;
    setState(() {});
  }

  Future<List<String>?> _showListEditor({
    required String title,
    required String hint,
    required bool numeric,
    required List<String> initial,
    bool allowEmpty = false,
  }) {
    return showDialog<List<String>>(
      context: context,
      builder: (context) => _ListEditorDialog(
        title: title,
        hint: hint,
        numeric: numeric,
        initial: initial,
        allowEmpty: allowEmpty,
      ),
    );
  }

  Future<void> _pickFilterLevel() async {
    final current = ZzSettings.filterLevel.value;
    final res = await showDialog<ZzFilterLevel>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('过滤强度'),
        children: [
          for (final level in ZzFilterLevel.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(level),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            level.label,
                            style: const TextStyle(fontSize: 16),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            level.desc,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (level == current)
                      Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (res == null) return;
    await ZzSettings.setFilterLevel(res);
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _editBlockWords() async {
    final res = await _showListEditor(
      title: '屏蔽词',
      hint: '标题里带这些词就不显示，比如 解说',
      numeric: false,
      initial: List.of(ZzSettings.blockWords),
      allowEmpty: true,
    );
    if (res == null) return;
    await ZzSettings.setBlockWords(res);
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _editAllowWords() async {
    final res = await _showListEditor(
      title: '放行词',
      hint: '带这些词的先留下，比如 集锦',
      numeric: false,
      initial: List.of(ZzSettings.allowWords),
      allowEmpty: true,
    );
    if (res == null) return;
    await ZzSettings.setAllowWords(res);
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _pickSkipCategories() async {
    final selected = Set<String>.of(ZzSettings.skipCategories);
    final res = await showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('跳过哪些片段'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final entry in zzSkipCategoryLabels.entries)
                  CheckboxListTile(
                    value: selected.contains(entry.key),
                    title: Text(entry.value),
                    contentPadding: EdgeInsets.zero,
                    onChanged: (checked) => setDialogState(() {
                      if (checked == true) {
                        selected.add(entry.key);
                      } else {
                        selected.remove(entry.key);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(selected),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (res == null || res.isEmpty) return;
    await ZzSettings.setSkipCategories(res.toList());
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _editPin() async {
    final res = await showChangePinDialog(context);
    if (res == null) return;
    await ZzSettings.setPin(res);
    if (!mounted) return;
    SmartDialog.showToast('密码已修改，下次进「我的」用新密码');
  }

  Future<void> _clearCache() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清理临时文件'),
        content: const Text('只会清掉看视频产生的临时文件，不影响其他设置。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await CacheManager.clearLibraryCache();
    await _loadCacheSize();
    SmartDialog.showToast('已清理');
  }

  void _showAbout() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('关于'),
        content: const Text(
          '知知要看动画片  v0.1.2\n\n'
          '给小朋友看动画片用的小工具：先定好看多久、看什么，'
          '到时间就停下来休息一下。\n\n'
          '空降助手可以换成自建服务器，在「我的 → 播放」里改地址。\n\n'
          '每次打开 App 都要输 6 位密码，默认 123456，可在「修改密码」里改。\n\n'
          '视频内容来自哔哩哔哩，本应用不存储任何视频。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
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
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    Icons.child_care_rounded,
                    size: 36,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '游客模式',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '不用登录，想看就看',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 28),
            Text(
              '观看设置',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            _Card(
              children: [
                _Row(
                  icon: Icons.timer_outlined,
                  title: '默认观看时长',
                  trailing: zzDurationLabel(ZzSettings.defaultMinutes),
                  onTap: _pickDefaultMinutes,
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                _Row(
                  icon: Icons.list_alt_rounded,
                  title: '观看时长选项',
                  trailing: ZzSettings.durations
                      .map((e) => '$e')
                      .join(' / '),
                  onTap: _editDurations,
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                _Row(
                  icon: Icons.movie_outlined,
                  title: '内容选项',
                  trailing: ZzSettings.categories.join(' / '),
                  onTap: _editCategories,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              '内容过滤',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            _Card(
              children: [
                _Row(
                  icon: Icons.filter_alt_outlined,
                  title: '过滤强度',
                  trailing: ZzSettings.filterLevel.value.label,
                  onTap: _pickFilterLevel,
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                _Row(
                  icon: Icons.block_outlined,
                  title: '屏蔽词',
                  trailing: '${ZzSettings.blockWords.length} 个词',
                  onTap: _editBlockWords,
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                _Row(
                  icon: Icons.check_circle_outline_rounded,
                  title: '放行词',
                  trailing: ZzSettings.allowWords.join(' / '),
                  onTap: _editAllowWords,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              '播放',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            _Card(
              children: [
                _SwitchRow(
                  icon: Icons.fast_forward_rounded,
                  title: '空降助手',
                  subtitle: '自动跳过片头片尾和广告，跳过的不算观看时长',
                  value: ZzSettings.skipSegments.value,
                  onChanged: (value) async {
                    await ZzSettings.setSkipSegments(value);
                    if (!mounted) return;
                    setState(() {});
                  },
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                _Row(
                  icon: Icons.dns_outlined,
                  title: '服务器地址',
                  trailing: ZzSettings.blockServer.value,
                  onTap: _editServer,
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                Obx(
                  () => _StatusRow(
                    icon: Icons.monitor_heart_outlined,
                    title: '服务器状态',
                    checking: ZzService.blockServerChecking.value,
                    ok: ZzService.blockServerStatus.value?.ok,
                    hint: ZzService.blockServerStatus.value?.message,
                    onTap: _checkServer,
                  ),
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                _Row(
                  icon: Icons.playlist_remove_rounded,
                  title: '跳过的片段',
                  trailing: ZzSettings.skipCategories
                      .map((e) => zzSkipCategoryLabels[e] ?? e)
                      .join(' / '),
                  onTap: _pickSkipCategories,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              '其他',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            _Card(
              children: [
                _Row(
                  icon: Icons.password_rounded,
                  title: '修改密码',
                  trailing: '6 位数字',
                  onTap: _editPin,
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                _Row(
                  icon: Icons.cleaning_services_outlined,
                  title: '清理临时文件',
                  trailing: _cacheSize,
                  onTap: _clearCache,
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: theme.colorScheme.outlineVariant,
                ),
                _Row(
                  icon: Icons.info_outline_rounded,
                  title: '关于',
                  trailing: 'v0.1.2',
                  onTap: _showAbout,
                ),
              ],
            ),
            const SizedBox(height: 32),
            Center(
              child: Text(
                '视频内容来自哔哩哔哩',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          children: [
            Icon(icon, size: 22, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17),
              ),
            ),
            if (trailing case final trailing?)
              Flexible(
                child: Text(
                  trailing,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// 带颜色的状态行：正常 / 异常 / 检查中，点一下重新测
class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.title,
    required this.checking,
    required this.ok,
    required this.onTap,
    this.hint,
  });

  final IconData icon;
  final String title;
  final bool checking;
  final bool? ok;
  final String? hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, color) = checking
        ? ('检查中…', theme.colorScheme.onSurfaceVariant)
        : switch (ok) {
            null => ('——', theme.colorScheme.onSurfaceVariant),
            true => ('正常', theme.colorScheme.primary),
            false => ('异常', theme.colorScheme.error),
          };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          children: [
            Icon(icon, size: 22, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17),
                  ),
                  // 异常时把原因也写出来，家长才知道该改地址还是重试
                  if (!checking && ok == false && (hint ?? '').isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      hint!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (checking)
              SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(width: 6),
            Icon(
              Icons.refresh_rounded,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17),
                  ),
                  if (subtitle case final subtitle?) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// 一个极简的列表编辑器：改文字 / 加一项 / 删一项
class _ListEditorDialog extends StatefulWidget {
  const _ListEditorDialog({
    required this.title,
    required this.hint,
    required this.numeric,
    required this.initial,
    this.allowEmpty = false,
  });

  final String title;
  final String hint;
  final bool numeric;
  final List<String> initial;

  /// 屏蔽词/放行词允许清空（清空 = 不按这类词筛）
  final bool allowEmpty;

  @override
  State<_ListEditorDialog> createState() => _ListEditorDialogState();
}

class _ListEditorDialogState extends State<_ListEditorDialog> {
  late final List<String> _items = List.of(widget.initial);
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    if (widget.numeric) {
      final value = int.tryParse(text);
      if (value == null || value <= 0 || value > 24 * 60) {
        setState(() => _error = '填 1~1440 之间的分钟数');
        return;
      }
      if (_items.contains('$value')) {
        setState(() => _error = '已经有这一项了');
        return;
      }
      _items.add('$value');
    } else {
      if (text.length > 20) {
        setState(() => _error = '名字短一点，20 字以内');
        return;
      }
      if (_items.contains(text)) {
        setState(() => _error = '已经有这一项了');
        return;
      }
      _items.add(text);
    }
    _controller.clear();
    setState(() => _error = null);
  }

  void _save() {
    if (_items.isEmpty && !widget.allowEmpty) {
      setState(() => _error = '至少要留一项');
      return;
    }
    Navigator.of(context).pop(_items);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.numeric
                                ? zzDurationLabel(int.parse(_items[i]))
                                : _items[i],
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                        IconButton(
                          tooltip: '删掉',
                          onPressed: () => setState(() => _items.removeAt(i)),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    keyboardType: widget.numeric ? TextInputType.number : null,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      hintText: widget.hint,
                      errorText: _error,
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: '添加',
                  onPressed: _add,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}

/// 改空降助手服务器：先测通，通了才存，不通留在这里重试或改地址
class _ServerDialog extends StatefulWidget {
  const _ServerDialog({required this.initial});

  final String initial;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  bool _checking = false;
  bool? _ok;
  String _message = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_checking) return;
    final server = ZzSettings.normalizeBlockServer(_controller.text);
    if (server == null) {
      setState(() {
        _ok = false;
        _message = '地址格式不对，比如 192.168.1.8:8080';
      });
      return;
    }
    setState(() {
      _checking = true;
      _ok = null;
      _message = '正在连接服务器…';
    });
    final res = await ZzService.probeBlockServer(server);
    if (!mounted) return;
    if (!res.ok) {
      // 连不上就不保存，留在这里让用户重试或换个地址
      setState(() {
        _checking = false;
        _ok = false;
        _message = '${res.message}，可以重试或改个地址';
      });
      return;
    }
    await ZzSettings.setBlockServer(server);
    if (!mounted) return;
    Navigator.of(context).pop((server: server, message: res.message));
  }

  void _reset() {
    _controller.text = ZzSettings.defaultBlockServer;
    setState(() {
      _ok = null;
      _message = '已填回官方服务器，点「检查并保存」确认';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (_ok) {
      true => theme.colorScheme.primary,
      false => theme.colorScheme.error,
      null => theme.colorScheme.onSurfaceVariant,
    };
    return AlertDialog(
      title: const Text('空降助手服务器'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              enabled: !_checking,
              decoration: const InputDecoration(
                hintText: '192.168.1.8:8080',
                labelText: '服务器地址',
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 10),
            Text(
              '填自建的空降助手服务地址，不写 http 时：ip 走 http，域名走 https。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_message.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_checking)
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  else
                    Icon(
                      _ok == true
                          ? Icons.check_circle_rounded
                          : Icons.error_outline_rounded,
                      size: 16,
                      color: color,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _message,
                      style: theme.textTheme.bodySmall?.copyWith(color: color),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _checking ? null : _reset,
          child: const Text('重置'),
        ),
        TextButton(
          onPressed: _checking ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _checking ? null : _submit,
          child: Text(_checking ? '检查中' : '检查并保存'),
        ),
      ],
    );
  }
}
