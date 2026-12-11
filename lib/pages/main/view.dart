import 'dart:io';

import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/pages/main/controller.dart';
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
      _mainController.setIndex(0);
    } else if (Platform.isAndroid) {
      AndroidHelper.back();
    }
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
                onDestinationSelected: _mainController.setIndex,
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
