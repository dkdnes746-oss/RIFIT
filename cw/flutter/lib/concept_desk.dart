import 'package:flutter/material.dart';

class DeskLanding extends StatefulWidget {
  const DeskLanding({required this.login, super.key});
  final VoidCallback login;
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
  Widget build(BuildContext context) {
    final step = steps[selected];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: const Color(0xff182b40),
          padding: const EdgeInsets.fromLTRB(24, 38, 24, 36),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '입찰 업무 보드',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        height: 1.22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '제안 요청부터 운영기업 선정까지, 한 발주의 진행 상황을 확인하세요.',
                      style: TextStyle(
                        color: Color(0xffd8e6eb),
                        fontSize: 16,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: widget.login,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xffffcb72),
                        foregroundColor: const Color(0xff182b40),
                      ),
                      icon: const Icon(Icons.arrow_forward, size: 19),
                      label: const Text('입찰 업무 열기'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 30, 20, 36),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '고객센터 운영 위탁',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 23),
                  ),
                  const SizedBox(height: 5),
                  const Text('예시 발주 · 단계를 선택해 담당자의 업무를 확인하세요.'),
                  const SizedBox(height: 19),
                  LayoutBuilder(
                    builder: (context, box) {
                      final narrow = box.maxWidth < 620;
                      Widget selector(int index) {
                        final active = index == selected;
                        return Material(
                          color: active
                              ? const Color(0xffdbeae5)
                              : Colors.transparent,
                          child: ListTile(
                            selected: active,
                            onTap: () => setState(() => selected = index),
                            leading: Icon(steps[index].$6),
                            title: Text(
                              steps[index].$1,
                              style: TextStyle(
                                fontWeight: active
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            trailing: Icon(
                              active
                                  ? Icons.keyboard_arrow_down
                                  : Icons.chevron_right,
                              size: 19,
                            ),
                          ),
                        );
                      }

                      final detail = Padding(
                        padding: EdgeInsets.all(narrow ? 20 : 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              step.$2,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 21,
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(step.$3, style: const TextStyle(height: 1.6)),
                            const SizedBox(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(step.$4),
                                Text(
                                  step.$5,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 22,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: const Color(0xffbfcdc9)),
                        ),
                        child: narrow
                            ? Column(
                                children: [
                                  for (var i = 0; i < steps.length; i++) ...[
                                    selector(i),
                                    if (i == selected) detail,
                                    if (i < 2) const Divider(),
                                  ],
                                ],
                              )
                            : Row(
                                children: [
                                  SizedBox(
                                    width: 242,
                                    child: Column(
                                      children: [
                                        for (var i = 0; i < 3; i++) selector(i),
                                      ],
                                    ),
                                  ),
                                  Expanded(child: detail),
                                ],
                              ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
