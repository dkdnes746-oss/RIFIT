import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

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

Future<List<_ReadingItem>> _loadApprovedNews() async {
  if (!kIsWeb) return const [];
  final endpoint = Uri.base
      .resolve('/api/hr-news')
      .replace(queryParameters: {'latest': '1'});
  final response = await http.get(endpoint).timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) throw StateError('뉴스 조회 실패');
  final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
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
