import 'dart:io';

import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/zhizhi/zz_pin.dart';
import 'package:PiliPlus/pages/zhizhi/zz_service.dart';
import 'package:PiliPlus/pages/zhizhi/zz_settings.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 底栏只有「播放」和「我的」，进来默认在播放页
class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends PopScopeState<MainApp> {
  final _mainController = Get.put(MainController());

  @override
  bool get initCanPop => false;

  @override
  void dispose() {
    GStorage.close();
    super.dispose();
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    // 不在首页就先回首页，在首页再按一次才退出
    if (_mainController.selectedIndex.value != 0) {
      _lockMine();
      _mainController.setIndex(0);
    } else if (Platform.isAndroid) {
      AndroidHelper.back();
    }
  }

  /// 离开「我的」就重新锁上，免得小朋友接着点进去
  void _lockMine() => ZzLock.unlocked = false;

  Future<void> _onDestinationSelected(int index) async {
    final current = _mainController.selectedIndex.value;
    if (index == current) return;
    if (index != 0 && !ZzLock.unlocked) {
      // 进「我的」要过密码，取消了就留在当前页
      ZzSettings.ensureLoaded();
      final ok = await showPinDialog(context);
      if (ok != true) return;
      ZzLock.unlocked = true;
      // 进来顺手测一下空降助手服务器，家长一眼能看到通不通
      ZzService.refreshBlockServerStatus();
    } else if (index == 0) {
      _lockMine();
    }
    _mainController.setIndex(index);
  }

  @override
  Widget build(BuildContext context) {
    final pages = _mainController.navigationBars.map((e) => e.page).toList();
    return Obx(
      () => Material(
        child: Column(
          children: [
            Expanded(
              child: IndexedStack(
                index: _mainController.selectedIndex.value,
                children: pages,
              ),
            ),
            NavigationBarTheme(
              data: const NavigationBarThemeData(
                // 原来 68，按 3/4 收到 51；字号、图标保持原样，只压缩上下留白
                labelPadding: EdgeInsets.zero,
              ),
              child: NavigationBar(
                height: 51,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                selectedIndex: _mainController.selectedIndex.value,
                onDestinationSelected: _onDestinationSelected,
                destinations: _mainController.navigationBars
                    .map(
                      (e) => NavigationDestination(
                        label: e.label,
                        icon: e.icon,
                        selectedIcon: e.selectIcon,
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
