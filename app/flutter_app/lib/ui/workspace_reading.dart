import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import 'workspace_design.dart';

typedef _NewsItem = ({String slug, String title, String date});
typedef _CommunityItem = ({String title, String category, String body});

const _news = <_NewsItem>[
  (
    slug: 'news-rebid-checklist',
    title: '재공고가 올라오면 다시 확인할 3가지',
    date: '2026.12.09',
  ),
  (
    slug: 'news-submission-deadline',
    title: '공공입찰 공고에서 제출기한 확인하기',
    date: '2026.12.08',
  ),
  (
    slug: 'news-rfp-sample-guide',
    title: '리핏 입찰 업무함 샘플 이용 안내',
    date: '2026.12.07',
  ),
];

const _buyerPosts = <_CommunityItem>[
  (
    title: '협력사 제안서, 어떤 항목부터 비교하시나요?',
    category: '실무 Q&A',
    body:
        '제안서마다 인력 배치와 견적 항목을 나누는 방식이 다릅니다. 저희는 먼저 업무 범위와 포함 비용을 맞춰 보고 있습니다. '
        '유사 실적이나 교대 인력 계획은 어느 단계에서 비교하시나요?',
  ),
];

const _vendorPosts = <_CommunityItem>[
  (
    title: '다른 사업장의 물류 실적도 제출할 수 있나요?',
    category: '입찰·RFP',
    body:
        '같은 법인이 다른 사업장에서 수행한 물류 운영 실적이 있습니다. 현재 공고는 유사 업무의 실적증명서를 요구하는데, '
        '실제 수행 범위와 계약 주체를 어떤 기준으로 확인하시는지 궁금합니다.',
  ),
  (
    title: '담당자 변경 시 입찰서류 어떻게 인계하시나요?',
    category: '현장 운영',
    body:
        '담당자가 바뀌는 시기에 제출한 제안서 버전과 견적 근거를 찾느라 시간이 걸렸습니다. 지금은 공고별로 마감, 최종 제출 파일, '
        '미완료 업무를 한 곳에 적고 있습니다. 함께 남겨 두면 좋은 항목이 있을까요?',
  ),
];

class WorkspaceReading extends StatelessWidget {
  const WorkspaceReading({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Material(
      color: workspaceWarm,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text('News', style: theme.titleLarge),
                ),
                Text('예시 콘텐츠', style: theme.bodySmall),
              ],
            ),
            const SizedBox(height: 6),
            for (final item in _news) ...[
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  item.title,
                  style: theme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(item.date, style: theme.bodySmall),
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
          ],
        ),
      ),
    );
  }
}

class WorkspaceCommunity extends StatelessWidget {
  const WorkspaceCommunity({super.key, required this.role});

  final CompanyRole role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final (title, posts) = switch (role) {
      CompanyRole.buyer => ('사용기업 커뮤니티', _buyerPosts),
      CompanyRole.vendor => ('공급기업 커뮤니티', _vendorPosts),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: theme.headlineMedium),
        ),
        const SizedBox(height: 8),
        Text('같은 역할의 기업이 남긴 실무 질문과 사례를 확인하세요.', style: theme.bodyMedium),
        const SizedBox(height: 18),
        Text('예시 게시글', style: theme.bodySmall),
        const SizedBox(height: 8),
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: workspaceLine),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, post) in posts.indexed) ...[
                if (index > 0) const Divider(height: 1),
                ExpansionTile(
                  key: ValueKey(post.title),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  title: Text(
                    post.title,
                    style: theme.titleMedium,
                  ),
                  subtitle: Text(post.category, style: theme.bodySmall),
                  children: [Text(post.body, style: theme.bodyMedium)],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
