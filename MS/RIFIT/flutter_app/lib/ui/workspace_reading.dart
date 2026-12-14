import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'workspace_design.dart';

typedef _ReadingItem = ({String slug, String title, String detail});

// The public onboarding already provides the full sample articles.
const _news = <_ReadingItem>[
  (
    slug: 'news-rebid-checklist',
    title: '재공고가 올라오면 다시 확인할 3가지',
    detail: '2026.12.09',
  ),
  (
    slug: 'news-submission-deadline',
    title: '공공입찰 공고에서 제출기한 확인하기',
    detail: '2026.12.08',
  ),
  (
    slug: 'news-rfp-sample-guide',
    title: '리핏 입찰 업무함 샘플 이용 안내',
    detail: '2026.12.07',
  ),
];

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

class WorkspaceReading extends StatelessWidget {
  const WorkspaceReading({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final narrow = box.maxWidth < 660;
      const news = _ReadingGroup(title: 'News', entries: _news);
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
              ? const Column(children: [news, SizedBox(height: 22), community])
              : const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: news),
                    SizedBox(width: 24),
                    Expanded(child: community),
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
  });
  final String title;
  final List<_ReadingItem> entries;
  final String? footer;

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
