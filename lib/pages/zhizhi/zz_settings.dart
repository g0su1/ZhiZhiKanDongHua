import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/pages/zhizhi/zz_data.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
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

  /// 空降助手服务器地址：沿用内核原本的键，改完立刻对请求生效
  static const String blockServerKey = SettingBoxKey.blockServer;

  /// 进「我的」用的 6 位数字密码（弱保护，明文存本地）
  static const String pinKey = 'zzPin';

  static const String defaultPin = '123456';

  /// 官方公益服务器，用来做「重置」
  static const String defaultBlockServer = HttpString.sponsorBlockBaseUrl;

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

  /// 空降助手服务器（可以是官方域名，也可以是自建服务的 ip:端口）
  static final RxString blockServer = RxString(defaultBlockServer);

  /// 进「我的」的密码
  static final RxString pin = RxString(defaultPin);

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
    final savedServer = GStorage.setting.get(blockServerKey);
    if (savedServer is String) {
      final server = normalizeBlockServer(savedServer);
      if (server != null) {
        blockServer.value = server;
        AccountManager.blockServer = server;
      }
    }
    final savedPin = GStorage.setting.get(pinKey);
    if (savedPin is String && _pinPattern.hasMatch(savedPin)) {
      pin.value = savedPin;
    }
  }

  static final RegExp _pinPattern = RegExp(r'^\d{6}$');

  static bool verifyPin(String input) => input.trim() == pin.value;

  static Future<void> setPin(String value) async {
    final next = value.trim();
    if (!_pinPattern.hasMatch(next)) return;
    pin.value = next;
    await GStorage.setting.put(pinKey, next);
  }

  /// 把用户输入整理成能直接发请求的地址；整理不出来返回 null
  ///
  /// - `192.168.1.8:8080` → `http://192.168.1.8:8080`（自建服务多半没证书）
  /// - `bsbsb.top` → `https://bsbsb.top`（域名默认走 https）
  static String? normalizeBlockServer(String input) {
    var text = input.trim();
    if (text.isEmpty) return null;
    if (!text.contains('://')) {
      final host = text.split('/').first.split(':').first;
      final isIp =
          RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host) ||
          host == 'localhost';
      text = '${isIp ? 'http' : 'https'}://$text';
    }
    // 去掉结尾多余的斜杠，否则会拼出 //api/xxx
    text = text.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return text;
  }

  static Future<void> setBlockServer(String value) async {
    final server = normalizeBlockServer(value);
    if (server == null) return;
    blockServer.value = server;
    await GStorage.setting.put(blockServerKey, server);
    // 这个静态值负责判断哪些 cookie 不该带给第三方服务器
    AccountManager.blockServer = server;
  }

  static Future<void> resetBlockServer() => setBlockServer(defaultBlockServer);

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
