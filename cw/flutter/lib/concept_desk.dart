import 'package:flutter/material.dart';

const _deskBackground = Color(0xfff7f8fd);
const _deskInk = Color(0xff212645);
const _deskMuted = Color(0xff505a78);
const _deskPrimary = Color(0xff384bc0);
const _deskLine = Color(0xffdce1ef);
const _deskActive = Color(0xffe5eafd);

class DeskLanding extends StatefulWidget {
  const DeskLanding({required this.login, this.paid, super.key});
  final VoidCallback login;
  final VoidCallback? paid;
  @override
  State<DeskLanding> createState() => _DeskLandingState();
}

class _DeskLandingState extends State<DeskLanding> {
  int selected = 0;
  static const steps = [
    (
      '발주 준비',
      '심사 기준 정하기',
      '운영 인력, 유사 실적, 비용의 배점을 정하고 우리 회사 기준을 추가합니다.',
      '배점 합계',
      '100점',
      Icons.rule_folder_outlined,
    ),
    (
      '제안 접수',
      '운영기업 초대하기',
      '무료 홍보관에서 찜한 운영기업을 불러와 같은 발주에 제안을 요청합니다.',
      '초대 기업',
      '5곳',
      Icons.mark_email_read_outlined,
    ),
    (
      '심사·선정',
      '제안서 비교하기',
      '접수한 제안서의 운영 인력 계획과 비용을 비교하고 최종 평가를 기록합니다.',
      '제출 기업',
      '3곳',
      Icons.fact_check_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _deskBackground,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1220),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 850;
            final intro = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    wide ? '입찰 업무\n보드' : '입찰 업무 보드',
                    style: TextStyle(
                      color: _deskInk,
                      fontSize: wide ? 67 : 40,
                      height: 1.14,
                      letterSpacing: wide ? -2.2 : -1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  '제안 요청부터 운영기업 선정까지, 한 발주의 진행 상황을 확인하세요.',
                  style: TextStyle(
                    color: _deskMuted,
                    fontSize: 17,
                    height: 1.65,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: widget.login,
                  style: FilledButton.styleFrom(
                    backgroundColor: _deskPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_forward, size: 19),
                  iconAlignment: IconAlignment.end,
                  label: const Text('입찰 업무 열기'),
                ),
                if (widget.paid != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: TextButton(
                      onPressed: widget.paid,
                      child: const Text('유료 기능 체험'),
                    ),
                  ),
              ],
            );
            return Padding(
              padding: EdgeInsets.fromLTRB(
                wide ? 40 : 18,
                wide ? 82 : 34,
                wide ? 40 : 18,
                wide ? 82 : 34,
              ),
              child: wide
                  ? Row(
                      children: [
                        Expanded(flex: 7, child: intro),
                        const SizedBox(width: 44),
                        Expanded(flex: 11, child: _board(wide)),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        intro,
                        const SizedBox(height: 30),
                        _board(wide),
                      ],
                    ),
            );
          },
        ),
      ),
    ),
  );

  Widget _board(bool wide) {
    final step = steps[selected];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _deskLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: EdgeInsets.all(wide ? 26 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    '고객센터 운영 위탁',
                    style: TextStyle(
                      color: _deskInk,
                      fontWeight: FontWeight.bold,
                      fontSize: wide ? 25 : 21,
                    ),
                  ),
                ),
                const Text(
                  '예시 발주',
                  style: TextStyle(color: _deskMuted, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '단계를 선택해 담당자의 업무를 확인하세요.',
              style: TextStyle(color: _deskMuted, height: 1.5),
            ),
            const SizedBox(height: 19),
            Row(
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0)
                    SizedBox(
                      width: wide ? 12 : 7,
                      child: const Divider(color: _deskLine),
                    ),
                  Expanded(child: _stage(i)),
                ],
              ],
            ),
            const SizedBox(height: 18),
            const Divider(color: _deskLine, height: 1),
            const SizedBox(height: 18),
            Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                layoutBuilder: (current, older) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...older, ?current],
                ),
                child: Column(
                  key: ValueKey(selected),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.$2,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: wide ? 25 : 21,
                        color: _deskInk,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Text(
                      step.$3,
                      style: const TextStyle(color: _deskMuted, height: 1.6),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            step.$4,
                            style: const TextStyle(color: _deskMuted),
                          ),
                        ),
                        Text(
                          step.$5,
                          style: const TextStyle(
                            color: _deskPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 22,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stage(int index) {
    final active = index == selected;
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active ? _deskActive : _deskBackground,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => setState(() => selected = index),
          hoverColor: _deskActive,
          focusColor: _deskActive,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
            child: Column(
              children: [
                Icon(
                  steps[index].$6,
                  color: active ? _deskPrimary : _deskMuted,
                  size: 20,
                ),
                const SizedBox(height: 5),
                Text(
                  steps[index].$1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: active ? _deskPrimary : _deskInk,
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
