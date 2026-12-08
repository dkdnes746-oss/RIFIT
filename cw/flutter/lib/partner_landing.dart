import 'dart:async';

import 'package:flutter/material.dart';

import 'guide_video.dart';

const _partnerCyan = Color(0xff086687);
const _partnerCyanHover = Color(0xff075875);
const _partnerInk = Color(0xff122336);
const _partnerIce = Color(0xffecf7fb);
const _partnerIcePressed = Color(0xffd6ecf5);
const _partnerQuiet = Color(0xff425c6b);
const _partnerLine = Color(0xffb9d2dd);

const _categories = [
  (
    name: '고객센터',
    tab: '상담',
    icon: Icons.headset_mic_outlined,
    company: '새봄 운영파트너',
    specialty: '고객 상담',
    share: 65,
  ),
  (
    name: '채용대행',
    tab: '채용',
    icon: Icons.groups_outlined,
    company: '마루 채용파트너',
    specialty: '채용 운영',
    share: 75,
  ),
  (
    name: '급여·인사관리',
    tab: '급여·인사',
    icon: Icons.receipt_long_outlined,
    company: '모아 급여운영',
    specialty: '급여 운영',
    share: 70,
  ),
  (
    name: '물류센터',
    tab: '물류',
    icon: Icons.warehouse_outlined,
    company: '도담 현장운영',
    specialty: '물류 현장 운영',
    share: 70,
  ),
];

class PartnerLanding extends StatefulWidget {
  const PartnerLanding({
    super.key,
    required this.open,
    required this.preview,
    this.paid,
  });

  final void Function(String role, String section) open;
  final bool preview;
  final VoidCallback? paid;

  @override
  State<PartnerLanding> createState() => _PartnerLandingState();
}

class _PartnerLandingState extends State<PartnerLanding> {
  String _category = '';
  bool _photoEntered = false;
  final _marketKey = GlobalKey();

