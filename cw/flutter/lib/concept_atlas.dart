import 'package:flutter/material.dart';

import 'workspace.dart';

const _preview = bool.fromEnvironment('PUBLIC_PREVIEW');
const _paper = Color(0xfff8f3e7);
const _ink = Color(0xff183c2f);
const _tomato = Color(0xffac391f);
const _muted = Color(0xff526753);
const _rule = Color(0xffbdc1a9);

const _examples = [
  (
    category: '고객센터',
    title: '문의가 몰리는 계절,\n상담 인력을 다시 짜다',
    body: '문의량이 늘어나는 유통사의 사례입니다. 상담 유형을 나눠 교육하고, 시간대별 대기량에 맞춰 현장 인력을 배치합니다.',
    fields: ['고객 상담', '교육·품질 관리', '백오피스'],
    shares: [65, 25, 10],
  ),
  (
    category: '물류센터',
    title: '출고가 늘어나는 날의\n교대 운영',
    body: '물류 거점의 입고와 출고 시간은 다릅니다. 공정별 작업량을 살피고, 입고 검수 인력을 출고 지원으로 전환하는 사례입니다.',
    fields: ['물류 현장 운영', '입출고 검수', '안전 교육'],
    shares: [70, 20, 10],
  ),
  (
    category: '인력파견',
    title: '여러 지점의 채용을\n한 팀이 이어받다',
    body:
        '지점별 모집 일정, 신입 교육, 결원 대응을 한 팀이 관리합니다. 담당자가 바뀌어도 배치 기록을 따라갈 수 있는 사례입니다.',
    fields: ['인력파견', '채용 운영', '현장 교육'],
    shares: [55, 30, 15],
  ),
];

class AtlasLanding extends StatefulWidget {
  const AtlasLanding({super.key, required this.login});
  final VoidCallback login;
  @override
  State<AtlasLanding> createState() => _AtlasLandingState();
}

class _AtlasLandingState extends State<AtlasLanding> {
  int selected = 0;

