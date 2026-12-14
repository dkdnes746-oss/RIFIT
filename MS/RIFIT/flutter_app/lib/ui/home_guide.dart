import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'app.dart' show Panel, StatusLabel;

typedef _Step = ({String title, String detail, String path, IconData icon});

const _workflows = <CompanyRole, List<_Step>>{
  CompanyRole.buyer: [
    (
      title: '운영사 비교',
      detail: '업무 전문성과 3개년 재무 정보를 비교합니다.',
      path: '/compare',
      icon: Icons.bar_chart_rounded,
    ),
    (
      title: '입찰 등록',
      detail: '업무 분야와 마감일을 정해 공고를 공개합니다.',
      path: '/rfp/register',
      icon: Icons.post_add_rounded,
    ),
    (
      title: '운영사 매칭',
      detail: 'RFP를 등록한 뒤 업무 분야에 맞는 운영사를 찾아봅니다.',
      path: '/rfp/matching',
      icon: Icons.auto_awesome_outlined,
    ),
  ],
  CompanyRole.vendor: [
    (
      title: '공고 탐색',
      detail: '업무 분야와 마감일을 확인하고 관심 공고를 저장합니다.',
      path: '/bids',
      icon: Icons.search_rounded,
    ),
    (
      title: 'RFP 준비',
      detail: '요구사항과 원문 근거를 확인하고 필요한 서류를 점검합니다.',
      path: '/archive',
      icon: Icons.fact_check_outlined,
    ),
    (
      title: '제출 기록',
      detail: '제안서·견적서와 제출 일시를 회사 이력으로 남깁니다.',
      path: '/archive?view=history',
      icon: Icons.folder_copy_outlined,
    ),
  ],
};

class HomeWorkflow extends StatefulWidget {
  const HomeWorkflow({super.key});

  @override
  State<HomeWorkflow> createState() => _HomeWorkflowState();
}

class _HomeWorkflowState extends State<HomeWorkflow> {
  var role = CompanyRole.vendor;

  @override
  Widget build(BuildContext context) {
    final steps = _workflows[role]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final option in const [
                CompanyRole.buyer,
                CompanyRole.vendor,
              ])
                ChoiceChip(
                  label: Text(option.label),
                  selected: role == option,
                  onSelected: (_) => setState(() => role = option),
                ),
            ],
          ),
        ),
        const SizedBox(height: 25),
        LayoutBuilder(
          builder: (context, size) {
            final cards = [
              for (var index = 0; index < steps.length; index += 1)
                _WorkflowStep(step: steps[index], number: index + 1),
            ];
            if (size.maxWidth < 740) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < cards.length; index += 1) ...[
                    if (index > 0) const SizedBox(height: 10),
                    cards[index],
                  ],
                ],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < cards.length; index += 1) ...[
                    if (index > 0) const SizedBox(width: 14),
                    Expanded(child: cards[index]),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _WorkflowStep extends StatelessWidget {
  const _WorkflowStep({required this.step, required this.number});
  final _Step step;
  final int number;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(step.icon, color: accent, size: 23),
                  const SizedBox(width: 9),
                  StatusLabel('$number단계', accent: true),
                ],
              ),
              const SizedBox(height: 10),
              Text(step.title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 5),
              Text(
                step.detail,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: TextButton(
              onPressed: () => context.go(step.path),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 3),
              ),
              child: Text('${step.title} 열기'),
            ),
          ),
        ],
      ),
    );
  }
}

const _questions = [
  (
    question: '리핏에서 어떤 운영사를 비교할 수 있나요?',
    answer: '업무 분야별 운영사의 전문성과 3개년 매출액, 영업이익, 현금유동비를 확인할 수 있습니다. 재무 정보의 출처와 기준일을 함께 표시합니다.',
  ),
  (
    question: '무료로 이용할 수 있는 기능은 무엇인가요?',
    answer: '도입기업은 월 3회 업무 분야별 업체 비교를 이용할 수 있습니다. 운영기업은 공공 입찰 알림과 RFP 보관함을 무료로 사용할 수 있습니다.',
  ),
  (
    question: 'RFP 보관함에서 무엇을 확인할 수 있나요?',
    answer: '원문의 요구 서류와 준비 상태를 확인하고, 제안서와 견적서 등의 제출본과 제출 일시를 기록할 수 있습니다.',
  ),
  (
    question: '팀에서 입찰 기록을 함께 관리하려면 어떻게 하나요?',
    answer: 'Google 계정으로 로그인해 회사 공간을 만들거나 팀원이 보낸 초대 코드로 참여하세요. 입찰 이력은 회사 공간에 보관됩니다.',
  ),
];

class HomeQuestions extends StatelessWidget {
  const HomeQuestions({super.key});

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in _questions) ...[
          const Divider(height: 1),
          ExpansionTile(
            title: Text(
              item.question,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            minTileHeight: 58,
            tilePadding: const EdgeInsets.symmetric(horizontal: 3),
            childrenPadding: const EdgeInsets.fromLTRB(3, 0, 25, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            shape: const Border(),
            collapsedShape: const Border(),
            children: [
              Text(
                item.answer,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
        const Divider(height: 1),
      ],
    ),
  );
}
