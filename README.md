# 知知要看动画片

给小朋友看动画片用的小工具：**先定看多久、再看什么，到点必须停。**

基于 [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)（Flutter）的播放内核改造，独立包名与独立签名，与 PiliPlus 原版互不影响、可共存。

| 项 | 值 |
|---|---|
| 包名 | `com.zhizhi.donghua` |
| 版本 | `0.1.1`（versionCode 2） |
| 架构 | `arm64-v8a` only |
| 应用名 | 知知要看动画片 |

## 下载安装

推荐用 Komi Store：

1. 打开 Komi Store，搜索仓库 `g0su1/ZhiZhiKanDongHua`（或直接粘贴仓库链接）
2. 详情页会列出 Release 里的 APK，点安装

也可以直接下 Release 里的 `ZhiZhiKanDongHua-0.1.1-arm64-v8a.apk` 侧载。仅支持 64 位 ARM 设备（Android 6.0+）。

## 打开 App 要密码

启动先过一道 6 位数字门，输对了才进播放页，底栏和播放页都渲染不出来。

- 默认密码 `123456`，本地保存（Hive），不是安全功能，只防小朋友自己开 App 看
- 「我的 → 其他 → 修改密码」改密码：**先验证原密码**，再填两遍新密码（不能和原密码相同）
- 忘记密码：清除应用数据，密码恢复成 `123456`

## 播放流程（首页 = 播放页）

1. **你要看多久**：1 / 5 / 10 / 15 / 30 分钟（选项可在「我的」里改），下一步
2. **你要看什么**：奥特曼 / 小猪佩奇 / 西游记 / 葫芦娃 / 自定义输入，下一步
   2.1 选奥特曼时进入下级：迪迦、赛罗、泽塔、泰罗、雷欧，或输入其他奥特曼
3. 按名字从 B 站搜索，**用「综合」排序（相关度），和 B 站 App 搜索框一致**，点一条就开播
   - 下滑自动加载更多；「换一批」换页码/排序捞新内容，**同一次启动内不重复推荐**（关掉重开才允许重复）
   - 单条视频时长不够时，自动接列表里的下一条（列表走完再从头轮）
4. 播放页：直接横屏全屏，只保留播放 / 暂停 / 进度 / 退出 / 投屏；弹幕、评论、分集、推荐全部不接
5. 计时从真正开始播算起，暂停、缓冲、跳过的片头/广告都不计时
6. 到时长立即暂停 →「时长到了哦，注意一下！！」→ 点箭头 →「即将退出，欢迎下次观看！」→ 点「确认」退出 app

## 内容过滤（给小朋友用的底线）

搜索结果过三层筛，规则都能在「我的」里改：

- **分区**：生活 / 美食 / 动物圈 / 运动 / 汽车 / 时尚 / 搞笑 这些分区直接排除 —— 奥特曼正片只会在动画或影视区，而「带娃看奥特曼」基本都在生活区
- **硬屏蔽**（任何强度都拦）：恐怖、成人向、不良示范，以及亲子 / 带娃 / 玩具 / 拆卡 / 早教 / 吃播这类真人内容
- **软屏蔽**（可关）：解说、鬼畜、剪辑、游戏、测评等非正片；命中「放行词」（集锦 / 合集 / 战斗 / 正片…）则豁免，所以「奥特曼战斗集锦」不会被误杀

另有时长下限 60 秒（片花、预告先出局），以及「空降助手」自动跳过片头 / 片尾 / 广告（跳过的部分不计入观看时长）。

## 我的

游客模式，不登录、没有历史 / 订阅 / 缓存视频。只有基础设置：

- 默认观看时长、观看时长选项、内容选项（增删改，立刻同步到播放页）
- 内容过滤：过滤强度 / 屏蔽词 / 放行词
- 播放：空降助手开关、**服务器地址（可填自建服务的 ip:端口）**、服务器状态、跳过的片段类型
  - 改地址时先做连通性检查：正常才保存；连不上就留在对话框里，直接重试或换地址
  - 「服务器状态」行显示 正常 / 异常（带原因），点一下重新检测，进「我的」时也会自动测一次
- 修改密码（先验原密码）、清理临时文件、关于

## 构建

环境：Flutter 3.47.9、JDK 17、Android SDK 37、NDK。

签名文件不入库（`android/key.properties`、`*.jks` 已忽略），自己构建时先生成一份：

```bash
keytool -genkeypair -v -keystore android/zz-release.jks -keyalg RSA -keysize 2048 \
  -validity 10950 -alias zhizhi
cat > android/key.properties <<'EOF'
storePassword=你的密码
keyPassword=你的密码
keyAlias=zhizhi
storeFile=../zz-release.jks
EOF
```

然后：

```bash
export JAVA_HOME=/path/to/jdk17
export ANDROID_HOME=/path/to/android-sdk
flutter pub get
flutter build apk --release --target-platform android-arm64
```

> 依赖注意：`material_ui` 需要 1.13.x、`cupertino_ui` 需要 1.1.8，沿用仓库里的 `pubspec.lock` 即可，别让它解析到 1.11。

产物：`build/app/outputs/flutter-apk/app-release.apk`

## 代码位置

改造集中在这几个文件，其余保持 PiliPlus 原样：

```
lib/pages/zhizhi/
├── zz_data.dart        时长 / 内容 / 奥特曼常量，过滤规则，视频条目与播放源模型
├── zz_pin.dart         启动密码门（6 位数字）与改密码对话框
├── zz_settings.dart    可配置项（Hive 持久化 + RxList 实时同步）
├── zz_service.dart     搜索（综合排序、分页/换一批、会话内去重）、取流（qn 80→64→32 降级）、空降服务器探活
├── zz_home_page.dart   竖屏向导：时长 → 内容 →（奥特曼）→ 结果列表
├── zz_player_page.dart 横屏全屏播放：计时、自动下一条、空降跳过、到点停止、确认退出
└── zz_mine_page.dart   游客模式的极简设置页

lib/pages/main/                         启动密码门 + 底栏只剩「播放」「我的」（高度 51），默认播放页
lib/models/common/nav_bar_config.dart   首页 label 改为「播放」
lib/models/search/result.dart           搜索条目补充 typeid / tname（分区过滤用）
```

## 声明

- 本项目是 PiliPlus 的衍生作品，遵循 **GPL-3.0**（见 `LICENSE`），仅供学习与自用。
- 视频内容来自哔哩哔哩，版权归原作者与平台所有；本应用不存储、不转码、不分发任何视频，只做「按关键词找片子 + 限时播放」。
- 与哔哩哔哩官方无关。
