import 'dart:convert';

import '../models/models.dart';
import 'storage_stub.dart'
    if (dart.library.io) 'storage_io.dart'
    if (dart.library.html) 'storage_web.dart' as backend;

/// 交易记录实体（与本地用户绑定）
class TradeJournalEntry {
  TradeJournalEntry({
    required this.userId,
    required this.sessionId,
    required this.symbol,
    required this.name,
    required this.mode,
    required this.side,
    required this.qty,
    required this.price,
    required this.fee,
    required this.barTime,
    required this.placedAt,
  });

  final String userId;
  final String sessionId;
  final String symbol;
  final String name;
  final String mode; // daily / intraday
  final String side; // buy / sell
  final int qty;
  final double price;
  final double fee;
  final DateTime barTime; // 行情时间
  final DateTime placedAt; // 真实下单时间

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'sessionId': sessionId,
        'symbol': symbol,
        'name': name,
        'mode': mode,
        'side': side,
        'qty': qty,
        'price': price,
        'fee': fee,
        'barTime': barTime.toIso8601String(),
        'placedAt': placedAt.toIso8601String(),
      };

  factory TradeJournalEntry.fromJson(Map<String, dynamic> j) => TradeJournalEntry(
        userId: j['userId'] as String? ?? '',
        sessionId: j['sessionId'] as String? ?? '',
        symbol: j['symbol'] as String? ?? '',
        name: j['name'] as String? ?? '',
        mode: j['mode'] as String? ?? 'daily',
        side: j['side'] as String? ?? 'buy',
        qty: (j['qty'] as num?)?.toInt() ?? 0,
        price: (j['price'] as num?)?.toDouble() ?? 0,
        fee: (j['fee'] as num?)?.toDouble() ?? 0,
        barTime: DateTime.tryParse(j['barTime'] as String? ?? '') ?? DateTime.now(),
        placedAt: DateTime.tryParse(j['placedAt'] as String? ?? '') ?? DateTime.now(),
      );
}

/// 本地用户 + 交易与复盘数据库（Web 用 localStorage，桌面用 %APPDATA%/.ktrain/db.json）
class UserStore {
  static String userId = '';
  static String nickname = '本地交易员';
  static String itickToken = '';
  static String dailySource = 'baostock'; // baostock / akshare
  static final List<TradeJournalEntry> recentTrades = [];

  /// 已持久化的训练复盘（按完成时间倒序）
  static final List<SessionResult> sessions = [];
  static Map<String, dynamic> _data = {};
  static bool _ready = false;

  /// 本地最多保留的复盘局数
  static const int sessionLimit = 60;

  static bool get ready => _ready;
  static bool get hasItick => itickToken.isNotEmpty;
  static int get totalTrades => (_data['trades'] as List?)?.length ?? 0;
  static int get totalSessions => (_data['sessions'] as List?)?.length ?? 0;

  static Future<void> init() async {
    final raw = backend.readDb();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) _data = decoded;
      } catch (_) {}
    }
    final profile = _data['profile'];
    if (profile is Map && (profile['userId'] as String?)?.isNotEmpty == true) {
      userId = profile['userId'] as String;
      nickname = profile['nickname'] as String? ?? nickname;
    } else {
      userId = 'U${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
      _data['profile'] = {
        'userId': userId,
        'nickname': nickname,
        'createdAt': DateTime.now().toIso8601String(),
      };
      await _save();
    }
    final list = _data['trades'];
    if (list is List) {
      recentTrades
        ..clear()
        ..addAll(list
            .whereType<Map>()
            .map((e) => TradeJournalEntry.fromJson(Map<String, dynamic>.from(e)))
            .take(50));
    }
    final saved = _data['sessions'];
    if (saved is List) {
      sessions
        ..clear()
        ..addAll(saved
            .whereType<Map>()
            .map((e) => SessionResult.fromJson(Map<String, dynamic>.from(e)))
            .take(sessionLimit));
    }
    itickToken = _data['itickToken'] as String? ?? '';
    dailySource = _data['dailySource'] as String? ?? 'baostock';
    _ready = true;
  }

  static String get dailySourceLabel =>
      dailySource == 'akshare' ? 'AKShare' : 'BaoStock';

  static Future<void> setDailySource(String source) async {
    dailySource = source == 'akshare' ? 'akshare' : 'baostock';
    _data['dailySource'] = dailySource;
    await _save();
  }

  static Future<void> setItickToken(String token) async {
    itickToken = token.trim();
    _data['itickToken'] = itickToken;
    await _save();
  }

  static Future<void> addTrade(TradeJournalEntry entry) async {
    if (!_ready) return;
    final list = (_data['trades'] as List?) ?? <dynamic>[];
    _data['trades'] = [entry.toJson(), ...list].take(2000).toList();
    recentTrades.insert(0, entry);
    if (recentTrades.length > 50) recentTrades.removeLast();
    await _save();
  }

  /// 保存一局复盘：内存列表与本地 JSON 同步
  static Future<void> saveSession(SessionResult result) async {
    sessions.insert(0, result);
    if (sessions.length > sessionLimit) {
      sessions.removeRange(sessionLimit, sessions.length);
    }
    if (!_ready) return;
    _data['sessions'] = sessions.map((e) => e.toJson()).toList();
    await _save();
  }

  static Future<void> clearSessions() async {
    sessions.clear();
    if (!_ready) return;
    _data['sessions'] = <dynamic>[];
    await _save();
  }

  static Future<void> _save() async {
    _data['updatedAt'] = DateTime.now().toIso8601String();
    await backend.writeDb(jsonEncode(_data));
  }
}