  Duration get _controlDuration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 140);

  ButtonStyle get _primaryStyle => _primaryButton.copyWith(
    animationDuration: _controlDuration,
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.pressed)) return _partnerInk;
      return states.contains(WidgetState.hovered)
          ? _partnerCyanHover
          : _partnerCyan;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      return states.contains(WidgetState.focused)
          ? const BorderSide(color: _partnerInk, width: 2)
          : null;
    }),
  );

  ButtonStyle get _outlineStyle => _outlineButton.copyWith(
    animationDuration: _controlDuration,
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.pressed)) return _partnerIcePressed;
      if (states.contains(WidgetState.hovered)) return _partnerIce;
      return Colors.white;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return const BorderSide(color: _partnerCyan, width: 2);
      }
      return BorderSide(
        color: states.contains(WidgetState.hovered)
            ? _partnerCyan
            : _partnerLine,
      );
    }),
  );

  ButtonStyle get _textStyle =>
      TextButton.styleFrom(
        foregroundColor: _partnerCyan,
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
        minimumSize: const Size(44, 44),
        animationDuration: _controlDuration,
      ).copyWith(
        side: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.focused)
              ? const BorderSide(color: _partnerCyan, width: 2)
              : null;
        }),
      );

  void _find([String category = '']) {
    widget.open(
      'buyer',
      category.isEmpty ? 'directory' : 'directory:$category',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, viewport) {
          final wide = viewport.maxWidth >= 860;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _width(
                wide: wide,
                top: wide ? 62 : 30,
                bottom: wide ? 58 : 35,
                child: _hero(wide),
              ),
              ColoredBox(
                color: _partnerIce,
                child: _width(
                  wide: wide,
                  top: wide ? 38 : 28,
                  bottom: wide ? 38 : 29,
                  child: _discovery(wide),
                ),
              ),
              _width(
                wide: wide,
                top: wide ? 39 : 29,
                bottom: wide ? 11 : 8,
                child: const GuideVideo(topic: GuideTopic.partners),
              ),
              _width(
                wide: wide,
                top: wide ? 24 : 16,
                bottom: wide ? 37 : 27,
                child: _paid(wide),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _width({
    required bool wide,
    required double top,
    required double bottom,
    required Widget child,
  }) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1216),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          wide ? 32 : 18,
          top,
          wide ? 32 : 18,
          bottom,
        ),
        child: SizedBox(width: double.infinity, child: child),
      ),
    ),
  );

  Widget _hero(bool wide) {
    final introduction = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: LayoutBuilder(
            builder: (context, space) {
              final size = (space.maxWidth / 8.6).clamp(
                27.0,
                wide ? 54.0 : 43.0,
              );
              return Text.rich(
                const TextSpan(
                  text: '운영기업을 찾고\n',
                  children: [
                    TextSpan(
                      text: '제안서를 받으세요',
                      style: TextStyle(color: _partnerCyan),
                    ),
                  ],
                ),
                style: TextStyle(
                  color: _partnerInk,
                  fontSize: size,
                  height: 1.17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -size * .03,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 475),
          child: const Text(
            '고객센터부터 급여·인사관리까지, 업무에 맞는 운영기업에 제안을 요청하고 받은 제안서를 한곳에서 비교하세요.',
            style: TextStyle(color: _partnerQuiet, fontSize: 17, height: 1.6),
          ),
        ),
        const SizedBox(height: 23),
        Wrap(
          spacing: 10,
          runSpacing: 9,
          children: [
            FilledButton.icon(
              onPressed: () => widget.open('buyer', 'bidNew'),
              style: _primaryStyle,
              label: const Text('제안 요청 시작'),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              iconAlignment: IconAlignment.end,
            ),
            OutlinedButton(
              onPressed: _find,
              style: _outlineStyle,
              child: const Text('운영기업 찾기'),
            ),
          ],
        ),
        const SizedBox(height: 7),
        TextButton.icon(
          onPressed: () => widget.open('operator', 'bids'),
          style: _textStyle,
          label: const Text('입찰공고 보기'),
          icon: const Icon(Icons.chevron_right_rounded, size: 19),
          iconAlignment: IconAlignment.end,
        ),
      ],
    );
    final photo = AspectRatio(
      aspectRatio: wide ? 1.32 : 1.63,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: _partnerIce,
          child: Image.asset(
            'assets/images/partner.webp',
            width: double.infinity,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -.05),
            semanticLabel: '고객센터에서 운영 업무를 논의하는 동료들',
            errorBuilder: (_, _, _) => const SizedBox.expand(),
            frameBuilder: (context, child, frame, _) {
              if (frame == null || _photoEntered) return child;
              final reduced = MediaQuery.disableAnimationsOf(context);
              return TweenAnimationBuilder<double>(
                tween: Tween(begin: reduced ? 1 : 1.14, end: 1),
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 620),
                curve: const Cubic(.16, 1, .30, 1),
                onEnd: () => _photoEntered = true,
                builder: (context, scale, image) => Transform.scale(
                  scale: reduced ? 1 : scale,
                  alignment: const Alignment(.23, -.12),
                  child: image,
                ),
                child: child,
              );
            },
          ),
        ),
      ),
    );
    final overlay = wide && MediaQuery.textScalerOf(context).scale(16) <= 20;
    final preview = _MarketPreview(
      key: _marketKey,
      overlay: overlay,
      open: _find,
    );
    final stage = overlay
        ? Stack(
            children: [
              photo,
              Positioned(left: 16, right: 16, bottom: 16, child: preview),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [photo, const SizedBox(height: 10), preview],
          );
    return wide
        ? Row(
            children: [
              Expanded(flex: 10, child: introduction),
              const SizedBox(width: 38),
              Expanded(flex: 11, child: stage),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [introduction, const SizedBox(height: 19), stage],
          );
  }

  Widget _discovery(bool wide) {
    final search = LayoutBuilder(
      builder: (context, space) {
        final field = DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _category,
          decoration: InputDecoration(
            labelText: '운영 분야',
            filled: true,
            fillColor: Colors.white,
            prefixIcon: const Icon(Icons.search_rounded, color: _partnerCyan),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: _partnerLine),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: _partnerLine),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: _partnerCyan, width: 2),
            ),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('전체 분야')),
            for (final category in _categories)
              DropdownMenuItem(
                value: category.name,
                child: Text(category.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => setState(() => _category = value ?? ''),
        );
        final submit = FilledButton(
          onPressed: () => _find(_category),
          style: _primaryStyle,
          child: const Text('분야 검색'),
        );
        if (space.maxWidth >= 430) {
          return Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: 8),
              submit,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [field, const SizedBox(height: 8), submit],
        );
      },
    );
    final description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            '운영 분야로 찾기',
            style: TextStyle(
              color: _partnerInk,
              fontSize: wide ? 29 : 25,
              height: 1.27,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '관심 있는 분야의 운영기업과 수행 사례를 확인하세요.',
          style: TextStyle(color: _partnerQuiet, fontSize: 15, height: 1.55),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          Row(
            children: [
              Expanded(child: description),
              const SizedBox(width: 24),
              Expanded(child: search),
            ],
          )
        else ...[
          description,
          const SizedBox(height: 15),
          search,
        ],
        const SizedBox(height: 17),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in _categories)
              OutlinedButton.icon(
                onPressed: () => _find(category.name),
                style: _outlineStyle,
                icon: Icon(category.icon, size: 18),
                label: Text(category.name),
              ),
          ],
        ),
      ],
    );
  }

  Widget _paid(bool wide) {
    final description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: const Text(
            '구독·건별 지원',
            style: TextStyle(
              color: _partnerInk,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'AI 제안서 분석과 입찰 지원에 필요한 유료 서비스를 확인하세요.',
          style: TextStyle(color: _partnerQuiet, height: 1.55),
        ),
      ],
    );
    final action = OutlinedButton.icon(
      onPressed: widget.paid ?? () => widget.open('buyer', 'billing'),
      style: _outlineStyle,
      label: Text(widget.preview ? '유료 기능 체험' : '유료 서비스 보기'),
      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
      iconAlignment: IconAlignment.end,
    );
    return wide
        ? Row(
            children: [
              Expanded(child: description),
              const SizedBox(width: 18),
              action,
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [description, const SizedBox(height: 12), action],
          );
  }
}