  @override
  Widget build(BuildContext context) {
    final example = _examples[selected];
    return _PaperSheet(
      builder: (context, wide) {
        final introduction = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Title('현장으로 읽는\n운영기업 도감', size: wide ? 58 : 42),
            const SizedBox(height: 18),
            const Text(
              '고객센터부터 물류 현장까지. 운영사의 주력 분야와 수행 사례를 읽고, 우리 회사의 입찰에 초대하세요.',
              style: TextStyle(fontSize: 17, height: 1.65, color: _ink),
            ),
            const SizedBox(height: 23),
            _AtlasButton(
              label: _preview ? '기업 역할로 체험하기' : '회사 이메일로 로그인',
              onPressed: widget.login,
            ),
          ],
        );
        final heroImage = AspectRatio(
          aspectRatio: wide ? 1.38 : 1.55,
          child: const _CoverPhoto(),
        );
        final cases = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text('분야별 운영 사례', style: _heading(29)),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < _examples.length; i++)
              _IndexChoice(
                label: _examples[i].category,
                selected: i == selected,
                onTap: () => setState(() => selected = i),
              ),
          ],
        );
        final story = Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '예시 사례 · 가상 기업',
                style: TextStyle(color: _tomato, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 9),
              Text(example.title, style: _heading(wide ? 31 : 27)),
              const SizedBox(height: 10),
              Text(
                example.body,
                style: const TextStyle(color: _ink, height: 1.65, fontSize: 15),
              ),
              const SizedBox(height: 18),
              const Text(
                '분야별 매출 비중',
                style: TextStyle(color: _ink, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              _Shares(labels: example.fields, values: example.shares),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Split(
              wide: wide,
              leading: introduction,
              trailing: heroImage,
              firstFlex: 9,
              secondFlex: 12,
            ),
            SizedBox(height: wide ? 42 : 28),
            const Divider(color: _ink, thickness: 1.4),
            const SizedBox(height: 20),
            _Split(
              wide: wide,
              leading: cases,
              trailing: story,
              firstFlex: 7,
              secondFlex: 11,
            ),
            SizedBox(height: wide ? 40 : 26),
            Container(
              color: _ink,
              padding: EdgeInsets.all(wide ? 28 : 20),
              child: _Split(
                wide: wide,
                leading: const Text(
                  '운영 경험을 알리고 싶으세요?',
                  style: TextStyle(
                    color: _paper,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                    height: 1.35,
                  ),
                ),
                trailing: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '운영기업은 기본 프로필과 대표 사례를 무료로 게시할 수 있습니다. 상단 광고는 홍보 구독에서 신청하세요.',
                      style: TextStyle(color: _paper, height: 1.65),
                    ),
                    TextButton.icon(
                      onPressed: widget.login,
                      style: TextButton.styleFrom(foregroundColor: _paper),
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text(
                        _preview ? '기업 홍보 화면 체험' : '우리 회사 프로필 등록',
                      ),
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
}

class AtlasHome extends StatelessWidget {
  const AtlasHome({super.key, required this.workspace, required this.navigate});
  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final directory = workspace.data['directory'] as Map? ?? {};
    final buyer = workspace.role == 'buyer';
    final operators = _mapList(directory['operators']);
    final profile = directory['promotion'] as Map?;
    final publication = profile?['status'] == 'published';
    final bids = _mapList(workspace.data['rfps']);
    return _PaperSheet(
      builder: (context, wide) {
        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Title(buyer ? '운영기업 도감' : '우리 회사의\n운영 현장', size: wide ? 50 : 36),
            const SizedBox(height: 13),
            Text(
              buyer
                  ? '공개된 운영기업의 분야와 사례를 둘러보세요.'
                  : '${workspace.data['orgName'] ?? '우리 회사'} · ${publication ? '프로필 공개 중' : '프로필 작성·검토'}',
              style: const TextStyle(color: _muted, fontSize: 16, height: 1.5),
            ),
            const SizedBox(height: 18),
            _AtlasButton(
              label: buyer ? '운영기업 홍보관 열기' : '우리 회사 홍보 관리',
              onPressed: () => navigate('directory'),
            ),
          ],
        );
        final sections = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Title(buyer ? '공개 프로필' : '대표 운영 사례', size: 25),
            const SizedBox(height: 10),
            if (buyer) ...[
              if (operators.isEmpty) const _EmptyLine('아직 등록된 공개 프로필이 없습니다.'),
              for (final op in operators.take(5)) _ProfileRow(profile: op),
            ] else ...[
              if ((profile?['summary'] as String? ?? '').isNotEmpty)
                _EmptyLine(profile!['summary']),
              if (_mapList(profile?['cases']).isEmpty)
                const _EmptyLine('공유할 대표 사례를 등록해 보세요.'),
              for (final item in _mapList(profile?['cases']).take(4))
                _EditorialLine(
                  title: item['title'] ?? '',
                  body: item['description'] ?? '',
                ),
              _LiveShares(entries: _mapList(profile?['specialties'])),
            ],
          ],
        );
        final pipeline = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Title(buyer ? '우리 회사 입찰' : '참여할 입찰', size: 25),
            const SizedBox(height: 10),
            if (bids.isEmpty)
              _EmptyLine(
                buyer ? '입찰을 만들면 이곳에 표시됩니다.' : '확인할 수 있는 입찰이 아직 없습니다.',
              ),
            for (final bid in bids.take(3))
              _EditorialLine(
                title: bid['title'] ?? '',
                body: _status(bid['status']),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: _ink),
                onPressed: () => navigate('bids'),
                icon: const Icon(Icons.arrow_forward),
                label: Text(buyer ? '입찰 관리' : '입찰·제안서 열기'),
              ),
            ),
            if (buyer)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: _ink),
                  onPressed: () => navigate('review'),
                  child: const Text('제안서 비교·심사'),
                ),
              ),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Split(
              wide: wide,
              leading: heading,
              trailing: AspectRatio(
                aspectRatio: wide ? 2.7 : 2.3,
                child: const _CoverPhoto(),
              ),
            ),
            const SizedBox(height: 28),
            const Divider(color: _ink, thickness: 1.4),
            const SizedBox(height: 18),
            _Split(
              wide: wide,
              leading: sections,
              trailing: pipeline,
              firstFlex: 12,
              secondFlex: 8,
            ),
          ],
        );
      },
    );
  }
}

