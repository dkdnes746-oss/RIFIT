import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app.dart' show PageHeading, PageSurface;
import 'workspace_design.dart';

typedef _ReadingItem = ({String slug, String title, String detail});

const _community = <_ReadingItem>[
  (
    slug: 'community-logistics-reference',
    title: '다른 사업장의 물류 실적도 제출할 수 있나요?',
    detail: '공급기업',
  ),
  (
    slug: 'community-proposal-comparison',
    title: '협력사 제안서, 어떤 항목부터 비교하시나요?',
    detail: '사용기업',
  ),
  (
    slug: 'community-bid-handover',
    title: '담당자 변경 시 입찰서류 어떻게 인계하시나요?',
    detail: '공급기업',
  ),
];

Future<Map<String, dynamic>> _publicNews(Map<String, String> query) async {
  if (!kIsWeb) return const {'rows': []};
  final endpoint = Uri.base
      .resolve('/api/hr-news')
      .replace(queryParameters: query);
  final response = await http.get(endpoint).timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) throw StateError('뉴스 조회 실패');
  return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
}

Future<List<_ReadingItem>> _loadApprovedNews() async {
  final data = await _publicNews({'latest': '1'});
  return [
    for (final row in (data['rows'] as List).whereType<Map>())
      (
        slug:
            'news-detail?${Uri(queryParameters: {'id': row['id'] as String, 'tab': row['tab'] as String}).query}',
        title: row['title'] as String,
        detail:
            '${row['sourceName']} · ${(row['postedOn'] as String).replaceAll('-', '.')}',
      ),
  ];
}

class BuyerWorkspaceNews extends StatefulWidget {
  const BuyerWorkspaceNews({super.key});

  @override
  State<BuyerWorkspaceNews> createState() => _BuyerWorkspaceNewsState();
}

class _BuyerWorkspaceNewsState extends State<BuyerWorkspaceNews> {
  final _rows = <Map>[];
  String? _cursor;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await _publicNews({'tab': 'news', 'cursor': ?_cursor});
      if (!mounted) return;
      setState(() {
        _rows.addAll((page['rows'] as List).whereType<Map>());
        _cursor = page['next'] as String?;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageSurface(
    children: [
      const PageHeading('News', '인사·노무 소식과 BPO 업계 동향을 살펴보세요.'),
      const Divider(height: 1),
      for (final row in _rows) ...[
        _BuyerNewsRow(row: row),
        const Divider(height: 1),
      ],
      if (_loading)
        const LinearProgressIndicator(semanticsLabel: '뉴스 불러오는 중')
      else if (_failed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('소식을 불러오지 못했습니다.'),
          subtitle: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: _load, child: const Text('다시 불러오기')),
          ),
        )
      else if (_rows.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('공개된 소식이 없습니다.'),
        )
      else if (_cursor != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: _load, child: const Text('소식 더 보기')),
        ),
    ],
  );
}

class _BuyerNewsRow extends StatelessWidget {
  const _BuyerNewsRow({required this.row});
  final Map row;
  static const _topics = {
    'wage': '임금·근로시간',
    'minimum-wage': '최저임금',
    'dispatch': '파견·도급',
    'illegal-dispatch': '불법파견',
    'safety': '산업안전',
    'relations': '노사관계',
    'employment': '고용지원',
    'bpo': 'BPO 업계',
  };

  @override
  Widget build(BuildContext context) {
    final title = row['title'] as String;
    final url = row['url'];
    final link = url is String ? Uri.tryParse(url) : null;
    final canOpen =
        link != null &&
        ['http', 'https'].contains(link.scheme) &&
        link.host.isNotEmpty;
    final kind = switch (row['kind']) {
      'article' => '언론 기사',
      'policy' => '고용노동 정책',
      'proposal' => '입법예고',
      _ => 'News',
    };
    final topics = [
      for (final topic in (row['topics'] as List? ?? const [])) ?_topics[topic],
    ];
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: canOpen
          ? () => launchUrl(link, webOnlyWindowName: '_blank')
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      WorkspaceStatus(kind),
                      for (final topic in topics) WorkspaceStatus(topic),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(title, style: text.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    "${row['sourceName']} · ${row['postedOn']}",
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
            if (canOpen) ...[
              const SizedBox(width: 10),
              const Icon(Icons.north_east, size: 16, semanticLabel: '원문 보기'),
            ],
          ],
        ),
      ),
    );
  }
}

class WorkspaceReading extends StatefulWidget {
  const WorkspaceReading({super.key});

  @override
  State<WorkspaceReading> createState() => _WorkspaceReadingState();
}

class _WorkspaceReadingState extends State<WorkspaceReading> {
  late final _news = _loadApprovedNews();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final narrow = box.maxWidth < 660;
      final news = FutureBuilder<List<_ReadingItem>>(
        future: _news,
        builder: (context, snapshot) => _ReadingGroup(
          title: '인사·노무 뉴스',
          entries: snapshot.data ?? const [],
          allLink: 'news',
          footer: snapshot.connectionState != ConnectionState.done
              ? '소식을 불러오는 중입니다.'
              : snapshot.hasError
              ? '소식을 불러오지 못했습니다.'
              : snapshot.data?.isEmpty == true
              ? '공개된 소식이 없습니다.'
              : null,
        ),
      );
      const community = _ReadingGroup(
        title: '커뮤니티',
        entries: _community,
        footer: '답변 수 자료 없음',
      );
      return Material(
        color: workspaceWarm,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: narrow
              ? Column(children: [news, const SizedBox(height: 22), community])
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: news),
                    const SizedBox(width: 24),
                    const Expanded(child: community),
                  ],
                ),
        ),
      );
    },
  );
}

class _ReadingGroup extends StatelessWidget {
  const _ReadingGroup({
    required this.title,
    required this.entries,
    this.footer,
    this.allLink,
  });
  final String title;
  final List<_ReadingItem> entries;
  final String? footer;
  final String? allLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: theme.titleLarge),
            ),
            if (allLink case final link?)
              TextButton(
                onPressed: () => launchUrl(
                  Uri.base.resolve('../#$link'),
                  webOnlyWindowName: '_blank',
                ),
                child: const Text('전체 보기'),
              )
            else
              Text('예시 콘텐츠', style: theme.bodySmall),
          ],
        ),
        const SizedBox(height: 6),
        for (final item in entries) ...[
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              item.title,
              style: theme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(item.detail, style: theme.bodySmall),
            trailing: const Icon(
              Icons.open_in_new,
              size: 16,
              color: workspaceNavy,
            ),
            onTap: () => launchUrl(
              Uri.base.resolve('../#${item.slug}'),
              webOnlyWindowName: '_blank',
            ),
          ),
        ],
        if (footer case final note?) Text(note, style: theme.bodySmall),
      ],
    );
  }
}
