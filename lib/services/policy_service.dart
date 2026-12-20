import 'dart:convert';

import 'package:http/http.dart' as http;

/// 政策与行业会议聚合的数据模型与接口封装。
/// 所有字段均来自服务端聚合的公开信息，缺失时保持为空，不做补造。

class PolicySourceStatus {
  const PolicySourceStatus({
    required this.id,
    required this.name,
    required this.ok,
    required this.count,
    required this.ms,
    required this.stale,
    required this.error,
  });

  final String id;
  final String name;
  final bool ok;
  final int count;
  final int ms;
  final bool stale;
  final String error;

  factory PolicySourceStatus.fromJson(Map<String, dynamic> json) =>
      PolicySourceStatus(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        ok: json['ok'] == true,
        count: _intOf(json['count']),
        ms: _intOf(json['ms']),
        stale: json['stale'] == true,
        error: '${json['error'] ?? ''}',
      );
}

class PolicyTarget {
  const PolicyTarget({required this.text, required this.kind});

  final String text;
  final String kind;

  factory PolicyTarget.fromJson(Map<String, dynamic> json) => PolicyTarget(
    text: '${json['text'] ?? ''}',
    kind: '${json['kind'] ?? ''}',
  );
}

class PolicyReportRef {
  const PolicyReportRef({
    required this.title,
    required this.url,
    required this.source,
    required this.date,
  });

  final String title;
  final String url;
  final String source;
  final String date;

  factory PolicyReportRef.fromJson(Map<String, dynamic> json) => PolicyReportRef(
    title: '${json['title'] ?? ''}',
    url: '${json['url'] ?? ''}',
    source: '${json['source'] ?? ''}',
    date: '${json['date'] ?? ''}',
  );
}

class PolicyItem {
  const PolicyItem({
    required this.id,
    required this.source,
    required this.section,
    required this.title,
    required this.url,
    required this.org,
    required this.docNo,
    required this.pubDate,
    required this.summary,
    required this.kind,
    required this.strength,
    required this.relevance,
    required this.tags,
    required this.sectors,
    required this.keyPoints,
    required this.targets,
    required this.event,
    required this.bodyAllowed,
  });

  final String id;
  final String source;
  final String section;
  final String title;
  final String url;
  final String org;
  final String docNo;
  final DateTime? pubDate;
  final String summary;
  final String kind;
  final int strength;
  final int relevance;
  final List<String> tags;
  final List<String> sectors;
  final List<String> keyPoints;
  final List<PolicyTarget> targets;
  final String event;
  final bool bodyAllowed;

  factory PolicyItem.fromJson(Map<String, dynamic> json) => PolicyItem(
    id: '${json['id'] ?? ''}',
    source: '${json['source'] ?? ''}',
    section: '${json['section'] ?? ''}',
    title: '${json['title'] ?? ''}',
    url: '${json['url'] ?? ''}',
    org: '${json['org'] ?? ''}',
    docNo: '${json['docNo'] ?? ''}',
    pubDate: _dateOf(json['pubDate']),
    summary: '${json['summary'] ?? ''}',
    kind: '${json['kind'] ?? ''}',
    strength: _intOf(json['strength']),
    relevance: _intOf(json['relevance']),
    tags: _listOf(json['tags']),
    sectors: _listOf(json['sectors']),
    keyPoints: _listOf(json['keyPoints']),
    targets: _objectsOf(
      json['targets'],
      (row) => PolicyTarget.fromJson(row),
    ),
    event: '${json['event'] ?? ''}',
    bodyAllowed: json['bodyAllowed'] != false,
  );

  String get dateLabel => _dateLabel(pubDate);
}

class PolicyMeeting {
  const PolicyMeeting({
    required this.id,
    required this.type,
    required this.name,
    required this.start,
    required this.end,
    required this.city,
    required this.host,
    required this.agenda,
    required this.sectors,
    required this.status,
    required this.confidence,
    required this.basis,
    required this.decisions,
    required this.reports,
    required this.website,
  });

  final String id;
  final String type;
  final String name;
  final DateTime? start;
  final DateTime? end;
  final String city;
  final String host;
  final List<String> agenda;
  final List<String> sectors;
  final String status;
  final String confidence;
  final String basis;
  final List<String> decisions;
  final List<PolicyReportRef> reports;
  final String website;

  bool get isIndustry => type == 'industry';
  bool get isOngoing => status == '进行中';
  bool get isEnded => status == '已结束';
  bool get isInferred => confidence == '惯例推算';

