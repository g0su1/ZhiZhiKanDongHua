import 'package:PiliPlus/pages/zhizhi/zz_settings.dart';
import 'package:material_ui/material_ui.dart';

/// 进「我的」要过的那道 6 位数字锁
///
/// 只防小朋友顺手点进设置把时长改回 30 分钟，不是安全功能：
/// 密码明文存在本地，忘了就清应用数据恢复成 123456。
abstract final class ZzLock {
  /// 本次进入「我的」是否已经解锁；离开就重新锁上
  static bool unlocked = false;
}

/// 要 6 位数字才能进「我的」
Future<bool?> showPinDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const _PinDialog(),
  );
}

/// 改密码：新密码 + 再输一次
Future<String?> showChangePinDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (context) => const _ChangePinDialog(),
  );
}

class _PinDialog extends StatefulWidget {
  const _PinDialog();

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check() {
    final text = _controller.text.trim();
    if (text.length != 6) {
      setState(() => _error = '要 6 位数字');
      return;
    }
    if (!ZzSettings.verifyPin(text)) {
      _controller.clear();
      setState(() => _error = '密码不对，再试一次');
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 还是默认密码时把提示写出来，不然第一次根本进不去
    final isDefault = ZzSettings.pin.value == ZzSettings.defaultPin;
    return AlertDialog(
      title: const Text('输入密码'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: true,
              obscuringCharacter: '●',
              keyboardType: TextInputType.number,
              maxLength: 6,
              textInputAction: TextInputAction.done,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, letterSpacing: 12),
              decoration: InputDecoration(
                counterText: '',
                errorText: _error,
                hintText: '••••••',
              ),
              onChanged: (value) {
                if (value.length == 6) _check();
              },
              onSubmitted: (_) => _check(),
            ),
            const SizedBox(height: 8),
            Text(
              isDefault ? '默认密码是 123456，可在「修改密码」里改' : '忘记密码可以清除应用数据恢复默认',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _check, child: const Text('确定')),
      ],
    );
  }
}

class _ChangePinDialog extends StatefulWidget {
  const _ChangePinDialog();

  @override
  State<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<_ChangePinDialog> {
  final TextEditingController _first = TextEditingController();
  final TextEditingController _second = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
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
    Navigator.of(context).pop(first);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('修改密码'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
