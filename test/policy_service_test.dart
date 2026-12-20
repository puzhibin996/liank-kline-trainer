import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/services/policy_service.dart';

const _sample = {
  'cacheUpdatedAt': '2026-12-16T02:30:00.000Z',
  'range': 30,
  'nextSyncInSeconds': 420,
  'intervalSeconds': 600,
  'sources': [
    {'id': 'gov', 'name': '中国政府网政策库', 'ok': true, 'count': 120, 'ms': 880},
    {
      'id': 'stats',
      'name': '国家统计局',
      'ok': false,
      'count': 0,
      'ms': 18000,
      'stale': true,
      'error': 'HTTP 403',
    },
  ],
  'kpi': {
    'decisionCount': 216,
    'ongoingMeetings': 1,
    'upcomingNodes': 6,
    'topField': '货币金融',
    'highLevel': 9,
  },
  'items': [
    {
      'id': 'gov-gongwen-1',
      'source': '中国政府网政策库',
      'section': '国务院文件',
      'title': '生产安全事故隐患排查治理条例',
      'url': 'https://www.gov.cn/zhengce/zhengceku/202612/content_1.htm',
      'org': '国务院',
      'docNo': '国令第853号',
      'pubDate': '2026-12-15',
      'summary': '国务院令第853号公布本条例，自2027年1月1日起施行。',
      'kind': '条例',
      'strength': 5,
      'relevance': 5,
      'tags': ['监管安全'],
      'sectors': ['计算机'],
      'keyPoints': ['自2027年1月1日起施行'],
      'targets': [
        {'text': '2027年1月1日起', 'kind': '时间节点'},
      ],
      'event': '',
      'bodyAllowed': true,
    },
    {
      'id': 'media-1',
      'source': '新浪财经',
      'title': '央行开展逆回购操作',
      'url': '',
      'org': '',
      'docNo': '',
      'pubDate': '2026-12-16',
      'summary': '央行开展7天期逆回购操作。',
      'kind': '其他',
      'strength': 3,
      'relevance': 3,
      'tags': ['货币金融'],
      'sectors': ['银行'],
      'keyPoints': [],
      'targets': [],
      'bodyAllowed': false,
    },
  ],
  'meetings': [
    {
      'id': 'recurring-cewc',
      'type': 'gov',
      'name': '中央经济工作会议',
      'start': '2026-12-15',
      'end': '2026-12-17',
      'city': '北京',
      'host': '中共中央、国务院',
      'agenda': ['定调次年经济政策'],
      'sectors': [],
      'status': '进行中',
      'confidence': {'label': '惯例推算', 'basis': '历年多在12月中旬召开'},
      'decisions': ['定调次年经济政策'],
      'reports': [
        {
          'title': '中央财办详解会议精神',
          'url': 'https://www.sse.com.cn/a.shtml',
          'source': '上海证券交易所',
          'date': '2026-12-14',
        },
      ],
    },
  ],
  'industryEvents': [
    {
      'id': 'industry-世界人工智能大会-2027',
      'type': 'industry',
      'name': '世界人工智能大会',
      'start': '2027-07-04',
      'end': '2027-07-07',
      'city': '上海',
      'host': 'worldaic.com.cn',
      'agenda': ['大模型'],
      'sectors': ['人工智能'],
      'status': '未召开',
      'confidence': {'label': '惯例推算', 'basis': '按历年月份推算'},
      'decisions': [],
      'reports': [],
      'website': 'https://www.worldaic.com.cn/',
    },
  ],
  'conclusions': [
    {
      'id': 'conclusion-density',
      'type': 'density',
      'title': '政策发布密度',
      'metric': '216 条',
      'detail': '近 30 天 216 条，上一周期 180 条，环比 +20%。',
      'basis': '按发布日期统计去重后的条数。',
      'confidence': '高',
      'evidence': [
        {
          'id': 'gov-gongwen-1',
          'title': '生产安全事故隐患排查治理条例',
          'url': 'https://www.gov.cn/zhengce/zhengceku/202612/content_1.htm',
          'source': '中国政府网政策库',
          'date': '2026-12-15',
        },
      ],
    },
  ],
  'outlook': {
    'stance': '偏支持',
    'headline': '偏支持：货币金融、产业 是主要抓手，执行落地为主',
    'summary': '近 30 天共采集 216 条决策与会议信息，环比 +20%。',
    'drivers': [
      {'label': '政策取向', 'value': '偏支持（+7）', 'note': '支持类 62 条 / 约束类 55 条'},
    ],
    'risks': ['判断仅基于公开文本与规则，未纳入市场定价。'],
    'confidence': '高',
    'basis': '按标题与摘要命中支持或约束关键词计数。',
    'evidence': [
      {
        'id': 'gov-gongwen-1',
        'title': '生产安全事故隐患排查治理条例',
        'url': 'https://www.gov.cn/zhengce/zhengceku/202612/content_1.htm',
        'source': '中国政府网政策库',
        'date': '2026-12-15',
      },
    ],
  },
  'fieldStats': [
    {'name': '货币金融', 'count': 60, 'share': 27.8},
    {'name': '产业', 'count': 40, 'share': 18.5},
  ],
  'sectorStats': [
    {'name': '银行', 'count': 33},
  ],
  'agenda': [
    {
      'id': 'recurring-lpr',
      'name': 'LPR 报价发布',
      'date': '2026-12-20',
      'status': '未召开',
      'type': 'gov',
      'confidence': '惯例推算',
      'city': '上海',
    },
  ],
};

