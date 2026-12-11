import 'package:PiliPlus/models/common/bar_hide_type.dart';
import 'package:PiliPlus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliPlus/models/common/msg/msg_unread_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 只有两个页面：播放（首页）和我的。
///
/// 原版里的动态、消息、搜索等入口全部不接，这里只保留切换 tab 需要的最小状态，
/// 其余字段为兼容设置页代码留在原地，均为空实现。
class MainController extends GetxController {
  final RxInt selectedIndex = 0.obs;

  final List<NavigationBarType> navigationBars = const [
    NavigationBarType.home,
    NavigationBarType.mine,
  ];

  late final PageController controller = PageController();

  final bool useBottomNav = true;
  final bool useSideBar = false;
  final bool mainTabBarView = false;
  final bool hideBottomBar = false;
  final bool enableMYBar = false;
  final bool floatingNavBar = false;
  final bool hideSideBarLabel = true;
  final bool optTabletNav = false;
  bool directExitOnBack = Pref.directExitOnBack;
  final BarHideType barHideType = Pref.barHideType;

  // 以下仅用于兼容设置页的读写，本应用不会进入这些页面
  final bool hasHome = false;
  final bool hasDyn = false;
  final RxInt dynCount = 0.obs;
  bool checkDynamic = false;
  int dynamicPeriod = 0;
  DynamicBadgeMode dynamicBadgeMode = DynamicBadgeMode.hidden;
  DynamicBadgeMode msgBadgeMode = DynamicBadgeMode.hidden;
  Set<MsgUnReadType> msgUnReadTypes = const {};

  late final AccountService accountService = Get.find<AccountService>();

  final RxnString msgUnReadCount = RxnString(null);
  int lastCheckUnreadAt = 0;

  RxDouble? barOffset;
  RxBool? showBottomBar;

  void setIndex(int index) {
    if (index == selectedIndex.value) return;
    feedBack();
    selectedIndex.value = index;
  }

  void toMinePage() {
    setIndex(navigationBars.indexOf(NavigationBarType.mine));
  }

  bool refreshRecommendations() => false;

  void setSearchBar() {}

  void checkUnread([bool shouldCheck = false]) {}

  void checkUnreadDynamic() {}

  void checkDefaultSearch([bool shouldCheck = false]) {}

  void getUnreadDynamic() {}

  Future<void> queryUnreadMsg([bool isChangeType = false]) async {}

  void clearUnreadMsg() {}

  void setDynCount([int count = 0]) {}

  void onChangeAccount(bool isLogin) {}
}