  factory PolicyMeeting.fromJson(Map<String, dynamic> json) {
    final confidence = json['confidence'];
    return PolicyMeeting(
      id: '${json['id'] ?? ''}',
      type: '${json['type'] ?? 'gov'}',
      name: '${json['name'] ?? ''}',
      start: _dateOf(json['start']),
      end: _dateOf(json['end']),
      city: '${json['city'] ?? ''}',
      host: '${json['host'] ?? ''}',
      agenda: _listOf(json['agenda']),
      sectors: _listOf(json['sectors']),
      status: '${json['status'] ?? '未召开'}',
      confidence:
          '${confidence is Map ? confidence['label'] ?? '已确认' : '已确认'}',
      basis: '${confidence is Map ? confidence['basis'] ?? '' : ''}',
      decisions: _listOf(json['decisions']),
      reports: _objectsOf(
        json['reports'],
        (row) => PolicyReportRef.fromJson(row),
      ),
      website: '${json['website'] ?? ''}',
    );
  }

  String get rangeLabel {
    if (start == null) return '';
    final startText = _dateLabel(start);
    if (end == null || end == start) return startText;
    return '$startText ~ ${_dateLabel(end)}';
  }

  String get countdownLabel {
    if (start == null) return '';
    final today = DateTime.now();
    final date = DateTime(start!.year, start!.month, start!.day);
    final days = date.difference(DateTime(today.year, today.month, today.day)).inDays;
    if (days > 0) return '$days 天后';
    if (days == 0) return '今天';
    return '${-days} 天前';
  }
}

class PolicyEvidence {
  const PolicyEvidence({
    required this.id,
    required this.title,
    required this.url,
    required this.source,
    required this.date,
  });

  final String id;
  final String title;
  final String url;
  final String source;
  final String date;

  factory PolicyEvidence.fromJson(Map<String, dynamic> json) => PolicyEvidence(
    id: '${json['id'] ?? ''}',
    title: '${json['title'] ?? ''}',
    url: '${json['url'] ?? ''}',
    source: '${json['source'] ?? ''}',
    date: '${json['date'] ?? ''}',
  );
}

class PolicyConclusion {
  const PolicyConclusion({
    required this.id,
    required this.type,
    required this.title,
    required this.metric,
    required this.detail,
    required this.basis,
    required this.confidence,
    required this.evidence,
  });

  final String id;
  final String type;
  final String title;
  final String metric;
  final String detail;
  final String basis;
  final String confidence;
  final List<PolicyEvidence> evidence;

  factory PolicyConclusion.fromJson(Map<String, dynamic> json) =>
      PolicyConclusion(
        id: '${json['id'] ?? ''}',
        type: '${json['type'] ?? ''}',
        title: '${json['title'] ?? ''}',
        metric: '${json['metric'] ?? ''}',
        detail: '${json['detail'] ?? ''}',
        basis: '${json['basis'] ?? ''}',
        confidence: '${json['confidence'] ?? '中'}',
        evidence: _objectsOf(
          json['evidence'],
          (row) => PolicyEvidence.fromJson(row),
        ),
      );
}

class PolicyFieldStat {
  const PolicyFieldStat({
    required this.name,
    required this.count,
    required this.share,
  });

  final String name;
  final int count;
  final double share;

  factory PolicyFieldStat.fromJson(Map<String, dynamic> json) =>
      PolicyFieldStat(
        name: '${json['name'] ?? ''}',
        count: _intOf(json['count']),
        share: _doubleOf(json['share']),
      );
}

class PolicySectorStat {
  const PolicySectorStat({required this.name, required this.count});

  final String name;
  final int count;

  factory PolicySectorStat.fromJson(Map<String, dynamic> json) =>
      PolicySectorStat(
        name: '${json['name'] ?? ''}',
        count: _intOf(json['count']),
      );
}

class PolicyAgendaEntry {
  const PolicyAgendaEntry({
    required this.id,
    required this.name,
    required this.date,
    required this.status,
    required this.type,
    required this.confidence,
    required this.city,
  });

  final String id;
  final String name;
  final DateTime? date;
  final String status;
  final String type;
  final String confidence;
  final String city;

  factory PolicyAgendaEntry.fromJson(Map<String, dynamic> json) =>
      PolicyAgendaEntry(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        date: _dateOf(json['date']),
        status: '${json['status'] ?? ''}',
        type: '${json['type'] ?? ''}',
        confidence: '${json['confidence'] ?? ''}',
        city: '${json['city'] ?? ''}',
      );
}

