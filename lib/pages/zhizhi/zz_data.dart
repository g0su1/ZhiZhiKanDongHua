import 'package:PiliPlus/models/search/result.dart';

/// 「知知要看动画片」的数据定义：时长 / 内容 / 奥特曼候选

/// 「我的」里设的默认时长，存在 GStorage.setting 里
const String zzDefaultMinutesKey = 'zzDefaultMinutes';

/// 第一步可选的观看时长（分钟）
const List<int> zzDurationMinutes = [1, 5, 10, 15, 30];

/// 第二步里固定的一项，不参与「我的」里的编辑
const String zzCategoryUltraman = '奥特曼';

/// 第二步除奥特曼之外的默认内容（可在「我的」里改）
const List<String> zzDefaultCategories = ['小猪佩奇', '西游记', '葫芦娃'];

/// 奥特曼里最出名的 5 个
const List<String> zzUltramen = [
  '迪迦奥特曼',
  '赛罗奥特曼',
  '泽塔奥特曼',
  '泰罗奥特曼',
  '雷欧奥特曼',
];

/// 历史遗留：早期给搜索词追加的儿童向标签
///
/// 已不再使用 —— 「儿童」这个词会把育儿、亲子、早教这些真人视频一起引来，
/// 结果列表被「带娃看奥特曼」占满（正片反而看不到）。保留常量是为了兼容
/// [zzIsRelated] 里对旧名字的清洗。
const String zzKidTag = '儿童动画';

/// 名称 -> B 站搜索关键词
///
/// 只做一件事：把名字补全成 B 站上能搜到正片的写法。
/// 不追加任何额外标签，请求词和用户在 B 站 App 搜索框里输的一样，
/// 这样「综合」排序的结果就能和 App 对齐；安全性交给过滤层保证。
String zzSearchKeyword(String category, {String? sub}) {
  final name = (sub != null && sub.isNotEmpty)
      ? (category == zzCategoryUltraman && !sub.contains('奥特曼')
            ? '$sub 奥特曼'
            : sub)
      : category;
  return name.trim();
}

/// 时长文案
String zzDurationLabel(int minutes) => '$minutes 分钟';

// ─── 内容过滤 ───────────────────────────────────────────────

/// 过滤强度
enum ZzFilterLevel {
  off('不过滤', '什么都不过滤，搜到什么看什么'),
  loose('宽松', '只拦明显不适合小朋友的'),
  standard('标准', '再加上解说、鬼畜、游戏这类非正片内容');

  const ZzFilterLevel(this.label, this.desc);

  final String label;
  final String desc;
}

/// 硬屏蔽：恐怖、成人向、不良示范、真人带娃，任何强度下都拦
const List<String> zzHardBlockWords = [
  '恐怖', '惊悚', '血腥', '猎奇', '鬼故事', '都市传说', '黑化', '尸', '凶杀',
  '自杀', '家暴', '擦边', '软色情', '性感', '内衣', '泳装', '美女', '恋',
  '情侣', '亲吻', '接吻', '抽烟', '吸烟', '喝酒', '赌', '霸凌', '校园暴力',
  // 真人 / 亲子 / 带娃：是家长和孩子自己拍的日常、玩具开箱，
  // 播放量往往几十上百万，按热度排会把真正的动画正片全压下去
  '亲子', '带娃', '萌娃', '宝宝', '小朋友', '幼儿', '育儿', '早教', '启蒙',
  '幼儿园', '姐弟', '兄妹', '小乔乔', '去吃饭', '吃东西', '零食', '超市',
  '玩具', '开箱', '拆卡', '卡游', '盲盒', '手办', '试玩', '测评', '儿歌',
  '手指操', 'vlog', '真人版', '吃播',
];

/// 与动画正片无关的投稿分区（typeid -> 说明）
///
/// 奥特曼正片/剪辑集中在 动画(1) 或 影视(181)，
/// 而 生活(160)、美食(211)、动物圈(217) 里基本都是真人日常，
/// 这两个信号叠加起来比单纯关键词可靠得多。
const Map<int, String> zzOffTopicTypes = {
  160: '生活',
  211: '美食',
  217: '动物圈',
  234: '运动',
  223: '汽车',
  155: '时尚',
  138: '搞笑',
};

/// 正片信号词：命中说明更像「动画正片 / 战斗合集」，排序时加权
const List<String> zzPositiveWords = [
  '4k', '超清', '蓝光', 'hdr', '高清', 'hd', '1080p',
  '合集', '全集', '正片', '完整版', '剧场版', '国语', '中配', '原声',
  '战斗', '对决', '变身', '主题曲', '第', '集',
];

/// 软屏蔽默认值：不是正片的二创/解说/游戏，可在「我的」里改
const List<String> zzDefaultBlockWords = [
  '鬼畜', '恶搞', '沙雕', '整活', '解说', '速看', '吐槽', '影评', '拉片',
  '盘点', '梗', '二创', '同人', '游戏', '手游', '实况', '攻略', '原神',
  '王者荣耀', '我的世界', '黑神话', '短剧', '开箱', '手办', '玩具', '测评',
  '混剪', '剪辑', '高能', '名场面',
];

/// 放行词：命中这些的，即使踩到软屏蔽词也留下（战斗集锦、正片合集之类）
const List<String> zzDefaultAllowWords = [
  '集锦', '合集', '战斗', '正片', '全集', '完整版', '高清', '国语', '中配',
];

/// 是否命中任意一个词（大小写不敏感，词为空则忽略）
bool zzHitWord(String text, Iterable<String> words) =>
    words.any((w) => w.isNotEmpty && text.contains(w));

