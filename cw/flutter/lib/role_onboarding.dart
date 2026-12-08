import 'package:flutter/material.dart';

import 'board_style.dart';

class RoleOnboarding extends StatelessWidget {
  const RoleOnboarding({
    super.key,
    required this.buyer,
    required this.preview,
    required this.onStart,
    required this.onSwitchRole,
    required this.onBack,
    this.onPaid,
    this.board = false,
  });

  final bool buyer;
  final bool preview;
  final bool board;
  final VoidCallback onStart;
  final VoidCallback onSwitchRole;
  final VoidCallback onBack;
  final VoidCallback? onPaid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final role = buyer ? '사용기업' : '운영기업';
    final otherRole = buyer ? '운영기업' : '사용기업';

    return Scaffold(
      backgroundColor: board ? BoardStyle.paper : theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final scaledBody = MediaQuery.textScalerOf(context).scale(16);
                final wide = bounds.maxWidth >= 790 && scaledBody <= 21;
                final inset = wide ? 40.0 : 16.0;
                final introContent = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      headingLevel: 1,
                      child: Text(
                        board &&
                                !wide &&
                                bounds.maxWidth < 420 &&
                                scaledBody > 19
                            ? '$role\n이용 안내'
                            : '$role 이용 안내',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: board ? FontWeight.w900 : FontWeight.w700,
                          fontSize: board
                              ? (wide
                                    ? 43
                                    : bounds.maxWidth < 360
                                    ? 28
                                    : 33)
                              : null,
                          letterSpacing: board ? -1 : null,
                          color: board ? BoardStyle.ink : null,
                          height: 1.22,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      buyer
                          ? '맡길 업무에 맞는 운영기업을 찾아 여러 곳에 제안을 요청하고, 우리 회사의 기준으로 비교하세요.'
                          : '우리 회사에 맞는 입찰을 찾아 제안서를 제출하고, 수행 사례를 다음 발주 담당자에게 소개하세요.',
                      style: theme.textTheme.titleMedium?.copyWith(
                        height: 1.6,
                        color: board ? BoardStyle.ink : null,
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: onStart,
                      style: board
                          ? FilledButton.styleFrom(
                              foregroundColor: BoardStyle.ink,
                              backgroundColor: BoardStyle.yellow,
                              minimumSize: const Size(48, 50),
                              shape: const RoundedRectangleBorder(
                                side: BoardStyle.line,
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            )
                          : null,
                      icon: Icon(
                        preview ? Icons.arrow_forward : Icons.mail_outline,
                      ),
                      label: Text(preview ? '$role으로 체험 시작' : '회사 이메일로 로그인'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      preview
                          ? '예시 기업과 자료로 진행합니다. 입력한 내용은 이 탭에서만 사용합니다.'
                          : '소속 기업의 회사 이메일로 인증하고 승인된 기업 업무 공간을 엽니다.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.5,
                        color: board ? BoardStyle.ink : colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                );

                final intro = board
                    ? Container(
                        padding: EdgeInsets.all(wide ? 24 : 18),
                        margin: const EdgeInsets.only(right: 5, bottom: 5),
                        decoration: BoardStyle.panel(
                          buyer ? BoardStyle.lavender : BoardStyle.mint,
                        ),
                        child: introContent,
                      )
                    : introContent;

                final taskList = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: buyer
                      ? [
                          _Task(
                            board: board,
                            icon: Icons.search,
                            title: '운영기업 찾기',
                            description:
                                '무료 홍보관에서 검증된 매출 비중과 대표 사례를 살펴보고 후보 업체를 찜합니다.',
                          ),
                          _Task(
                            board: board,
                            icon: Icons.outbox_outlined,
                            title: '제안 요청 보내기',
                            description:
                                '찜한 업체를 불러와 업무 범위, 마감일, 평가기준과 배점을 정하고 초대합니다.',
                          ),
                          _Task(
                            board: board,
                            icon: Icons.compare_arrows,
                            title: '제안서 비교·심사',
                            description:
                                '접수된 제안의 운영 인력, 실적, 비용을 비교하고 심사위원의 최종 점수를 기록합니다.',
                          ),
                        ]
                      : [
                          _Task(
                            board: board,
                            icon: Icons.event_available_outlined,
                            title: '참여할 입찰 찾기',
                            description:
                                '공개 공고와 우리 회사가 초대받은 입찰에서 일정과 필수 제출 서류를 확인합니다.',
                          ),
                          _Task(
                            board: board,
                            icon: Icons.upload_file_outlined,
                            title: '제안서 제출하기',
                            description:
                                '회사 입찰 폴더에서 제안서와 증빙을 준비하고 마감 전에 제출합니다.',
                          ),
                          _Task(
                            board: board,
                            icon: Icons.storefront_outlined,
                            title: '주력 분야 알리기',
                            description:
                                '무료 회사 프로필에 대표 사례를 게시하고, 매출 증빙을 제출해 주력 분야 검증을 요청합니다.',
                          ),
                        ],
                );

                final tasks = board
                    ? DecoratedBox(
                        decoration: const BoxDecoration(
                          color: BoardStyle.white,
                          border: Border(
                            left: BoardStyle.line,
                            right: BoardStyle.line,
                            top: BoardStyle.line,
                          ),
                        ),
                        child: taskList,
                      )
                    : taskList;
                final topActionStyle = board
                    ? TextButton.styleFrom(
                        foregroundColor: BoardStyle.ink,
                        minimumSize: const Size(44, 48),
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null;
                return ListView(
                  padding: EdgeInsets.fromLTRB(inset, 8, inset, 30),
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      children: [
                        TextButton.icon(
                          onPressed: onBack,
                          style: topActionStyle,
                          icon: const Icon(Icons.arrow_back, size: 18),
                          label: const Text('RIFIT 첫 화면'),
                        ),
                        TextButton.icon(
                          onPressed: onSwitchRole,
                          style: topActionStyle,
                          icon: const Icon(Icons.swap_horiz, size: 19),
                          label: Text('$otherRole 안내'),
                        ),
                      ],
                    ),
                    if (board)
                      const Divider(
                        color: BoardStyle.ink,
                        height: 2,
                        thickness: 2,
                      )
                    else
                      const Divider(),
                    SizedBox(height: wide ? 42 : 24),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 4, child: intro),
                          SizedBox(width: board ? 28 : 56),
                          Expanded(flex: 5, child: tasks),
                        ],
                      )
                    else ...[
                      intro,
                      const SizedBox(height: 22),
                      tasks,
                    ],
                    SizedBox(height: wide ? 30 : 20),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: board
                            ? BoardStyle.white
                            : colors.surfaceContainerLow,
                        border: board
                            ? const Border.fromBorderSide(BoardStyle.line)
                            : Border.all(color: colors.outlineVariant),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(wide ? 22 : 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              container: true,
                              headingLevel: 2,
                              child: Text(
                                buyer
                                    ? '심사에 추가 지원이 필요할 때'
                                    : '입찰 준비와 홍보를 넓히고 싶을 때',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: board
                                      ? FontWeight.w800
                                      : FontWeight.w700,
                                  color: board ? BoardStyle.ink : null,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              buyer
                                  ? '업무 구독으로 AI 제안서 요약, 항목별 예비 점수와 원문 근거를 확인합니다. 입찰 대행과 현장 심사 지원은 건별로 신청합니다.'
                                  : '업무 구독은 민간 입찰 알림과 입찰 준비 분석을 제공합니다. 홍보관 상단 광고는 별도 홍보 구독으로, 제안서 피드백·발표 리허설은 건별로 신청합니다.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: board ? BoardStyle.ink : null,
                                height: 1.6,
                              ),
                            ),
                            if (onPaid != null) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: onPaid,
                                style: board
                                    ? OutlinedButton.styleFrom(
                                        backgroundColor: BoardStyle.white,
                                        foregroundColor: BoardStyle.ink,
                                        side: BoardStyle.line,
                                        minimumSize: const Size(48, 48),
                                        shape: const RoundedRectangleBorder(),
                                      )
                                    : null,
                                icon: const Icon(Icons.arrow_forward, size: 18),
                                label: Text(
                                  preview ? '$role 유료 기능 체험' : '$role 유료 기능 보기',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Task extends StatelessWidget {
  const _Task({
    required this.board,
    required this.icon,
    required this.title,
    required this.description,
  });
  final bool board;
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: board
              ? const EdgeInsets.symmetric(horizontal: 16, vertical: 16)
              : const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: board
                    ? DecoratedBox(
                        decoration: const BoxDecoration(
                          color: BoardStyle.paper,
                          border: Border.fromBorderSide(BoardStyle.line),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(icon, color: BoardStyle.ink, size: 19),
                        ),
                      )
                    : Icon(icon, color: theme.colorScheme.primary, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: board ? FontWeight.w800 : FontWeight.w700,
                          color: board ? BoardStyle.ink : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.55,
                        color: board ? BoardStyle.ink : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (board)
          const Divider(color: BoardStyle.ink, height: 2, thickness: 2)
        else
          const Divider(),
      ],
    );
  }
}