class PolicyDriver {
  const PolicyDriver({required this.label, required this.value, required this.note});

  final String label;
  final String value;
  final String note;

  factory PolicyDriver.fromJson(Map<String, dynamic> json) => PolicyDriver(
    label: '${json['label'] ?? ''}',
    value: '${json['value'] ?? ''}',
    note: '${json['note'] ?? ''}',
  );
}

/// 大局观判断：服务端按关键词、文件层级、结构与会议日程规则推导。
class PolicyOutlook {
  const PolicyOutlook({
    required this.stance,
    required this.headline,
    required this.summary,
    required this.drivers,
    required this.risks,
    required this.confidence,
    required this.basis,
    required this.evidence,
  });

  final String stance;
  final String headline;
  final String summary;
  final List<PolicyDriver> drivers;
  final List<String> risks;
  final String confidence;
  final String basis;
  final List<PolicyEvidence> evidence;

  factory PolicyOutlook.fromJson(Map<String, dynamic> json) => PolicyOutlook(
    stance: '${json['stance'] ?? '中性'}',
    headline: '${json['headline'] ?? ''}',
    summary: '${json['summary'] ?? ''}',
    drivers: _objectsOf(json['drivers'], (row) => PolicyDriver.fromJson(row)),
    risks: _listOf(json['risks']),
    confidence: '${json['confidence'] ?? '中'}',
    basis: '${json['basis'] ?? ''}',
    evidence: _objectsOf(json['evidence'], (row) => PolicyEvidence.fromJson(row)),
  );
}

class PolicyOverview {
  const PolicyOverview({
    required this.updatedAt,
    required this.range,
    required this.nextSyncInSeconds,
    required this.intervalSeconds,
    required this.sources,
    required this.decisionCount,
    required this.ongoingMeetings,
    required this.upcomingNodes,
    required this.topField,
    required this.highLevelCount,
    required this.items,
    required this.meetings,
    required this.industryEvents,
    required this.conclusions,
    required this.outlook,
    required this.fieldStats,
    required this.sectorStats,
    required this.agenda,
  });

  final DateTime? updatedAt;
  final int range;
  final int nextSyncInSeconds;
  final int intervalSeconds;
  final List<PolicySourceStatus> sources;
  final int decisionCount;
  final int ongoingMeetings;
  final int upcomingNodes;
  final String topField;
  final int highLevelCount;
  final List<PolicyItem> items;
  final List<PolicyMeeting> meetings;
  final List<PolicyMeeting> industryEvents;
  final List<PolicyConclusion> conclusions;
  final PolicyOutlook? outlook;
  final List<PolicyFieldStat> fieldStats;
  final List<PolicySectorStat> sectorStats;
  final List<PolicyAgendaEntry> agenda;

  bool get hasFailure => sources.any((source) => !source.ok);

  int get healthySources => sources.where((source) => source.ok).length;

  factory PolicyOverview.fromJson(Map<String, dynamic> json) {
    final kpi = json['kpi'];
    final sourceList = <PolicySourceStatus>[];
    if (json['sources'] is List) {
      for (final row in json['sources'] as List) {
        if (row is Map<String, dynamic>) sourceList.add(PolicySourceStatus.fromJson(row));
      }
    }
    return PolicyOverview(
      updatedAt: DateTime.tryParse('${json['cacheUpdatedAt'] ?? json['updatedAt'] ?? ''}')?.toLocal(),
      range: _intOf(json['range']),
      nextSyncInSeconds: _intOf(json['nextSyncInSeconds']),
      intervalSeconds: _intOf(json['intervalSeconds']),
      sources: sourceList,
      decisionCount: _intOf(kpi is Map ? kpi['decisionCount'] : null),
      ongoingMeetings: _intOf(kpi is Map ? kpi['ongoingMeetings'] : null),
      upcomingNodes: _intOf(kpi is Map ? kpi['upcomingNodes'] : null),
      topField: '${kpi is Map ? kpi['topField'] ?? '暂无' : '暂无'}',
      highLevelCount: _intOf(kpi is Map ? kpi['highLevel'] : null),
      items: _objectsOf(json['items'], (row) => PolicyItem.fromJson(row)),
      meetings: _objectsOf(json['meetings'], (row) => PolicyMeeting.fromJson(row)),
      industryEvents: _objectsOf(
        json['industryEvents'],
        (row) => PolicyMeeting.fromJson(row),
      ),
      conclusions: _objectsOf(
        json['conclusions'],
        (row) => PolicyConclusion.fromJson(row),
      ),
      outlook: json['outlook'] is Map<String, dynamic>
          ? PolicyOutlook.fromJson(json['outlook'] as Map<String, dynamic>)
          : null,
      fieldStats: _objectsOf(
        json['fieldStats'],
        (row) => PolicyFieldStat.fromJson(row),
      ),
      sectorStats: _objectsOf(
        json['sectorStats'],
        (row) => PolicySectorStat.fromJson(row),
      ),
      agenda: _objectsOf(json['agenda'], (row) => PolicyAgendaEntry.fromJson(row)),
    );
  }

