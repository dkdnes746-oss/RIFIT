import 'package:flutter/material.dart';

const _ink = Color(0xff142447);
const _blue = Color(0xff244ade);
const _muted = Color(0xff4c5c78);
const _bluePaper = Color(0xffedf2ff);
const _panel = Color(0xff162449);
const _panelRule = Color(0xff3b4a6e);
const _panelText = Color(0xffdbe6ff);

class MarketLanding extends StatelessWidget {
  const MarketLanding({
    required this.open,
    required this.preview,
    this.paid,
    super.key,
  });

  final void Function(String role, String section) open;
  final bool preview;
  final VoidCallback? paid;

  static const _fields = [
    ('고객센터', '상담 운영과 고객 응대 품질 관리', Icons.headset_mic_outlined),
    ('채용대행', '지원자 모집과 선발 과정 운영', Icons.person_search_outlined),
    ('급여·인사관리', '급여 정산과 인사 지원', Icons.description_outlined),
    ('물류센터', '현장 인력 배치와 풀필먼트 운영', Icons.inventory_2_outlined),
  ];

  void _directory([String category = '']) {
    open('buyer', category.isEmpty ? 'directory' : 'directory:$category');
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, limits) {
        final wide = limits.maxWidth >= 940;
        final gutter = wide ? 40.0 : 18.0;
        final hero = Padding(
          padding: EdgeInsets.fromLTRB(
            gutter,
            wide ? 76 : 34,
            gutter,
            wide ? 64 : 30,
          ),
          child: _Width(
            child: Flex(
              direction: wide ? Axis.horizontal : Axis.vertical,
              crossAxisAlignment: wide
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Expanded(
                    flex: 11,
                    child: _Intro(wide: true, open: open, paid: paid),
                  )
                else
                  _Intro(wide: false, open: open, paid: paid),
                SizedBox(width: wide ? 44 : 0, height: wide ? 0 : 26),
                if (wide)
                  Expanded(
                    flex: 10,
                    child: _ExampleBoard(open: open, preview: preview),
                  )
                else
                  _ExampleBoard(open: open, preview: preview),
              ],
            ),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xffe6eeff), Color(0xfff3f6fd)],
                ),
              ),
              child: hero,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, wide ? 58 : 36, gutter, 48),
              child: _Width(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '어떤 업무를 맡기시나요?',
                        style: (wide ? type.headlineMedium : type.headlineSmall)
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '분야를 선택하고 운영기업의 검증 내역과 수행 사례를 확인하세요.',
                      style: TextStyle(color: _muted, height: 1.55),
                    ),
                    const SizedBox(height: 22),
                    Flex(
                      direction: wide ? Axis.horizontal : Axis.vertical,
                      crossAxisAlignment: wide
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.stretch,
                      children: [
                        if (wide)
                          Expanded(flex: 6, child: _fieldList())
                        else
                          _fieldList(),
                        SizedBox(width: wide ? 46 : 0, height: wide ? 0 : 24),
                        if (wide)
                          const Expanded(flex: 5, child: _FieldPhoto())
                        else
                          const _FieldPhoto(),
                      ],
                    ),
                    const SizedBox(height: 30),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => open('operator', 'bids'),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        iconAlignment: IconAlignment.end,
                        label: const Text('운영기업으로 입찰공고 보기'),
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

  Widget _fieldList() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(),
      for (final (label, description, icon) in _fields) ...[
        _FieldLink(
          label: label,
          description: description,
          icon: icon,
          activate: () => _directory(label),
        ),
        const Divider(),
      ],
    ],
  );
}

class _Width extends StatelessWidget {
  const _Width({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1180),
      child: child,
    ),
  );
}