class _MarketPreview extends StatefulWidget {
  const _MarketPreview({super.key, required this.overlay, required this.open});

  final bool overlay;
  final ValueChanged<String> open;

  @override
  State<_MarketPreview> createState() => _MarketPreviewState();
}

class _MarketPreviewState extends State<_MarketPreview> {
  Timer? _walkthrough;
  bool _started = false;
  bool _userSelected = false;
  int _selected = 0;
  int _direction = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _stop();
    } else if (!_started) {
      _started = true;
      _walkthrough = Timer.periodic(const Duration(milliseconds: 1480), (_) {
        _select(_selected + 1);
        if (_selected == _categories.length - 1) _stop();
      });
    }
  }

  void _stop() {
    _walkthrough?.cancel();
    _walkthrough = null;
  }

  void _select(int index, {bool manual = false}) {
    if (manual) {
      _started = true;
      _stop();
    }
    if (_selected == index) return;
    setState(() {
      _direction = index > _selected ? 1 : -1;
      _selected = index;
      _userSelected = manual;
    });
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final current = _categories[_selected];
    final tabTextStyle = Theme.of(context).textTheme.labelLarge;
    final profile = Row(
      key: ValueKey(_selected),
      children: [
        ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _partnerIce,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(current.icon, size: 19, color: _partnerCyan),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                current.company,
                style: const TextStyle(
                  color: _partnerInk,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '주력 분야 · ${current.specialty} ${current.share}%',
                style: const TextStyle(color: _partnerQuiet, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
    final content = reduced
        ? profile
        : ClipRect(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 270),
              switchInCurve: const Cubic(.16, 1, .30, 1),
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) {
                final incoming = child.key == profile.key;
                return ExcludeSemantics(
                  excluding: !incoming,
                  child: SlideTransition(
                    position: Tween(
                      begin: Offset(_direction * (incoming ? .12 : -.12), 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                );
              },
              child: profile,
            ),
          );
    final card = MouseRegion(
      onEnter: (_) => _stop(),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) {
          if (focused) _stop();
        },
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: widget.overlay ? null : Border.all(color: _partnerLine),
            boxShadow: widget.overlay
                ? const [
                    BoxShadow(
                      blurRadius: 24,
                      offset: Offset(0, 7),
                      color: Color(0x26122336),
                    ),
                  ]
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '운영기업 프로필 예시',
                  style: TextStyle(
                    color: _partnerQuiet,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                Wrap(
                  spacing: 3,
                  runSpacing: 2,
                  children: [
                    for (var index = 0; index < _categories.length; index++)
                      Semantics(
                        selected: index == _selected,
                        child: TextButton(
                          onPressed: () => _select(index, manual: true),
                          style: TextButton.styleFrom(
                            foregroundColor: index == _selected
                                ? _partnerCyan
                                : _partnerInk,
                            backgroundColor: index == _selected
                                ? _partnerIce
                                : null,
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(7),
                            ),
                            animationDuration: reduced
                                ? Duration.zero
                                : const Duration(milliseconds: 140),
                            textStyle: tabTextStyle?.copyWith(
                              fontSize: 13,
                              fontWeight: index == _selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          child: Text(_categories[index].tab),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        liveRegion: _userSelected,
                        child: content,
                      ),
                    ),
                    const SizedBox(width: 5),
                    IconButton(
                      tooltip: '이 분야 운영기업 보기',
                      onPressed: () {
                        _stop();
                        widget.open(current.name);
                      },
                      style: IconButton.styleFrom(
                        foregroundColor: _partnerCyan,
                        backgroundColor: _partnerIce,
                      ),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 0 : 14, end: 0),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 720),
      curve: const Interval(.18, 1, curve: Cubic(.16, 1, .30, 1)),
      builder: (context, offset, child) => Transform.translate(
        offset: Offset(0, reduced ? 0 : offset),
        child: child,
      ),
      child: card,
    );
  }
}

final _primaryButton = FilledButton.styleFrom(
  backgroundColor: _partnerCyan,
  foregroundColor: Colors.white,
  minimumSize: const Size(44, 48),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
);

final _outlineButton = OutlinedButton.styleFrom(
  backgroundColor: Colors.white,
  foregroundColor: _partnerCyan,
  side: const BorderSide(color: _partnerLine),
  minimumSize: const Size(44, 46),
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
);