  List<PolicyFieldStat> get topFields => fieldStats.take(5).toList();
}

class PolicyDetail {
  const PolicyDetail({
    required this.item,
    required this.body,
    required this.bodyStatus,
    required this.fetchError,
  });

  final PolicyItem item;
  final String body;
  final String bodyStatus;
  final String fetchError;

  factory PolicyDetail.fromJson(Map<String, dynamic> json) {
    final rawItem = json['item'];
    return PolicyDetail(
      item: rawItem is Map<String, dynamic>
          ? PolicyItem.fromJson(rawItem)
          : const PolicyItem(
              id: '',
              source: '',
              section: '',
              title: '',
              url: '',
              org: '',
              docNo: '',
              pubDate: null,
              summary: '',
              kind: '',
              strength: 0,
              relevance: 0,
              tags: [],
              sectors: [],
              keyPoints: [],
              targets: [],
              event: '',
              bodyAllowed: false,
            ),
      body: '${json['body'] ?? ''}',
      bodyStatus: '${json['bodyStatus'] ?? 'empty'}',
      fetchError: '${json['fetchError'] ?? ''}',
    );
  }
}

class PolicyService {
  const PolicyService._();

  static const _overviewTimeout = Duration(seconds: 45);
  static const _detailTimeout = Duration(seconds: 30);

  /// 桌面端（file://）没有同源服务，直接复用已部署的线上聚合接口。
  static const String _remoteBase = 'https://37oldluswtsxugzbi2o.traesite.cn';

  static Uri _api(String path) {
    if (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') {
      return Uri.base.resolve(path);
    }
    return Uri.parse('$_remoteBase$path');
  }

  static Future<PolicyOverview> fetchOverview({
    int range = 30,
    bool force = false,
  }) async {
    final uri = _api(
      '/api/policy/overview?range=$range${force ? '&force=1' : ''}',
    );
    final response = await http.get(uri).timeout(_overviewTimeout);
    if (response.statusCode != 200) {
      throw Exception('政策接口返回 ${response.statusCode}');
    }
    final root = jsonDecode(utf8.decode(response.bodyBytes));
    if (root is! Map<String, dynamic>) {
      throw Exception('政策接口数据格式异常');
    }
    return PolicyOverview.fromJson(root);
  }

  static Future<PolicyDetail> fetchDetail(String id) async {
    final uri = _api('/api/policy/detail?id=${Uri.encodeQueryComponent(id)}');
    final response = await http.get(uri).timeout(_detailTimeout);
    if (response.statusCode != 200) {
      throw Exception('详情接口返回 ${response.statusCode}');
    }
    final root = jsonDecode(utf8.decode(response.bodyBytes));
    if (root is! Map<String, dynamic>) {
      throw Exception('详情数据格式异常');
    }
    return PolicyDetail.fromJson(root);
  }
}

int _intOf(dynamic value) {
  if (value is num) return value.round();
  return int.tryParse('${value ?? ''}') ?? 0;
}

double _doubleOf(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}') ?? 0;
}

DateTime? _dateOf(dynamic value) {
  final text = '${value ?? ''}';
  if (text.isEmpty) return null;
  final match = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
  if (match != null) {
    return DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }
  return DateTime.tryParse(text)?.toLocal();
}

String _dateLabel(DateTime? date) {
  if (date == null) return '';
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

List<String> _listOf(dynamic value) {
  if (value is! List) return const [];
  return value.map((row) => '$row').where((row) => row.isNotEmpty).toList();
}

List<T> _objectsOf<T>(dynamic value, T Function(Map<String, dynamic>) build) {
  if (value is! List) return const [];
  final list = <T>[];
  for (final row in value) {
    if (row is Map<String, dynamic>) list.add(build(row));
  }
  return list;
}
