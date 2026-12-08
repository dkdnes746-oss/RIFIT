import 'package:flutter/material.dart';

import 'workspace.dart';

const _ink = Color(0xff29233a);
const _muted = Color(0xff5d556a);
const _accent = Color(0xff533492);
const _lavender = Color(0xfff1ebfa);
const _selected = Color(0xffdfd2f3);
const _rule = Color(0xffe2dbe9);
const _numeric = [FontFeature.tabularFigures()];
const _companies = ['다온파트너스', '이음오퍼레이션'];
const _criteria = ['운영 인력 계획', '유사 운영 실적', '비용과 별도 조건'];
const _weights = [40, 35, 25];
const _scores = [
  [35, 29, 22],
  [31, 32, 20],
];
const _pages = [
  [8, 15, 21],
  [6, 12, 19],
];
const _evidence = [
  [
    '교대별 책임자를 지정하고, 결원 발생 시 투입할 예비 인력과 교육 일정을 함께 제시했습니다.',
    '최근 3년간 유사 규모의 채용 운영 프로젝트 2건과 프로젝트별 수행 기간을 제시했습니다.',
    '월별 운영비와 변동 인력 단가를 구분했으며, 성수기 추가 비용의 적용 조건을 명시했습니다.',
  ],
  [
    '현장 총괄과 실무 담당자의 역할을 구분했습니다. 대체 인력 확보 시점은 추가 확인이 필요합니다.',
    '유사 사업장 3곳의 운영 기간, 처리 규모와 개선 지표를 항목별로 제시했습니다.',
    '기본 비용과 채용 건당 단가를 제시했습니다. 연장 운영 시 비용 기준은 별도 협의 사항입니다.',
  ],
];
String _text(dynamic value) => value?.toString() ?? '';
List<Map<String, dynamic>> _rows(dynamic value) => value is List
    ? value.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList()
    : [];

class LedgerLanding extends StatefulWidget {
  const LedgerLanding({super.key, required this.login, this.paid});
  final VoidCallback login;
  final VoidCallback? paid;
  @override
  State<LedgerLanding> createState() => _LedgerLandingState();
}

class _LedgerLandingState extends State<LedgerLanding> {
  int company = 0, criterion = 0;
  void _select(int c, int row) => setState(() {
    company = c;
    criterion = row;
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final wide = size.maxWidth >= 780;
      final scoreTable = _ScoreTable(
        company: company,
        criterion: criterion,
        select: _select,
      );
      final extract = _Evidence(company: company, criterion: criterion);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: wide ? 33 : 16),
          Semantics(
            header: true,
            child: Text(
              '제안서 심사실',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _ink,
                fontSize: wide ? 64 : 42,
                fontWeight: FontWeight.w700,
                height: 1.16,
                letterSpacing: wide ? -2 : -1.2,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            wide
                ? '같은 기준으로 제안서를 비교하고, AI 예비 점수의 근거를 확인하세요.'
                : '같은 기준으로 제안서를 비교하고,\nAI 예비 점수의 근거를 확인하세요.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 17, height: 1.6),
          ),
          const SizedBox(height: 22),
          Center(
            child: FilledButton.icon(
              onPressed: widget.login,
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
              ),
              icon: const Icon(Icons.arrow_forward, size: 18),
              iconAlignment: IconAlignment.end,
              label: const Text(
                bool.fromEnvironment('PUBLIC_PREVIEW')
                    ? '기업 역할로 체험하기'
                    : '회사 이메일로 입장',
              ),
            ),
          ),
          if (widget.paid != null)
            Center(
              child: TextButton(
                onPressed: widget.paid,
                child: const Text('유료 기능 체험'),
              ),
            ),
          SizedBox(height: wide ? 52 : 34),
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xfffdfbff),
              border: Border.all(color: _rule),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: EdgeInsets.all(wide ? 28 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 5,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          '채용 운영 대행사 선정',
                          style: TextStyle(
                            fontSize: wide ? 29 : 21,
                            height: 1.3,
                            color: _ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _lavender,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          wide ? '예시 심사 · 가상 제안서' : '가상 예시',
                          style: const TextStyle(
                            color: _accent,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '운영기업 2곳 · 평가 항목 3개 · 총 배점 100점',
                    style: TextStyle(color: _muted, height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 11, child: scoreTable),
                        const SizedBox(width: 24),
                        Expanded(flex: 8, child: extract),
                      ],
                    )
                  else ...[
                    scoreTable,
                    const SizedBox(height: 18),
                    extract,
                  ],
                  const SizedBox(height: 16),
                  const Text(
                    '최종 점수와 업체 선정은 심사위원이 확정합니다.',
                    style: TextStyle(color: _muted, height: 1.55, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: wide ? 32 : 20),
        ],
      );
    },
  );
}