void main() {
  test('政策概览解析：来源健康、KPI、条目与结论', () {
    final data = PolicyOverview.fromJson(
      jsonDecode(jsonEncode(_sample)) as Map<String, dynamic>,
    );

    expect(data.decisionCount, 216);
    expect(data.ongoingMeetings, 1);
    expect(data.topField, '货币金融');
    expect(data.sources.length, 2);
    expect(data.healthySources, 1);
    expect(data.hasFailure, isTrue);

    expect(data.items.length, 2);
    final rule = data.items.first;
    expect(rule.kind, '条例');
    expect(rule.strength, 5);
    expect(rule.dateLabel, '2026-12-15');
    expect(rule.targets.single.kind, '时间节点');
    expect(rule.bodyAllowed, isTrue);
    expect(data.items.last.bodyAllowed, isFalse);

    expect(data.meetings.single.isOngoing, isTrue);
    expect(data.meetings.single.isInferred, isTrue);
    expect(data.meetings.single.basis, '历年多在12月中旬召开');
    expect(data.industryEvents.single.isIndustry, isTrue);
    expect(data.conclusions.single.evidence.single.source, '中国政府网政策库');
    expect(data.outlook?.stance, '偏支持');
    expect(data.outlook?.drivers.single.label, '政策取向');
    expect(data.outlook?.risks, isNotEmpty);
    expect(data.topFields.first.name, '货币金融');
    expect(data.agenda.single.confidence, '惯例推算');
  });

  test('详情解析：正文状态与原文链接', () {
    final detail = PolicyDetail.fromJson({
      'item': (_sample['items']! as List)[0],
      'body': '第一条 为了加强生产安全事故隐患排查治理……',
      'bodyStatus': 'fetched',
      'fetchError': '',
    });

    expect(detail.bodyStatus, 'fetched');
    expect(detail.item.url, contains('gov.cn'));
    expect(detail.body, contains('隐患排查'));

    final fallback = PolicyDetail.fromJson({
      'item': (_sample['items']! as List)[1],
      'body': '',
      'bodyStatus': 'restricted',
      'fetchError': '媒体源仅保存标题、摘要与原文链接',
    });
    expect(fallback.body.isEmpty, isTrue);
    expect(fallback.bodyStatus, 'restricted');
  });

  test('缺失字段不抛异常', () {
    final data = PolicyOverview.fromJson(const <String, dynamic>{});
    expect(data.items, isEmpty);
    expect(data.meetings, isEmpty);
    expect(data.topField, '暂无');
    expect(data.sources, isEmpty);
    expect(data.outlook, isNull);
  });
}