List<Map<dynamic, dynamic>> _mapList(dynamic data) =>
    data is List ? data.whereType<Map>().toList() : [];

String _status(dynamic status) => switch (status) {
  'draft' => '작성 중',
  'open' => '접수 중',
  'review' => '심사 중',
  'closed' => '종료',
  _ => '',
};

class _PaperSheet extends StatelessWidget {
  const _PaperSheet({required this.builder});
  final Widget Function(BuildContext, bool wide) builder;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _paper,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1240),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 740;
            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 44 : 18,
                vertical: wide ? 34 : 22,
              ),
              child: builder(context, wide),
            );
          },
        ),
      ),
    ),
  );
}

class _Split extends StatelessWidget {
  const _Split({
    required this.wide,
    required this.leading,
    required this.trailing,
    this.firstFlex = 1,
    this.secondFlex = 1,
  });
  final bool wide;
  final Widget leading, trailing;
  final int firstFlex, secondFlex;
  @override
  Widget build(BuildContext context) => wide
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: firstFlex, child: leading),
            const SizedBox(width: 36),
            Expanded(flex: secondFlex, child: trailing),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [leading, const SizedBox(height: 18), trailing],
        );
}

TextStyle _heading(double size) => TextStyle(
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: _ink,
  height: 1.18,
  letterSpacing: -0.6,
);

class _Title extends StatelessWidget {
  const _Title(this.value, {required this.size});
  final String value;
  final double size;
  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(value, style: _heading(size)));
}

class _AtlasButton extends StatelessWidget {
  const _AtlasButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: _ink,
      foregroundColor: _paper,
      shape: const RoundedRectangleBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    ),
    label: Text(label),
    icon: const Icon(Icons.arrow_forward, size: 19),
    iconAlignment: IconAlignment.end,
  );
}

class _CoverPhoto extends StatelessWidget {
  const _CoverPhoto();
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/atlas.webp',
    fit: BoxFit.cover,
    width: double.infinity,
    alignment: const Alignment(0, 0),
    semanticLabel: '고객센터에서 헤드셋을 착용한 상담사와 업무를 논의하는 동료',
  );
}

class _IndexChoice extends StatelessWidget {
  const _IndexChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? _ink : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _rule)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? _paper : _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Icon(
                selected ? Icons.arrow_forward : Icons.arrow_outward,
                color: selected ? _paper : _muted,
                size: 19,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Shares extends StatelessWidget {
  const _Shares({required this.labels, required this.values});
  final List<String> labels;
  final List<int> values;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < labels.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(labels[i], style: const TextStyle(color: _ink)),
                  ),
                  Text(
                    '${values[i]}%',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: (values[i] / 100).clamp(0, 1),
                  color: i == 0 ? _tomato : _muted,
                  backgroundColor: const Color(0xffe2e4d0),
                  minHeight: 4,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class _LiveShares extends StatelessWidget {
  const _LiveShares({required this.entries});
  final List<Map> entries;
  @override
  Widget build(BuildContext context) {
    final valid = entries
        .where((item) => item['name'] is String && item['share'] is int)
        .toList();
    return valid.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '분야별 매출 비중',
                  style: TextStyle(color: _ink, fontWeight: FontWeight.bold),
                ),
                _Shares(
                  labels: valid.map((e) => e['name'] as String).toList(),
                  values: valid.map((e) => e['share'] as int).toList(),
                ),
              ],
            ),
          );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.profile});
  final Map profile;
  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      title: Text(profile['name'] ?? '', style: _heading(20)),
      subtitle: Text(
        [
          profile['category'],
          profile['region'],
        ].whereType<String>().join(' · '),
        style: const TextStyle(color: _muted),
      ),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ((profile['summary'] as String? ?? '').isNotEmpty)
          _EmptyLine(profile['summary']),
        _LiveShares(entries: _mapList(profile['specialties'])),
      ],
    );
  }
}

class _EditorialLine extends StatelessWidget {
  const _EditorialLine({required this.title, required this.body});
  final String title, body;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _rule)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              color: _ink,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (body.isNotEmpty)
            Text(body, style: const TextStyle(color: _muted, height: 1.5)),
        ],
      ),
    ),
  );
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(message, style: const TextStyle(color: _muted, height: 1.6)),
  );
}
