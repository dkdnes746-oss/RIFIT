import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/showroom_profile.dart';
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;
import 'buyer_workspace_style.dart' show BuyerFocusSurface, buyerSidebarColor;
import 'vendor_bids_view.dart';
import 'vendor_showroom_profile.dart';
import 'workspace_controller.dart';

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 5, bottom: 3),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Color(0xFF385272),
            ),
          ),
          TextSpan(text: value),
        ],
      ),
    ),
  );
}

class RoleAlerts extends StatelessWidget {
  const RoleAlerts({super.key, required this.model});
  final WorkspaceController model;

  @override
  Widget build(BuildContext context) {
    final notices = model.bids
        .where(
          (bid) =>
              bid.kind == BidKind.public &&
              model.workspace.alertKinds.contains(BidKind.public) &&
              (bid.daysRemaining <= 7 || bid.changeNotice != null),
        )
        .take(8)
        .toList();
    return PageSurface(
      children: [
        const PageHeading('공고 알림', '공공 공고의 마감·변경과 관심 분야의 새 민간 공고를 확인하세요.'),
        Panel(
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('공공 입찰공고'),
                subtitle: model.subscriptionLimitsApplied
                    ? const Text('무료·유료 플랜')
                    : null,
                value: model.workspace.alertKinds.contains(BidKind.public),
                onChanged: model.busy
                    ? null
                    : (enabled) => model.setAlert(BidKind.public, enabled),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text('공공 공고 알림', style: Theme.of(context).textTheme.titleLarge),
        if (notices.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('현재 조건에 맞는 마감·정정 알림이 없습니다.'),
          ),
        for (final bid in notices)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(bid.title),
            subtitle: Text(
              '${bid.deadlineLabel}${bid.changeNotice == null ? '' : ' · 정정공고'}',
            ),
          ),
        const SizedBox(height: 18),
        VendorPrivateAlerts(model: model),
      ],
    );
  }
}

class RoleConsulting extends StatelessWidget {
  const RoleConsulting({super.key, required this.model});
  static const title = 'Consulting';
  final WorkspaceController model;

  @override
  Widget build(BuildContext context) => PageSurface(
    children: [
      Semantics(
        header: true,
        child: const Text(
          title,
          style: TextStyle(
            color: buyerSidebarColor,
            fontSize: 28,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        '위탁 범위와 평가 기준을 정리할 수 있도록 도입 컨설팅을 문의하세요.',
        style: TextStyle(color: Color(0xFF5D594F), fontSize: 14, height: 1.5),
      ),
      const SizedBox(height: 20),
      LayoutBuilder(
        builder: (context, constraints) {
          final inquiry = _inquiry();
          const guidance = _ConsultingGuidance();
          return constraints.maxWidth >= 700
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: inquiry),
                    const SizedBox(width: 24),
                    const Expanded(flex: 4, child: guidance),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [inquiry, const SizedBox(height: 18), guidance],
                );
        },
      ),
    ],
  );

  Widget _inquiry() => BuyerFocusSurface(
    color: const Color(0xFFFAF6EE),
    borderColor: const Color(0xFFE9DED0),
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'BPO 도입 상담',
          style: TextStyle(
            color: Color(0xFF3D3228),
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        if (model.subscriptionLimitsApplied) ...[
          const SizedBox(height: 7),
          const StatusLabel('유료 서비스 문의', accent: true),
        ],
        const SizedBox(height: 6),
        Text(
          model.isDemo
              ? '샘플 문의로 접수 흐름을 체험할 수 있습니다.'
              : '현재 회사 공간으로 컨설팅 문의를 접수합니다.',
          style: const TextStyle(
            color: Color(0xFF5D594F),
            fontSize: 14,
            height: 1.48,
          ),
        ),
        const SizedBox(height: 13),
        FilledButton.icon(
          onPressed: model.busy
              ? null
              : () => model.requestPaidService('consulting'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF49382C),
          ),
          icon: const Icon(Icons.chat_bubble_outline, size: 17),
          label: Text(model.isDemo ? '샘플 상담 문의' : '상담 문의 접수'),
        ),
      ],
    ),
  );
}

class _ConsultingGuidance extends StatelessWidget {
  const _ConsultingGuidance();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _ConsultingTopic(
        icon: Icons.checklist_outlined,
        title: '도입 범위 정리',
        description: '맡길 업무와 내부에 남길 업무를 구분하고, 운영 시간과 물량을 정리하세요.',
      ),
      Divider(height: 1, color: Color(0xFFE8E1D8)),
      _ConsultingTopic(
        icon: Icons.rule_outlined,
        title: '업체 선정 기준',
        description: '유사 실적, 인력 배치, 운영 품질처럼 비교할 항목과 우선순위를 정하세요.',
      ),
    ],
  );
}

class _ConsultingTopic extends StatelessWidget {
  const _ConsultingTopic({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title, description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF8B603E)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: buyerSidebarColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  color: Color(0xFF5D594F),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

const companyProfileLabel = 'Company Profile';

class RoleProfile extends StatelessWidget {
  const RoleProfile({
    super.key,
    required this.organization,
    this.subscriptionLimitsApplied = true,
    this.showroom,
    this.onPublisherSignIn,
  });
  final Organization organization;
  final bool subscriptionLimitsApplied;
  final ShowroomProfileStore? showroom;
  final VoidCallback? onPublisherSignIn;

  @override
  Widget build(BuildContext context) => PageSurface(
    children: [
      const PageHeading(companyProfileLabel, '연결된 회사 정보와 업무 권한을 확인하세요.'),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              organization.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const _Fact('회사 역할', '공급기업'),
            _Fact('업무 권한', organization.isAdmin ? '관리자' : '팀원'),
            if (subscriptionLimitsApplied)
              _Fact('현재 플랜', organization.hasPremiumAlerts ? '유료' : '무료'),
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (showroom case final store?)
        VendorShowroomProfile(store: store, canEdit: organization.isAdmin)
      else if (onPublisherSignIn case final signIn?)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('소속 회사의 Google 계정으로 로그인하면 홍보관 게시를 관리할 수 있습니다.'),
              TextButton(onPressed: signIn, child: const Text('Google로 로그인')),
            ],
          ),
        )
      else
        const Panel(child: Text('기업 홍보관 게시는 준비 중입니다.')),
    ],
  );
}
