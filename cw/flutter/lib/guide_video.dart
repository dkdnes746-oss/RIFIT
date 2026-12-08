import 'package:flutter/material.dart';

import 'guide_video_stub.dart'
    if (dart.library.js_interop) 'guide_video_web.dart';

enum GuideTopic {
  partners('partners', '운영기업을 찾아 제안 요청하기', [
    '운영 분야를 골라 업체 목록을 엽니다.',
    '검증된 주력분야와 사례를 확인하고 후보를 저장합니다.',
    '저장한 업체에 보낼 제안 요청을 작성합니다.',
  ]),
  flow('flow', 'AI 예비 심사와 최종 점수 확인하기', [
    '예시 입찰에서 접수된 제안서를 선택합니다.',
    'AI 예비 평가를 실행하고 항목별 점수와 제안서 근거 페이지를 봅니다.',
    '심사위원이 기록한 최종 점수를 확인합니다.',
  ]);

  const GuideTopic(this.slug, this.title, this.steps);
  final String slug, title;
  final List<String> steps;
}

class GuideVideo extends StatelessWidget {
  const GuideVideo({required this.topic, super.key});
  final GuideTopic topic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final poster = guideMediaUrl('${topic.slug}.webp');
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: palette.outlineVariant),
    );
    return Material(
      color: palette.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 480;
            return Padding(
              padding: EdgeInsets.all(compact ? 12 : 16),
              child: Row(
                children: [
                  SizedBox(
                    width: compact ? 70 : 138,
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: ColoredBox(
                          color: palette.surfaceContainerHigh,
                          child: poster == null
                              ? Icon(
                                  Icons.play_arrow_rounded,
                                  color: palette.primary,
                                )
                              : Image.network(
                                  poster,
                                  fit: BoxFit.cover,
                                  excludeFromSemantics: true,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.play_arrow_rounded,
                                    color: palette.primary,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: compact ? 12 : 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          topic.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '영상 보기',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.play_circle_outline_rounded,
                    color: palette.primary,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          topic.title,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                      tooltip: '영상 닫기',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: buildGuideVideoPlayer(
                    slug: topic.slug,
                    title: topic.title,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'RIFIT 예시 화면 · 한국어 자막',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                for (final step in topic.steps)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(step),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
