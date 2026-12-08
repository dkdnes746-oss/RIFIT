import 'package:flutter/material.dart';

import 'guide_video.dart';

const _ink = Color(0xff142742);
const _blue = Color(0xff175ab3);
const _blueDeep = Color(0xff104582);
const _muted = Color(0xff405670);
const _line = Color(0xffcfdae8);
const _pale = Color(0xffedf4ff);
const _paper = Color(0xfffbfcfe);

enum _OperatingField {
  contact(
    '고객센터',
    '새봄 운영파트너',
    '서울',
    '상담 인력 배치 · 응대 품질 관리',
    Icons.headset_mic_outlined,
    ['상담', '콜센터', '고객 상담'],
  ),
  recruiting(
    '채용대행',
    '마루 채용파트너',
    '서울',
    '채용 공고 운영 · 면접 일정 조율',
    Icons.groups_outlined,
    ['채용', '리크루팅', '면접'],
  ),
  payroll(
    '급여·인사관리',
    '모아 급여운영',
    '전국',
    '근태 마감 관리 · 급여 자료 수합',
    Icons.receipt_long_outlined,
    ['급여', '인사', '근태'],
  ),
  logistics(
    '물류센터',
    '도담 현장운영',
    '경기',
    '교대 인력 운영 · 입출고 검수',
    Icons.warehouse_outlined,
    ['물류', '재고', '입출고'],
  );

  const _OperatingField(
    this.name,
    this.company,
    this.region,
    this.specialty,
    this.icon,
    this.aliases,
  );

  final String name, company, region, specialty;
  final IconData icon;
  final List<String> aliases;

  bool matches(String text) =>
      [name, ...aliases].map(_normalized).any((value) => value.contains(text));
}

