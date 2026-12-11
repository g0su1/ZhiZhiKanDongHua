import 'package:PiliPlus/pages/zhizhi/zz_settings.dart';
import 'package:material_ui/material_ui.dart';

/// 改密码：新密码 + 再输一次
Future<String?> showChangePinDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (context) => const _ChangePinDialog(),
  );
}

/// 启动时就要过的 6 位密码门
///
/// 只防小朋友自己打开 App 看，不是安全功能：
/// 密码明文存在本地，忘了就清应用数据恢复成 123456。
class ZzLockScreen extends StatefulWidget {
  const ZzLockScreen({super.key, required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  State<ZzLockScreen> createState() => _ZzLockScreenState();
}

class _ZzLockScreenState extends State<ZzLockScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    ZzSettings.ensureLoaded();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.length != 6) {
      setState(() => _error = '要输满 6 位数字');
      return;
    }
    if (!ZzSettings.verifyPin(text)) {
      _controller.clear();
      setState(() => _error = '密码不对，再试一次');
      return;
    }
    widget.onUnlocked();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDefault = ZzSettings.pin.value == ZzSettings.defaultPin;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_rounded,
                    size: 38,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  '知知要看动画片',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '输入密码才能打开',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 28),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  obscureText: true,
                  obscuringCharacter: '●',
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textInputAction: TextInputAction.done,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 26, letterSpacing: 14),
                  decoration: InputDecoration(
                    counterText: '',
                    errorText: _error,
                    hintText: '••••••',
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (value) {
                    // 输满就自动开门，少点一次
                    if (value.length == 6) _submit();
                  },
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Text('进入'),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  isDefault
                      ? '默认密码 123456，进「我的 → 修改密码」可以改'
                      : '忘记密码可以清除应用数据恢复默认',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChangePinDialog extends StatefulWidget {
  const _ChangePinDialog();

  @override
  State<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<_ChangePinDialog> {
  final TextEditingController _old = TextEditingController();
  final TextEditingController _first = TextEditingController();
  final TextEditingController _second = TextEditingController();

  /// false = 先验原密码，true = 再填新密码
  bool _changing = false;
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _verifyOld() {
    final text = _old.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(text)) {
      setState(() => _error = '原密码是 6 位数字');
      return;
    }
    if (!ZzSettings.verifyPin(text)) {
      _old.clear();
      setState(() => _error = '原密码不对，再试一次');
      return;
    }
    setState(() {
      _error = null;
      _changing = true;
    });
  }

  void _save() {
    final first = _first.text.trim();
    final second = _second.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(first)) {
      setState(() => _error = '新密码要 6 位数字');
      return;
    }
    if (first != second) {
      setState(() => _error = '两次输入不一样');
      return;
    }
    if (first == _old.text.trim()) {
      setState(() => _error = '新密码和原密码一样');
      return;
    }
    Navigator.of(context).pop(first);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('修改密码'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_changing) ...[
              TextField(
                controller: _old,
                autofocus: true,
                obscureText: true,
                obscuringCharacter: '●',
                keyboardType: TextInputType.number,
                maxLength: 6,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: '原密码',
                  counterText: '',
                  hintText: '默认 123456',
                  errorText: _error,
                ),
                onChanged: (value) {
                  if (value.length == 6) _verifyOld();
                },
                onSubmitted: (_) => _verifyOld(),
              ),
            ] else ...[
              TextField(
                controller: _first,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: '新密码',
                  counterText: '',
                  hintText: '6 位数字',
                ),
              ),
              TextField(
                controller: _second,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: '再输一次',
                  counterText: '',
                  errorText: _error,
                ),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 8),
              Text(
                '下次打开 App 用新密码进入。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        if (!_changing)
          FilledButton(onPressed: _verifyOld, child: const Text('下一步'))
        else ...[
          TextButton(
            onPressed: () => setState(() {
              _changing = false;
              _error = null;
            }),
            child: const Text('上一步'),
          ),
          FilledButton(onPressed: _save, child: const Text('保存')),
        ],
      ],
    );
  }
}