class _Title extends StatelessWidget {
  const _Title({
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onAction,
    required this.wide,
  });
  final String title, subtitle, action;
  final bool wide;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) {
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(
              color: _ink,
              fontSize: 34,
              fontWeight: FontWeight.w700,
              height: 1.17,
              letterSpacing: -1.0,
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          style: const TextStyle(color: _muted, fontSize: 16, height: 1.55),
        ),
      ],
    );
    final button = FilledButton.icon(
      onPressed: onAction,
      style: FilledButton.styleFrom(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
      label: Text(action),
      icon: const Icon(Icons.arrow_forward, size: 18),
    );
    return Padding(
      padding: EdgeInsets.zero,
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: words),
                const SizedBox(width: 16),
                button,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [words, const SizedBox(height: 16), button],
            ),
    );
  }
}

class _ScoreTable extends StatelessWidget {
  const _ScoreTable({
    required this.company,
    required this.criterion,
    required this.select,
  });
  final int company, criterion;
  final void Function(int, int) select;
  Widget _row(List<Widget> cells, {Color? color, double line = 1}) => Container(
    decoration: BoxDecoration(
      color: color,
      border: Border(
        bottom: BorderSide(color: _rule, width: line),
      ),
    ),
    child: Row(
      children: [
        Expanded(flex: 4, child: cells[0]),
        Expanded(flex: 3, child: cells[1]),
        Expanded(flex: 3, child: cells[2]),
      ],
    ),
  );
  Widget _pad(Widget w) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
    child: w,
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        '항목별 AI 예비 점수',
        style: TextStyle(
          fontSize: 19,
          color: _ink,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 2),
      const Text(
        '점수를 선택하면 제안서 근거가 열립니다.',
        style: TextStyle(color: _muted, fontSize: 14),
      ),
      const SizedBox(height: 12),
      _row([
        _pad(
          const Text(
            '총점 / 100점',
            style: TextStyle(color: _muted, fontWeight: FontWeight.w600),
          ),
        ),
        for (var i = 0; i < _companies.length; i++)
          _pad(
            Column(
              children: [
                Text(
                  _companies[i],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${_scores[i].reduce((a, b) => a + b)}',
                  style: const TextStyle(
                    color: _accent,
                    height: 1.12,
                    fontSize: 38,
                    fontWeight: FontWeight.w700,
                    fontFeatures: _numeric,
                  ),
                ),
              ],
            ),
          ),
      ]),
      for (var r = 0; r < _criteria.length; r++)
        _row([
          _pad(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _criteria[r],
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '배점 ${_weights[r]}',
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 12,
                    fontFeatures: _numeric,
                  ),
                ),
              ],
            ),
          ),
          for (var c = 0; c < 2; c++)
            Padding(
              padding: const EdgeInsets.all(3),
              child: Semantics(
                button: true,
                selected: c == company && r == criterion,
                label:
                    '${_companies[c]} ${_criteria[r]} ${_scores[c][r]}점 근거 열기',
                child: Material(
                  color: c == company && r == criterion
                      ? _selected
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    hoverColor: _lavender,
                    focusColor: _selected,
                    onTap: () => select(c, r),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Center(
                        child: ExcludeSemantics(
                          child: Text(
                            '${_scores[c][r]}',
                            style: TextStyle(
                              fontSize: 24,
                              fontFeatures: _numeric,
                              color: c == company && r == criterion
                                  ? _accent
                                  : _ink,
                              fontWeight: c == company && r == criterion
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
    ],
  );
}

class _Evidence extends StatelessWidget {
  const _Evidence({required this.company, required this.criterion});
  final int company, criterion;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _lavender,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.find_in_page_outlined, color: _accent, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '제안서 근거',
                  style: TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              Text(
                '${_pages[company][criterion]}쪽',
                style: const TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.w700,
                  fontFeatures: _numeric,
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: _rule),
          ),
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _criteria[criterion],
                  style: const TextStyle(
                    color: _accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _evidence[company][criterion],
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 18,
                    height: 1.62,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  '${_companies[company]} 제안서.pdf',
                  style: const TextStyle(color: _muted, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class LedgerHome extends StatelessWidget {
  const LedgerHome({
    super.key,
    required this.workspace,
    required this.navigate,
  });
  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final buyer = workspace.role == 'buyer';
      final rfps = _rows(workspace.data['rfps']);
      final queue = buyer
          ? rfps
                .where((r) => (r['effectiveStatus'] ?? r['status']) == 'review')
                .toList()
          : _rows(workspace.data['bidFolder']);
      final wider = size.maxWidth >= 690;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(
            title: buyer ? '제안서 심사실' : '제출본 기록실',
            subtitle: buyer
                ? '접수가 끝난 발주의 제안과 심사 근거를 검토하세요.'
                : '우리 회사가 작성하거나 제출한 제안서의 상태를 확인하세요.',
            action: buyer ? '전체 심사 목록' : '입찰공고 찾기',
            onAction: () => navigate(buyer ? 'review' : 'bids'),
            wide: wider,
          ),
          const SizedBox(height: 20),
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: _rule),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: _lavender,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(11),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              buyer ? '심사 대기 입찰' : '회사 입찰 폴더',
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '${queue.length}건',
                          style: const TextStyle(
                            color: _accent,
                            fontWeight: FontWeight.w700,
                            fontFeatures: _numeric,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (queue.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(15),
                    child: Text(
                      buyer
                          ? '현재 심사 중인 입찰이 없습니다.'
                          : '아직 기록된 제안서가 없습니다. 참여할 공고에서 작성을 시작하세요.',
                      style: const TextStyle(color: _muted, height: 1.6),
                    ),
                  ),
                for (var index = 0; index < queue.length; index++) ...[
                  if (index > 0) const Divider(height: 1, color: _rule),
                  _LedgerEntry(
                    item: queue[index],
                    buyer: buyer,
                    column: wider,
                    navigate: navigate,
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _LedgerEntry extends StatelessWidget {
  const _LedgerEntry({
    required this.item,
    required this.buyer,
    required this.column,
    required this.navigate,
  });

  final Map<String, dynamic> item;
  final bool buyer, column;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      _text(item['title']).isEmpty ? '제안 요청' : _text(item['title']),
      style: const TextStyle(
        color: _ink,
        fontWeight: FontWeight.w700,
        height: 1.4,
      ),
    );
    final status = buyer
        ? '접수된 제안서 ${item['submittedCount'] ?? 0}건'
        : '${const {'draft': '작성 중', 'submitted': '제출 완료', 'withdrawn': '철회'}[item['status']] ?? '준비 중'} · 제출본 ${item['revision'] ?? 0}건';
    final info = Text(
      status,
      style: const TextStyle(
        color: _muted,
        height: 1.4,
        fontFeatures: _numeric,
      ),
    );
    final id = item[buyer ? 'id' : 'rfpId'];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () =>
            navigate(id is String && id.isNotEmpty ? 'bidOpen:$id' : 'review'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          child: Row(
            children: [
              Expanded(
                child: column
                    ? Row(
                        children: [
                          Expanded(flex: 7, child: title),
                          const SizedBox(width: 10),
                          Expanded(flex: 4, child: info),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [title, const SizedBox(height: 4), info],
                      ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, color: _accent, size: 19),
            ],
          ),
        ),
      ),
    );
  }
}