String _normalized(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[\s·.\-]'), '');

class ExchangeLanding extends StatefulWidget {
  const ExchangeLanding({
    super.key,
    required this.open,
    required this.preview,
    this.paid,
  });

  final void Function(String role, String section) open;
  final bool preview;
  final VoidCallback? paid;

  @override
  State<ExchangeLanding> createState() => _ExchangeLandingState();
}

class _ExchangeLandingState extends State<ExchangeLanding> {
  final _query = TextEditingController();
  String? _error;

  List<_OperatingField> get _matches {
    final entered = _normalized(_query.text);
    if (entered.isEmpty) return _OperatingField.values;
    final exact = _OperatingField.values
        .where((field) => _normalized(field.name) == entered)
        .firstOrNull;
    if (exact != null) return [exact];
    return _OperatingField.values
        .where((field) => field.matches(entered))
        .toList();
  }

  void _openDirectory([_OperatingField? field]) => widget.open(
    'buyer',
    field == null ? 'directory' : 'directory:${field.name}',
  );

  void _category(_OperatingField? field) {
    setState(() {
      _query.text = field?.name ?? '';
      _query.selection = TextSelection.collapsed(offset: _query.text.length);
      _error = null;
    });
  }

  void _submit() {
    if (_normalized(_query.text).isEmpty) {
      _openDirectory();
      return;
    }
    final matches = _matches;
    if (matches.length == 1) {
      _openDirectory(matches.single);
      return;
    }
    setState(() {
      _error = matches.isEmpty
          ? '일치하는 분야가 없습니다. 아래에서 운영 분야를 골라 주세요.'
          : '여러 분야가 검색됩니다. 아래에서 한 분야를 골라 주세요.';
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final matches = _matches;
    return ColoredBox(
      color: _paper,
      child: LayoutBuilder(
        builder: (context, size) {
          final wide = size.maxWidth >= 820;
          final inset = wide ? 33.0 : 17.0;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Padding(
                padding: EdgeInsets.fromLTRB(inset, wide ? 46 : 26, inset, 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _intro(wide),
                    SizedBox(height: wide ? 27 : 22),
                    _search(reduced),
                    SizedBox(height: wide ? 43 : 29),
                    Semantics(
                      header: true,
                      child: Text(
                        '운영기업 예시',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: _ink,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _ExchangeResults(
                      matches: matches,
                      open: _openDirectory,
                      reduced: reduced,
                    ),
                    SizedBox(height: wide ? 38 : 28),
                    const GuideVideo(topic: GuideTopic.partners),
                    SizedBox(height: wide ? 27 : 20),
                    _paid(wide),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _intro(bool wide) {
    final heading = Semantics(
      header: true,
      child: Text(
        '필요한 운영기업을\n분야별로 찾으세요',
        style: Theme.of(context).textTheme.displaySmall?.copyWith(
          color: _ink,
          fontSize: wide ? 58 : 35,
          height: 1.15,
          letterSpacing: wide ? -1.9 : -1.05,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '기업의 주력 분야와 운영 사례를 살펴보고, 조건에 맞는 업체에 제안을 요청하세요.',
          style: TextStyle(color: _muted, fontSize: 16, height: 1.6),
        ),
        const SizedBox(height: 7),
        Wrap(
          spacing: 13,
          runSpacing: 3,
          children: [
            TextButton.icon(
              onPressed: () => widget.open('buyer', 'bidNew'),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_outward_rounded, size: 17),
              label: const Text('제안 요청 시작'),
            ),
            TextButton.icon(
              onPressed: () => widget.open('operator', 'bids'),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_outward_rounded, size: 17),
              label: const Text('입찰공고 보기'),
            ),
          ],
        ),
      ],
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [heading, const SizedBox(height: 11), details],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(flex: 6, child: heading),
        const SizedBox(width: 28),
        Expanded(flex: 4, child: details),
      ],
    );
  }

  Widget _search(bool reduced) {
    final active = _OperatingField.values
        .where((field) => field.name == _query.text)
        .firstOrNull;
    final field = TextField(
      controller: _query,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _submit(),
      onChanged: (_) => setState(() => _error = null),
      decoration: InputDecoration(
        labelText: '찾으시는 운영 분야',
        hintText: '예: 고객센터, 채용대행, 물류',
        filled: true,
        fillColor: Colors.white,
        prefixIcon: const Icon(Icons.search_rounded, color: _blue),
        enabledBorder: _searchBorder(const BorderSide(color: _line)),
        focusedBorder: _searchBorder(const BorderSide(color: _blue, width: 2)),
      ),
    );
    final submit = FilledButton.icon(
      onPressed: _submit,
      style:
          FilledButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: _blue,
            minimumSize: const Size(48, 53),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            animationDuration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 145),
          ).copyWith(
            side: WidgetStateProperty.resolveWith((states) {
              return states.contains(WidgetState.focused)
                  ? const BorderSide(color: _ink, width: 2)
                  : null;
            }),
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              return states.contains(WidgetState.hovered) ||
                      states.contains(WidgetState.pressed)
                  ? _blueDeep
                  : _blue;
            }),
          ),
      label: const Text('운영기업 검색'),
      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
      iconAlignment: IconAlignment.end,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _pale,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, box) => box.maxWidth >= 570
                  ? Row(
                      children: [
                        Expanded(child: field),
                        const SizedBox(width: 10),
                        submit,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [field, const SizedBox(height: 8), submit],
                    ),
            ),
            if (_error case final message?) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(message, style: const TextStyle(color: _ink)),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                for (final value in [null, ..._OperatingField.values])
                  Semantics(
                    selected: value == null
                        ? _query.text.isEmpty
                        : active == value,
                    child: OutlinedButton(
                      onPressed: () => _category(value),
                      style: _categoryStyle(
                        value == null ? _query.text.isEmpty : active == value,
                        reduced,
                      ),
                      child: Text(value?.name ?? '전체'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _paid(bool wide) {
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            '구독·건별 서비스',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: _ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          '제안서 AI 분석과 입찰 지원의 이용 범위를 확인하세요.',
          style: TextStyle(color: _muted, height: 1.5),
        ),
      ],
    );
    final button = OutlinedButton.icon(
      onPressed: widget.paid ?? () => widget.open('buyer', 'billing'),
      label: Text(widget.preview ? '유료 기능 체험' : '유료 서비스 보기'),
      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
      iconAlignment: IconAlignment.end,
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [header, const SizedBox(height: 9), button],
      );
    }
    return Row(
      children: [
        Expanded(child: header),
        button,
      ],
    );
  }
}

class _ExchangeResults extends StatelessWidget {
  const _ExchangeResults({
    required this.matches,
    required this.open,
    required this.reduced,
  });

  final List<_OperatingField> matches;
  final ValueChanged<_OperatingField> open;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    final results = Column(
      key: ValueKey(matches.map((field) => field.name).join('/')),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (matches.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              '현재 입력과 맞는 분야 예시가 없습니다.',
              style: TextStyle(color: _muted),
            ),
          ),
        for (var i = 0; i < matches.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: _line),
          _ExchangeRow(field: matches[i], open: () => open(matches[i])),
        ],
      ],
    );
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: reduced
            ? results
            : AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                layoutBuilder: (current, _) =>
                    current ?? const SizedBox.shrink(),
                transitionBuilder: (child, motion) => SlideTransition(
                  position: Tween(
                    begin: const Offset(0, .11),
                    end: Offset.zero,
                  ).animate(motion),
                  child: FadeTransition(
                    opacity: Tween(begin: .8, end: 1.0).animate(motion),
                    child: child,
                  ),
                ),
                child: results,
              ),
      ),
    );
    if (reduced) return content;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 12, end: 0),
      duration: const Duration(milliseconds: 530),
      curve: const Cubic(.16, 1, .30, 1),
      builder: (context, offset, child) =>
          Transform.translate(offset: Offset(0, offset), child: child),
      child: content,
    );
  }
}

class _ExchangeRow extends StatelessWidget {
  const _ExchangeRow({required this.field, required this.open});

  final _OperatingField field;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final information = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          field.company,
          style: const TextStyle(
            color: _ink,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${field.name} · ${field.region}',
          style: const TextStyle(color: _muted, fontSize: 13),
        ),
      ],
    );
    final specialty = Text(
      field.specialty,
      style: const TextStyle(color: _muted, height: 1.43),
    );
    return Semantics(
      button: true,
      label: '${field.name} 운영기업 목록 열기',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: open,
          hoverColor: _pale,
          focusColor: _pale,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _pale,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(field.icon, color: _blue, size: 20),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => box.maxWidth >= 500
                        ? Row(
                            children: [
                              Expanded(child: information),
                              const SizedBox(width: 12),
                              Expanded(child: specialty),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              information,
                              const SizedBox(height: 5),
                              specialty,
                            ],
                          ),
                  ),
                ),
                const SizedBox(width: 9),
                const Icon(Icons.chevron_right_rounded, size: 21, color: _blue),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

OutlineInputBorder _searchBorder(BorderSide side) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(8),
  borderSide: side,
);

ButtonStyle _categoryStyle(bool selected, bool reduced) =>
    OutlinedButton.styleFrom(
      foregroundColor: selected ? Colors.white : _blue,
      backgroundColor: selected ? _blue : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      minimumSize: const Size(44, 44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      animationDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 145),
    ).copyWith(
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return const BorderSide(color: _ink, width: 2);
        }
        return BorderSide(
          color: selected || states.contains(WidgetState.hovered)
              ? _blue
              : _line,
        );
      }),
    );