class _Intro extends StatelessWidget {
  const _Intro({required this.wide, required this.open, required this.paid});
  final bool wide;
  final void Function(String, String) open;
  final VoidCallback? paid;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text.rich(
            const TextSpan(
              children: [
                TextSpan(text: '운영기업을 찾고,\n'),
                TextSpan(
                  text: '제안을 비교하세요.',
                  style: TextStyle(color: _blue),
                ),
              ],
            ),
            style: TextStyle(
              color: _ink,
              fontWeight: FontWeight.w700,
              fontSize: wide ? 56 : 36,
              height: 1.17,
              letterSpacing: wide ? -1.8 : -1.05,
            ),
          ),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: const Text(
            '업무에 맞는 BPO 파트너를 찾아 제안을 받고, 같은 평가 기준으로 검토하세요.',
            style: TextStyle(color: _muted, fontSize: 16, height: 1.65),
          ),
        ),
        const SizedBox(height: 25),
        Wrap(
          spacing: 10,
          runSpacing: 9,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () => open('buyer', 'bidNew'),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              iconAlignment: IconAlignment.end,
              label: const Text('제안 요청 시작'),
            ),
            OutlinedButton(
              onPressed: () => open('buyer', 'directory'),
              child: const Text('운영기업 찾기'),
            ),
          ],
        ),
        if (paid != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton.icon(
              onPressed: paid,
              icon: const Icon(Icons.auto_awesome_outlined, size: 17),
              label: const Text('유료 기능 체험'),
            ),
          ),
      ],
    );
  }
}

class _FieldLink extends StatelessWidget {
  const _FieldLink({
    required this.label,
    required this.description,
    required this.icon,
    required this.activate,
  });
  final String label, description;
  final IconData icon;
  final VoidCallback activate;
  @override
  Widget build(BuildContext context) => ListTile(
    onTap: activate,
    visualDensity: VisualDensity.standard,
    contentPadding: const EdgeInsets.symmetric(vertical: 4),
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: _bluePaper,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: _blue, size: 21),
    ),
    title: Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.w700, color: _ink),
    ),
    subtitle: Text(description, style: const TextStyle(color: _muted)),
    trailing: const Icon(Icons.arrow_outward_rounded, size: 19, color: _blue),
  );
}

class _FieldPhoto extends StatelessWidget {
  const _FieldPhoto();
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(15),
    child: AspectRatio(
      aspectRatio: 1.64,
      child: Image.asset(
        'assets/images/market.webp',
        fit: BoxFit.cover,
        alignment: const Alignment(.18, -.10),
        semanticLabel: '업무 계획을 검토하는 운영 담당자 두 명',
      ),
    ),
  );
}

class _ExampleBoard extends StatefulWidget {
  const _ExampleBoard({required this.open, required this.preview});
  final void Function(String, String) open;
  final bool preview;
  @override
  State<_ExampleBoard> createState() => _ExampleBoardState();
}

class _ExampleBoardState extends State<_ExampleBoard> {
  bool review = true;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 17, 18, 17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [_select('제안서 비교', true), _select('입찰공고', false)],
            ),
            const SizedBox(height: 18),
            Text(
              review ? '고객센터 운영 사업자 심사' : '교육센터 상담 운영 공고',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              review ? '예시 심사 · 평가위원 최종 점수' : '예시 공고 · 공공 운영 · 접수 중',
              style: const TextStyle(
                color: _panelText,
                height: 1.5,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 13),
            if (review) ...[
              _item('한결 인력운영', '88점', Icons.business_outlined),
              _item('새봄 운영파트너', '85점', Icons.business_outlined),
            ] else ...[
              _item('과업 범위', '교육 문의·상담 운영', Icons.assignment_outlined),
              _item('제출 자료', '인력 계획·제안서', Icons.description_outlined),
            ],
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => widget.open(
                  review ? 'buyer' : 'operator',
                  widget.preview
                      ? (review
                            ? 'bidOpen:preview-rfp-review'
                            : 'bidOpen:preview-rfp-public')
                      : (review ? 'review' : 'bids'),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.fromLTRB(0, 6, 8, 6),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                iconAlignment: IconAlignment.end,
                label: Text(review ? '예시 심사 열기' : '예시 공고 열기'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _select(String title, bool value) {
    final active = review == value;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    return Semantics(
      selected: active,
      child: TextButton(
        onPressed: () => setState(() => review = value),
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 45),
          backgroundColor: active
              ? const Color(0xff304770)
              : Colors.transparent,
          foregroundColor: active ? Colors.white : _panelText,
          shape: shape,
        ),
        child: Text(
          title,
          style: TextStyle(
            fontWeight: active ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _item(String name, String value, IconData icon) => Column(
    children: [
      const Divider(color: _panelRule),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: _panelText, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                style: const TextStyle(color: _panelText, fontSize: 14),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
