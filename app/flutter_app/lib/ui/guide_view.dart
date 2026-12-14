import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

class GuideView extends StatelessWidget {
  const GuideView({super.key, this.topic});
  final String? topic;

  @override
  Widget build(BuildContext context) {
    final sections = switch (topic) {
      'standards' => (
        title: '업체 정보 기준',
        lead: '리핏은 운영사의 전문성과 재무 정보를 출처와 함께 표시합니다.',
        items: const [
          (
            title: '업무 전문성',
            detail: '물류 인력 운영, 고객 상담, 현장 인력 운영, 급여·인사 운영 등 업무 분야를 확인하세요.',
          ),
          (
            title: '3개년 재무 흐름',
            detail: '매출액·영업이익·현금유동비의 기준일과 출처를 대조하세요. 확인되지 않은 수치는 미확인으로 표시합니다.',
          ),
        ],
        actions: const [(label: '업체 비교 보기', path: '/compare')],
      ),
      'support' => (
        title: '문의하기',
        lead: '필요한 서비스의 문의를 회사 공간에서 접수할 수 있습니다.',
        items: const [
          (
            title: 'BPO 도입기업',
            detail: '위탁 범위와 업체 선정 기준이 필요하면 도입 컨설팅을, 입찰 준비가 필요하면 입찰 대행을 문의하세요.',
          ),
          (
            title: 'BPO 운영기업',
            detail: '민간 공개입찰 알림은 유료 기능입니다. 이용 범위와 문의 방법을 확인하세요.',
          ),
        ],
        actions: const [
          (label: '도입 컨설팅 문의', path: '/solutions/consulting'),
          (label: '입찰 대행 문의', path: '/solutions/bid-agency'),
          (label: '민간 입찰 알림 문의', path: '/solutions/vendor-paid'),
        ],
      ),
      _ => (
        title: '리핏 이용 방법',
        lead: '회사 유형에 맞춰 운영사를 찾거나 입찰을 준비하세요.',
        items: const [
          (
            title: '도입기업',
            detail: '업무 분야별 업체를 비교하고 입찰을 등록하세요. RFP를 등록한 기업은 업체 비교와 AI 매칭을 이용할 수 있습니다.',
          ),
          (
            title: '운영기업',
            detail: '공공·민간 입찰을 검색하고 관심 공고를 저장하세요. RFP 보관함에서 요구 서류와 제출 이력을 관리할 수 있습니다.',
          ),
          (
            title: '팀으로 이용하기',
            detail: 'Google 계정으로 로그인하고 회사 공간을 만들거나 팀원의 초대 코드로 참여하세요.',
          ),
        ],
        actions: const [
          (label: '입찰 공고 보기', path: '/bids'),
          (label: '업체 비교 보기', path: '/compare'),
          (label: '회사 공간 열기', path: '/workspace'),
        ],
      ),
    };
    final theme = Theme.of(context);
    return PageSurface(
      children: [
        PageHeading(sections.title, sections.lead),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in sections.items) ...[
                Text(item.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(item.detail),
                const SizedBox(height: 16),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final action in sections.actions)
                    OutlinedButton(
                      onPressed: () => context.go(action.path),
                      child: Text(action.label),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
