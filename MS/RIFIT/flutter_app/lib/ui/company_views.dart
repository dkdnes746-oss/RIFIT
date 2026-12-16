import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'app.dart';
import 'archive_view.dart' show textPrompt;
import 'workspace_controller.dart';

const categories = ['물류 인력 운영', '고객 상담', '현장 인력 운영', '급여·인사 운영'];

enum RfpEntry { register, match }

class CompareView extends StatefulWidget {
  const CompareView({super.key, required this.model, this.entry});
  final WorkspaceController model;
  final RfpEntry? entry;
  @override
  State<CompareView> createState() => _CompareViewState();
}

class _CompareViewState extends State<CompareView> {
  String category = categories.first;
  String metric = 'sales';
  static const metrics = {
    'sales': '매출액',
    'profit': '영업이익',
    'liquidity': '현금유동비',
  };
  late final TextEditingController rfpTitle = TextEditingController();

  WorkspaceController get model => widget.model;
  @override
  void dispose() {
    rfpTitle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final theme = Theme.of(context);
      final comparison = model.comparison;
      if (widget.entry case final entry?) {
        final matching = entry == RfpEntry.match;
        return PageSurface(
          children: [
            PageHeading(
              matching ? '운영사 AI 매칭' : '입찰 등록',
              matching
                  ? '입찰 분야와 조건에 맞는 운영사를 찾아보세요.'
                  : '입찰 내용과 마감일을 입력해 운영기업에 공개하세요.',
            ),
            if (!matching)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('등록한 공고의 이력 조회·수정·취소는 준비 중입니다.'),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: WorkspaceGate(
                  model: model,
                  role: CompanyRole.buyer,
                  child: _rfpPanel(context),
                ),
              ),
            ),
          ],
        );
      }
      return PageSurface(
        children: [
          const PageHeading('업체 비교', '운영사의 업무 전문성과 3개년 재무 흐름을 같은 기준으로 확인하세요.'),
          WorkspaceGate(
            model: model,
            role: CompanyRole.buyer,
            child: SplitPane(
              main: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('업무 분야별 운영사', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: [
                        for (final option in categories)
                          ChoiceChip(
                            label: Text(option),
                            selected: category == option,
                            onSelected: model.busy
                                ? null
                                : (_) => setState(() => category = option),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: model.busy
                          ? null
                          : () => model.compare(category),
                      child: const Text('업체 비교 보기'),
                    ),
                    if (comparison != null) ...[
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 7,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final entry in metrics.entries)
                            ChoiceChip(
                              label: Text(entry.value),
                              selected: metric == entry.key,
                              onSelected: (_) =>
                                  setState(() => metric = entry.key),
                            ),
                          if (model.subscriptionLimitsApplied)
                            StatusLabel(
                              comparison.remaining == null
                                  ? 'RFP 등록 · 무제한'
                                  : '이번 달 남은 무료 조회 ${comparison.remaining}회',
                              accent: true,
                            ),
                        ],
                      ),
                      if (comparison.suppliers.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text('이 분야에서 확인할 수 있는 업체 자료가 없습니다.'),
                        ),
                      for (final supplier in comparison.suppliers) ...[
                        const SizedBox(height: 16),
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        Text(supplier.name, style: theme.textTheme.titleMedium),
                        Text(supplier.expertise),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 14,
                          runSpacing: 5,
                          children: [
                            for (var i = 0; i < comparison.years.length; i++)
                              _Value(
                                year: comparison.years[i],
                                value: (supplier.metrics[metric] ?? const [])
                                    .elementAtOrNull(i),
                                unit: metric == 'liquidity' ? '배' : '억 원',
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '출처 · ${supplier.source ?? '미확인'}  /  기준일 · ${supplier.verifiedAt ?? '미확인'}',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              side: _rfpPanel(context),
            ),
          ),
        ],
      );
    },
  );

  Widget _rfpPanel(BuildContext context) {
    final theme = Theme.of(context);
    final matching = widget.entry == RfpEntry.match;
    final registered = model.organization?.hasPublishedRfp == true;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.entry == null) ...[
            Text('RFP 등록', style: theme.textTheme.titleLarge),
            const SizedBox(height: 7),
          ],
          Text(
            matching
                ? 'AI 매칭은 RFP를 등록한 도입기업에서 이용할 수 있습니다.'
                : '입찰을 등록한 기업은 업체 비교와 AI 매칭을 이용할 수 있습니다.',
          ),
          const SizedBox(height: 12),
          if (matching && !registered)
            FilledButton(
              onPressed: () => context.go('/rfp/register'),
              child: const Text('입찰 먼저 등록하기'),
            )
          else ...[
            if (widget.entry != null) ...[
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: '업무 분야'),
                items: [
                  for (final option in categories)
                    DropdownMenuItem(value: option, child: Text(option)),
                ],
                onChanged: model.busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => category = value);
                      },
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: rfpTitle,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: matching ? '매칭에 사용할 입찰명' : '공개할 입찰명',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!matching)
                  FilledButton(
                    onPressed: model.busy ? null : () => _publish(context),
                    child: const Text('마감일 선택'),
                  ),
                if (matching || (widget.entry == null && registered))
                  OutlinedButton(
                    onPressed: model.busy
                        ? null
                        : () async {
                            final title = rfpTitle.text.trim();
                            if (title.length < 2) {
                              _show(context, '매칭에 사용할 입찰명을 입력하세요.');
                              return;
                            }
                            await model.matchRfp(title, category);
                          },
                    child: Text(model.isDemo ? '예시 AI 매칭' : 'AI 매칭'),
                  ),
              ],
            ),
            if (widget.entry != RfpEntry.register && model.matches != null) ...[
              const SizedBox(height: 13),
              Text('매칭 결과', style: theme.textTheme.titleMedium),
              if (model.matches!.isEmpty) const Text('현재 조건에 맞는 운영사 자료가 없습니다.'),
              for (final row in model.matches!)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Text([row['name'], row['reason']].join(' · ')),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _publish(BuildContext context) async {
    final title = rfpTitle.text.trim();
    if (title.length < 2) {
      _show(context, '공개할 입찰명을 두 글자 이상 입력하세요.');
      return;
    }
    final kst = DateTime.now().toUtc().add(const Duration(hours: 9));
    final today = DateTime(kst.year, kst.month, kst.day);
    final date = await showDatePicker(
      context: context,
      initialDate: today.add(const Duration(days: 7)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: '공고 마감일 · 한국 시간 23:59',
    );
    if (date == null || !context.mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('민간 공개입찰 등록'),
        content: const Text('입찰명과 회사명, 분야, 마감일이 공고 목록에 공개됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('공개 등록'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    await model.publishRfp(
      title,
      category,
      DateTime.utc(date.year, date.month, date.day, 14, 59),
    );
  }
}

class _Value extends StatelessWidget {
  const _Value({required this.year, required this.value, required this.unit});
  final int year;
  final double? value;
  final String unit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = value == null
        ? '미확인'
        : '${value == value!.roundToDouble() && unit != '배' ? value!.toStringAsFixed(0) : value!.toStringAsFixed(1)} $unit';
    return SizedBox(
      width: 98,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            year.toString(),
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          Text(shown, style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }
}

class PlansView extends StatelessWidget {
  const PlansView({super.key, required this.model, this.service});
  final WorkspaceController model;
  final String? service;

  static const _services = {
    'consulting': (
      title: 'BPO 도입 컨설팅',
      body: '위탁 범위와 운영사 평가 기준을 정리하고, 우리 회사에 맞는 업체 비교 방법을 상담하세요.',
      label: '컨설팅 문의',
    ),
    'bid-agency': (
      title: '입찰 대행',
      body: '입찰 요구사항과 제출 일정, 필요한 문서의 준비 범위를 먼저 확인하세요.',
      label: '입찰 대행 문의',
    ),
    'vendor-paid': (
      title: '민간 입찰 알림',
      body: '운영기업 유료 기능으로 민간 공개입찰 공고를 놓치지 않도록 알림을 설정할 수 있습니다.',
      label: '민간 입찰 알림 문의',
    ),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final theme = Theme.of(context);
      if (_services[service] case final details?) {
        return PageSurface(
          children: [
            PageHeading(details.title, details.body),
            Panel(
              child: Row(
                children: [
                  const StatusLabel('유료', accent: true),
                  const SizedBox(width: 8),
                  Flexible(
                    child: _ServiceButton(
                      model: model,
                      service: service!,
                      label: details.label,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }
      return PageSurface(
        children: [
          const PageHeading('이용 요금', '회사 유형과 이용 조건별 제공 기능입니다.'),
          SplitPane(
            main: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('운영기업', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 10),
                  const _PlanLine('무료', '공공기관 공고 알림 · RFP 보관함 및 제출 이력'),
                  const _PlanLine('유료', '민간 공개입찰 알림 · 지명입찰 추천 · 업체 홍보 등록'),
                  const SizedBox(height: 9),
                  _ServiceButton(
                    model: model,
                    service: 'vendor-paid',
                    label: '운영기업 유료 문의',
                  ),
                ],
              ),
            ),
            side: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('도입기업', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 10),
                  const _PlanLine('무료', '업무 분야별 업체 비교 월 3회'),
                  const _PlanLine('RFP 등록', '업체 비교 무제한 · AI 매칭'),
                  const _PlanLine('유료', 'BPO 도입 컨설팅 · 입찰 대행'),
                  const SizedBox(height: 9),
                  _ServiceButton(
                    model: model,
                    service: 'consulting',
                    label: '컨설팅 문의',
                  ),
                  _ServiceButton(
                    model: model,
                    service: 'bid-agency',
                    label: '입찰 대행 문의',
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _PlanLine extends StatelessWidget {
  const _PlanLine(this.tier, this.content);
  final String tier;
  final String content;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Wrap(
      spacing: 7,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        StatusLabel(tier, accent: tier != '무료'),
        Text(content),
      ],
    ),
  );
}

class _ServiceButton extends StatelessWidget {
  const _ServiceButton({
    required this.model,
    required this.service,
    required this.label,
  });
  final WorkspaceController model;
  final String service;
  final String label;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: model.busy
        ? null
        : () {
            if (model.organization == null) {
              context.go('/workspace');
            } else {
              model.requestPaidService(service);
            }
          },
    child: Text(label),
  );
}

class WorkspaceView extends StatelessWidget {
  const WorkspaceView({super.key, required this.model, this.entry});
  final WorkspaceController model;
  final String? entry;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final organization = model.organization;
      final theme = Theme.of(context);
      return PageSurface(
        children: [
          switch (entry) {
            'signup' => const PageHeading(
              '회원가입',
              'Google 계정으로 시작하고 도입기업 또는 운영기업 공간을 연결하세요.',
            ),
            'login' => const PageHeading(
              '로그인',
              '회사 공간에 로그인해 입찰과 제출 기록을 이어서 관리하세요.',
            ),
            _ => const PageHeading(
              '회사 공간',
              '담당자가 바뀌어도 입찰의 준비 과정과 이력이 남는 팀 공간입니다.',
            ),
          },
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (model.loadingAccount)
                  const Center(child: CircularProgressIndicator())
                else if (!model.signedIn) ...[
                  Text('리핏에 로그인', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  const Text('회사 계정으로 이어서 공고를 저장하고 서류를 관리하세요.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: model.busy ? null : model.signIn,
                    icon: const Icon(Icons.login),
                    label: Text(
                      model.isDemo
                          ? '예시 계정으로 계속'
                          : (entry == 'signup' ? 'Google로 가입' : 'Google로 계속'),
                    ),
                  ),
                ] else if (organization == null) ...[
                  Text('회사를 연결하세요', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  for (final role in CompanyRole.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton(
                        onPressed: model.busy
                            ? null
                            : () => _create(context, role),
                        child: Text('${role.label} 공간 만들기'),
                      ),
                    ),
                  TextButton(
                    onPressed: model.busy
                        ? null
                        : () async {
                            final code = await textPrompt(
                              context,
                              '회사 초대 코드',
                              '초대 코드',
                              maxLength: 24,
                            );
                            if (code != null &&
                                context.mounted &&
                                await model.joinWorkspace(code) &&
                                context.mounted) {
                              context.go(
                                model.organization?.role == CompanyRole.buyer
                                    ? '/compare'
                                    : '/bids',
                              );
                            }
                          },
                    child: const Text('초대 코드로 참여'),
                  ),
                  TextButton(
                    onPressed: model.busy ? null : model.signOut,
                    child: const Text('로그아웃'),
                  ),
                ] else ...[
                  Text(organization.name, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      StatusLabel(organization.role.label, accent: true),
                      StatusLabel(organization.isAdmin ? '관리자' : '팀원'),
                      StatusLabel(organization.plan == 'paid' ? '유료' : '무료'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 9,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: () => context.go(
                          organization.role == CompanyRole.buyer
                              ? '/compare'
                              : '/bids',
                        ),
                        child: Text(
                          organization.role == CompanyRole.buyer
                              ? '업체 비교'
                              : '입찰 탐색',
                        ),
                      ),
                      if (organization.isAdmin)
                        OutlinedButton(
                          onPressed: model.busy
                              ? null
                              : () async {
                                  final code = await model.invite();
                                  if (code == null || !context.mounted) return;
                                  await showDialog<void>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: const Text('팀원 초대 코드'),
                                      content: SelectableText(code),
                                      actions: [
                                        TextButton(
                                          onPressed: () async {
                                            await Clipboard.setData(
                                              ClipboardData(text: code),
                                            );
                                            if (context.mounted) {
                                              Navigator.pop(context);
                                            }
                                          },
                                          child: const Text('복사'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                          child: const Text('팀원 초대'),
                        ),
                      if (organization.isAdmin)
                        OutlinedButton(
                          onPressed: model.busy
                              ? null
                              : () async {
                                  final members = await model.listTeam();
                                  if (members == null || !context.mounted) {
                                    return;
                                  }
                                  final member = await chooseTeamMember(
                                    context,
                                    '권한을 해제할 팀원',
                                    members
                                        .where((item) => !item.isAdmin)
                                        .toList(),
                                  );
                                  if (member == null || !context.mounted) {
                                    return;
                                  }
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: Text('${member.name} 권한 해제'),
                                      content: const Text(
                                        '팀원의 회사 공간 접근 권한을 해제합니다. 입찰 기록과 파일은 회사에 보관됩니다.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: const Text('취소'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: const Text('권한 해제'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm == true && context.mounted) {
                                    await model.revoke(member);
                                  }
                                },
                          child: const Text('팀원 권한 관리'),
                        ),
                      if (model.isDemo)
                        OutlinedButton(
                          onPressed: model.busy
                              ? null
                              : () => model.createWorkspace(
                                  organization.name,
                                  organization.role == CompanyRole.vendor
                                      ? CompanyRole.buyer
                                      : CompanyRole.vendor,
                                ),
                          child: const Text('예시 회사 유형 전환'),
                        ),
                      TextButton(
                        onPressed: model.busy ? null : model.signOut,
                        child: const Text('로그아웃'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );

  Future<void> _create(BuildContext context, CompanyRole role) async {
    final name = await textPrompt(context, '회사 공간 만들기', '회사명');
    if (name != null &&
        context.mounted &&
        await model.createWorkspace(name, role) &&
        context.mounted) {
      context.go(role == CompanyRole.buyer ? '/compare' : '/bids');
    }
  }
}

void _show(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
