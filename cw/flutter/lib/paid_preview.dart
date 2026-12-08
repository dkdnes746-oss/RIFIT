import 'package:flutter/material.dart';

import 'workspace.dart';

class PaidPreviewPage extends StatelessWidget {
  const PaidPreviewPage({
    required this.workspace,
    required this.navigate,
    super.key,
  });
  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final role = buyer ? '사용기업' : '운영기업';
    final rfps = (workspace.data['rfps'] as List? ?? []).whereType<Map>();
    final sample = rfps
        .where(
          (record) =>
              record['id'] ==
              (buyer ? 'preview-rfp-review' : 'preview-rfp-public'),
        )
        .firstOrNull;
    final sampleRoute = sample == null
        ? (buyer ? 'review' : 'bids')
        : 'bidOpen:${sample['id']}';
    final primaryTitle = buyer ? '제안서 AI 심사' : 'AI 입찰 준비 분석';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final destinations = <(String, String, String, IconData)>[
      if (buyer)
        (
          '심사 보고서 내보내기',
          '입력한 평가 점수를 보고서로 내려받습니다.',
          sampleRoute,
          Icons.download_outlined,
        )
      else ...[
        (
          '홍보관 상단 노출',
          '광고 소개를 수정하고 노출·클릭·찜을 확인합니다.',
          'directory',
          Icons.campaign_outlined,
        ),
        (
          '민간 입찰 알림',
          '입찰 목록에서 민간 공고 알림을 설정합니다.',
          'bids',
          Icons.notifications_none,
        ),
      ],
      (
        '건별 서비스',
        buyer
            ? '입찰 대행이나 현장 평가 지원의 예시 견적을 받아봅니다.'
            : '제안서 피드백이나 발표 리허설의 예시 견적을 받아봅니다.',
        'billing',
        Icons.receipt_long_outlined,
      ),
    ];
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                '$role 유료 기능 체험',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text('예시 데이터로 바로 이용할 수 있습니다. 이용료는 0원입니다.'),
            const SizedBox(height: 24),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      primaryTitle,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      buyer
                          ? '예시 제안서를 열고 AI 요약, 항목별 예비 점수와 근거 페이지를 확인하세요.'
                          : '예시 공고를 열어 배점이 높은 항목과 제출 준비에 필요한 자료를 살펴보세요.',
                      style: TextStyle(color: colors.onPrimaryContainer),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => navigate(sampleRoute),
                      icon: const Icon(Icons.arrow_forward, size: 18),
                      iconAlignment: IconAlignment.end,
                      label: Text(buyer ? '예시 제안서 열기' : '예시 공고 열기'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            for (final (title, description, route, icon) in destinations) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon, color: colors.primary),
                title: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(description),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => navigate(route),
              ),
              const Divider(),
            ],
          ],
        ),
      ),
    );
  }
}
