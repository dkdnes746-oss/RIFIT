import 'package:flutter/material.dart';

import 'guide_video_stub.dart'
    if (dart.library.js_interop) 'guide_video_web.dart';

enum GuideTopic {
  partners('partners', '운영기업을 찾아\n제안 요청하기', 23, [
    '운영 분야를 골라 업체 목록을 엽니다.',
    '검증된 주력분야와 사례를 확인하고 후보를 저장합니다.',
    '저장한 업체에 보낼 제안 요청을 작성합니다.',
  ]),
  flow('flow', 'AI 예비 심사와\n최종 점수 확인하기', 26, [
    '예시 입찰에서 접수된 제안서를 선택합니다.',
    'AI 예비 평가를 실행하고 항목별 점수와 제안서 근거 페이지를 봅니다.',
    '심사위원이 기록한 최종 점수를 확인합니다.',
  ]);

  const GuideTopic(this.slug, this.title, this.seconds, this.steps);
  final String slug, title;
  final int seconds;
  final List<String> steps;
}

class GuideVideo extends StatelessWidget {
  const GuideVideo({required this.topic, super.key});
  final GuideTopic topic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            topic.title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${topic.seconds}초 · 한국어 자막',
          style: theme.textTheme.bodySmall?.copyWith(
            color: palette.onSurfaceVariant,
          ),
        ),
      ],
    );
    final transcript = ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: const Text('단계별 설명'),
      children: [
        for (final step in topic.steps)
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(step)),
      ],
    );
    final player = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: AspectRatio(
        aspectRatio: 35 / 22,
        child: buildGuideVideoPlayer(
          slug: topic.slug,
          title: topic.title.replaceAll('\n', ' '),
          allowAutoplay: !MediaQuery.disableAnimationsOf(context),
        ),
      ),
    );

    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          return Padding(
            padding: EdgeInsets.all(wide ? 22 : 12),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            header,
                            const SizedBox(height: 10),
                            transcript,
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(flex: 7, child: player),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      const SizedBox(height: 12),
                      player,
                      transcript,
                    ],
                  ),
          );
        },
      ),
    );
  }
}
