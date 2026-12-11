import 'package:PiliPlus/pages/zhizhi/zz_data.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:get/get.dart';

/// 「我的」里能改的选项，改动会立刻反映到播放页
abstract final class ZzSettings {
  static const String durationsKey = 'zzDurations';
  static const String categoriesKey = 'zzCategories';
  static const String filterLevelKey = 'zzFilterLevel';
  static const String blockWordsKey = 'zzBlockWords';
  static const String allowWordsKey = 'zzAllowWords';
  static const String skipSegmentsKey = 'zzSkipSegments';
  static const String skipCategoriesKey = 'zzSkipCategories';

  static bool _loaded = false;

  /// 第一步的时长选项（分钟）
  static final RxList<int> durations = RxList<int>.of(zzDurationMinutes);

  /// 第二步里除「奥特曼」之外的内容选项
  static final RxList<String> categories = RxList<String>.of(
    zzDefaultCategories,
  );

  /// 内容过滤强度
  static final Rx<ZzFilterLevel> filterLevel = ZzFilterLevel.standard.obs;

  /// 「解说/鬼畜」这类软屏蔽词，可在「我的」里增删
  static final RxList<String> blockWords = RxList<String>.of(
    zzDefaultBlockWords,
  );

  /// 放行词：战斗集锦、正片合集之类，命中就不筛
  static final RxList<String> allowWords = RxList<String>.of(
    zzDefaultAllowWords,
  );

  /// 空降助手：自动跳过片头/片尾/广告
  static final RxBool skipSegments = true.obs;

  /// 要跳的片段类型
  static final RxList<String> skipCategories = RxList<String>.of(
    zzDefaultSkipCategories,
  );

  static void ensureLoaded() {
    if (_loaded) return;
    _loaded = true;
    final savedDurations = GStorage.setting.get(durationsKey);
    if (savedDurations is List) {
      final list = savedDurations
          .whereType<int>()
          .where((e) => e > 0 && e <= 24 * 60)
          .toList();
      if (list.isNotEmpty) durations.assignAll(list);
    }
    final savedCategories = GStorage.setting.get(categoriesKey);
    if (savedCategories is List) {
      final list = savedCategories
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e != zzCategoryUltraman)
          .toList();
      if (list.isNotEmpty) categories.assignAll(list);
    }
    final savedLevel = GStorage.setting.get(filterLevelKey);
    if (savedLevel is String) {
      filterLevel.value = ZzFilterLevel.values.firstWhere(
        (e) => e.name == savedLevel,
        orElse: () => ZzFilterLevel.standard,
      );
    }
    final savedBlocks = GStorage.setting.get(blockWordsKey);
    if (savedBlocks is List) {
      blockWords.assignAll(_normalize(savedBlocks));
    }
    final savedAllows = GStorage.setting.get(allowWordsKey);
    if (savedAllows is List) {
      allowWords.assignAll(_normalize(savedAllows));
    }
    final savedSkip = GStorage.setting.get(skipSegmentsKey);
    if (savedSkip is bool) skipSegments.value = savedSkip;
    final savedSkipCats = GStorage.setting.get(skipCategoriesKey);
    if (savedSkipCats is List) {
      final list = savedSkipCats
          .whereType<String>()
          .where(zzSkipCategoryLabels.containsKey)
          .toList();
      if (list.isNotEmpty) skipCategories.assignAll(list);
    }
  }

  static List<String> _normalize(List raw) => raw
      .whereType<String>()
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toSet()
      .toList();

  /// 当前是否需要过滤
  static bool get filtering => filterLevel.value != ZzFilterLevel.off;

  static Future<void> setFilterLevel(ZzFilterLevel level) async {
    filterLevel.value = level;
    await GStorage.setting.put(filterLevelKey, level.name);
  }

  static Future<void> setBlockWords(List<String> values) async {
    final list = _normalize(values);
    blockWords.assignAll(list);
    await GStorage.setting.put(blockWordsKey, list);
  }

  static Future<void> setAllowWords(List<String> values) async {
    final list = _normalize(values);
    allowWords.assignAll(list);
    await GStorage.setting.put(allowWordsKey, list);
  }

  static Future<void> setSkipSegments(bool value) async {
    skipSegments.value = value;
    await GStorage.setting.put(skipSegmentsKey, value);
  }

  static Future<void> setSkipCategories(List<String> values) async {
    final list = values.where(zzSkipCategoryLabels.containsKey).toList();
    if (list.isEmpty) return;
    skipCategories.assignAll(list);
    await GStorage.setting.put(skipCategoriesKey, list);
  }

  /// 「我的」里设的默认时长，不在当前选项里就退回第一个
  static int get defaultMinutes {
    final def = GStorage.setting.get(zzDefaultMinutesKey);
    if (def is int && durations.contains(def)) return def;
    return durations.isEmpty ? 10 : durations.first;
  }

  static Future<void> setDefaultMinutes(int value) =>
      GStorage.setting.put(zzDefaultMinutesKey, value);

  static Future<void> setDurations(List<int> values) async {
    final list = values.toSet().toList()..sort();
    if (list.isEmpty) return;
    durations.assignAll(list);
    await GStorage.setting.put(durationsKey, list);
    // 默认时长被删掉的话，换成一个仍然存在的
    final def = GStorage.setting.get(zzDefaultMinutesKey);
    if (def is! int || !list.contains(def)) {
      await setDefaultMinutes(list.first);
    }
  }

  static Future<void> setCategories(List<String> values) async {
    final seen = <String>{};
    final list = values
        .map((e) => e.trim())
        // 奥特曼是固定项，不接受重复录入
        .where((e) => e.isNotEmpty && e != zzCategoryUltraman && seen.add(e))
        .toList();
    if (list.isEmpty) return;
    categories.assignAll(list);
    await GStorage.setting.put(categoriesKey, list);
  }
}
