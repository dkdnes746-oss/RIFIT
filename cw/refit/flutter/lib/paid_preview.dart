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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final work = _PreviewSection(
      title: '업무 구독',
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              colors.primary.withValues(alpha: .08),
              colors.surface,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    buyer ? '제안서 AI 심사' : 'AI 입찰 준비 분석',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  buyer
                      ? '제안서에서 ‘AI 예비 평가’를 실행해 요약, 항목별 점수와 근거를 살펴보세요.'
                      : '예시 공고에서 배점이 높은 항목과 제출에 필요한 자료를 확인하세요.',
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => navigate(sampleRoute),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  iconAlignment: IconAlignment.end,
                  label: Text(buyer ? '예시 제안서 열기' : '예시 공고 열기'),
                ),
              ],
            ),
          ),
        ),
        _PreviewLink(
          title: buyer ? '심사 보고서 내보내기' : '민간 입찰 알림',
          description: buyer
              ? '입력한 평가 점수를 보고서로 내려받습니다.'
              : '입찰 목록에서 민간 공고 알림을 설정합니다.',
          icon: buyer ? Icons.download_outlined : Icons.notifications_none,
          onTap: () => navigate(buyer ? sampleRoute : 'bids'),
        ),
      ],
    );
    final services = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!buyer) ...[
          _PreviewSection(
            title: '홍보 구독',
            children: [
              _PreviewLink(
                title: '홍보관 상단 노출',
                description: '광고 소개를 수정하고 노출·클릭·찜을 확인합니다.',
                icon: Icons.campaign_outlined,
                onTap: () => navigate('directory'),
              ),
            ],
          ),
          const SizedBox(height: 22),
        ],
        _PreviewSection(
          title: '건별 서비스',
          children: [
            _PreviewLink(
              title: '예시 견적 받아보기',
              description: buyer
                  ? '입찰 대행이나 현장 평가 지원의 예시 견적을 요청합니다.'
                  : '제안서 피드백이나 발표 리허설의 예시 견적을 요청합니다.',
              icon: Icons.receipt_long_outlined,
              onTap: () => navigate('billing'),
            ),
          ],
        ),
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 960),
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
          Text(
            '아래에서 기능을 골라 예시 자료로 체험해 보세요.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 26),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 720) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: work),
                    const SizedBox(width: 32),
                    Expanded(flex: 4, child: services),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [work, const SizedBox(height: 22), services],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PreviewSection extends StatelessWidget {
  const _PreviewSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        const Divider(height: 1),
        const SizedBox(height: 8),
        ...children,
      ],
    );
  }
}

class _PreviewLink extends StatelessWidget {
  const _PreviewLink({
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
  });

  final String title, description;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      minLeadingWidth: 26,
      horizontalTitleGap: 10,
      leading: Icon(icon, color: theme.colorScheme.primary, size: 21),
      title: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(description, style: const TextStyle(height: 1.4)),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, size: 19),
      onTap: onTap,
    );
  }
}
