import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'workspace_design.dart';

typedef _NewsItem = ({String slug, String title, String date});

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
