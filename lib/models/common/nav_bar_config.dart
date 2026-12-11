import 'package:PiliPlus/models/common/enum_with_label.dart';
import 'package:PiliPlus/pages/dynamics/view.dart';
import 'package:PiliPlus/pages/zhizhi/zz_home_page.dart';
import 'package:PiliPlus/pages/zhizhi/zz_mine_page.dart';
import 'package:material_ui/material_ui.dart';

enum NavigationBarType implements EnumWithLabel {
  home(
    '播放',
    Icon(Icons.play_circle_outline_rounded),
    Icon(Icons.play_circle_fill_rounded),
    ZzHomePage(),
  ),
  dynamics(
    '动态',
    Icon(Icons.dynamic_feed_outlined),
    Icon(Icons.dynamic_feed_rounded),
    DynamicsPage(),
  ),
  mine(
    '我的',
    Icon(Icons.person_outline_rounded),
    Icon(Icons.person_rounded),
    ZzMinePage(),
  ),
  ;

  @override
  final String label;
  final Icon icon;
  final Icon selectIcon;
  final Widget page;

  const NavigationBarType(this.label, this.icon, this.selectIcon, this.page);
}