/// 这条视频该不该被过滤
///
/// 只扫标题和标签：简介里的无关词容易误杀正片。
bool zzShouldBlock(
  ZzVideoItem item, {
  required ZzFilterLevel level,
  required Iterable<String> blockWords,
  required Iterable<String> allowWords,
}) {
  if (level == ZzFilterLevel.off) return false;
  // 分区判定优先：生活/美食/动物圈里的「带娃看奥特曼」不可能是动画正片
  if (zzOffTopicTypes.containsKey(item.typeid)) return true;
  final text = '${item.title} ${item.tag ?? ''}'.toLowerCase();
  if (zzHitWord(text, zzHardBlockWords)) return true;
  if (level == ZzFilterLevel.loose) return false;
  // 战斗集锦、正片合集这类先放行，别把小朋友想看的战斗场面全筛掉
  if (zzHitWord(text, allowWords)) return false;
  return zzHitWord(text, blockWords);
}

/// 这条视频是不是真的在讲 [name]
///
/// 「迪迦奥特曼」时，标题/标签里出现「迪迦奥特曼」或「迪迦」都算；
/// 这样同一个搜索词不会把别的奥特曼、影评合集混进来。
bool zzIsRelated(ZzVideoItem item, String name) {
  final text = item.haystack;
  final variants = <String>{
    name,
    name.replaceAll('奥特曼', ''),
    name.replaceAll(zzKidTag, ''),
  };
  return variants
      .map((e) => e.trim())
      .where((e) => e.length >= 2)
      .any(text.contains);
}

/// 播放列表里的一条视频
class ZzVideoItem {
  const ZzVideoItem({
    required this.bvid,
    required this.aid,
    required this.title,
    this.cover,
    this.upName,
    this.duration = 0,
    this.playCount = 0,
    this.tag,
    this.desc,
    this.typeid,
    this.tname,
  });

  final String bvid;
  final int aid;
  final String title;
  final String? cover;
  final String? upName;

  /// 秒
  final int duration;
  final int playCount;

  /// 搜索接口给的标签 / 简介，只用来做儿童向过滤，不展示
  final String? tag;
  final String? desc;

  /// 投稿分区，用来判断是不是「动画正片」
  final int? typeid;
  final String? tname;

  /// 判断相关性、过滤脏内容时的检索文本
  String get haystack => '$title ${tag ?? ''} ${desc ?? ''}';

  /// 命中正片信号词的数量：越多越像正片，排序时加分
  int get positiveHits {
    final text = title.toLowerCase();
    return zzPositiveWords.where(text.contains).length;
  }

  static ZzVideoItem? fromSearch(SearchVideoItemModel e) {
    final bvid = e.bvid;
    if (bvid == null || bvid.isEmpty) return null;
    if (e.isLive == true || e.isPugv == true) return null;
    return ZzVideoItem(
      bvid: bvid,
      aid: e.aid ?? 0,
      title: e.title,
      cover: e.cover,
      upName: e.owner.name,
      duration: e.duration > 0 ? e.duration : 0,
      playCount: e.stat.view ?? 0,
      tag: e.tag,
      desc: e.desc,
      typeid: e.typeid,
      tname: e.tname,
    );
  }
}

/// 可播放的视频流
class ZzSource {
  const ZzSource({required this.video, this.audio, required this.cid});

  final String video;
  final String? audio;
  final int cid;
}

/// 一集：可能是同一个 bvid 下的分 P，也可能是合集里的一条独立视频
class ZzPart {
  const ZzPart({
    required this.cid,
    required this.index,
    required this.title,
    required this.duration,
    this.bvid,
    this.aid,
  });

  final int cid;

  /// 第几集，从 1 开始
  final int index;

  /// 分 P / 分集标题，可能是「第1集」这种，也可能为空
  final String title;

  final Duration duration;

  /// 合集里每集是独立视频，自带 bvid / aid；分 P 时为空（沿用外层视频的）
  final String? bvid;
  final int? aid;

  /// 界面上怎么称呼这一集
  String get label {
    if (title.isNotEmpty) return title;
    return '第 $index 集';
  }
}

// ─── 空降助手（B 站空降助手 / BilibiliSponsorBlock）─────────────

/// 默认要跳的片段类型
const List<String> zzDefaultSkipCategories = [
  'intro',
  'outro',
  'sponsor',
  'selfpromo',
];

/// 分类 -> 中文名，设置页和提示用
const Map<String, String> zzSkipCategoryLabels = {
  'intro': '片头 / 开场动画',
  'outro': '片尾',
  'sponsor': '恰饭 / 广告',
  'selfpromo': '无偿推广',
  'interaction': '三连提醒',
  'preview': '预览 / 回顾',
  'filler': '填充内容',
  'padding': '空白片段',
  'music_offtopic': '非音乐部分',
  'poi_highlight': '精彩时刻',
  'jumpscare': '惊吓镜头',
  'exclusive_access': '品牌合作',
};

/// 一条要跳过的片段（毫秒）
class ZzSkipSegment {
  ZzSkipSegment({
    required this.start,
    required this.end,
    required this.category,
  });

  final int start;
  final int end;
  final String category;

  /// 已经跳过一次就不再反复 seek
  bool skipped = false;

  String get label => zzSkipCategoryLabels[category] ?? '片段';
}

/// 业务异常（搜索 / 取流失败）
class ZzException implements Exception {
  ZzException(this.message);

  final String message;

  @override
  String toString() => message;
}
