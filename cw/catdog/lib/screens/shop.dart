import 'package:catdog/psig_palette.dart';
import 'package:catdog/psig_store.dart';
import 'package:flutter/material.dart';

import 'advice_theme.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

const _navy = psigBlackberry;
const _shopBlue = psigPlum;

const _plus = 'psig_plus_monthly';
const _cases = [
  (
    id: 'psig_walk_case',
    label: '보행 분석',
    description: '보행 영상 1건을 분석합니다.',
    icon: Icons.pets_outlined,
  ),
  (
    id: 'psig_behavior_case',
    label: '행동 분석',
    description: '행동 영상 1건을 분석합니다.',
    icon: Icons.videocam_outlined,
  ),
  (
    id: 'psig_vet_case',
    label: '수의사 서면 상담',
    description: '선택한 수의사에게 질문 1건을 보냅니다.',
    icon: Icons.chat_bubble_outline,
  ),
];

class PsigShop extends StatefulWidget {
  const PsigShop({required this.store, super.key});
  final PsigStore store;
  @override
  State<PsigShop> createState() => _PsigShopState();
}

class _PsigShopState extends State<PsigShop> {
  Map<String, ProductDetails> products = {};
  bool loading = false;
  String? busy, loadError, notice, resultFor;
  bool error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PsigShop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      products = {};
      resultFor = null;
      busy = null;
      notice = null;
      _load();
    }
  }

  Future<void> _load() async {
    final store = widget.store;
    if (store.preview) {
      loading = false;
      loadError = null;
      return;
    }
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      final list = await store.products();
      if (mounted && store == widget.store) {
        setState(() => products = {for (final p in list) p.id: p});
      }
    } catch (e) {
      if (mounted && store == widget.store) {
        setState(() {
          products = {};
          loadError = '상품을 불러오지 못했습니다. ${_message(e)}';
        });
      }
    } finally {
      if (mounted && store == widget.store) setState(() => loading = false);
    }
  }

  Future<void> _purchase(String id) async {
    if (busy != null) return;
    final store = widget.store;
    setState(() {
      busy = id;
      resultFor = id;
      notice = null;
    });
    try {
      if (id == 'restore') {
        await store.restorePurchases();
      } else {
        await store.buy(id);
      }
      if (mounted && store == widget.store) {
        setState(() {
          error = false;
          notice = id == 'restore'
              ? '스토어에 복원을 요청했습니다. 확인된 구독은 내 이용 현황에 반영됩니다.'
              : store.preview
              ? '체험용 이용 현황에 반영했습니다.'
              : '구매 요청을 보냈습니다. 스토어 확인 후 내 이용 현황에 반영됩니다.';
        });
      }
    } catch (e) {
      if (mounted && store == widget.store) {
        setState(() {
          error = true;
          notice = _message(e);
        });
      }
    } finally {
      if (mounted && store == widget.store) setState(() => busy = null);
    }
  }

  String _message(Object e) =>
      e.toString().replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '');
  Widget _button(String id, String name, {bool active = false}) {
    final product = products[id];
    final paused =
        id == 'psig_vet_case' &&
        (!widget.store.adviceEnabled ||
            !widget.store.vets.any((v) => v['available'] == true));
    final available = !paused && (widget.store.preview || product != null);
    final text = paused
        ? '상담 접수 준비 중'
        : active
        ? '구독 이용 중'
        : busy == id
        ? '요청 중…'
        : widget.store.preview
        ? '무료로 체험'
        : product == null
        ? (loading ? '가격 확인 중' : '구매 불가')
        : '${product.price} · ${id == _plus ? '월 구독' : '1회 구매'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: name,
          child: FilledButton(
            onPressed: active || busy != null || !available || loading
                ? null
                : () => _purchase(id),
            child: Text(text),
          ),
        ),
        if (resultFor == id && notice != null) _notice(),
      ],
    );
  }

  Widget _notice() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Semantics(
      liveRegion: true,
      child: Text(
        notice!,
        style: TextStyle(
          color: error ? Theme.of(context).colorScheme.error : _shopBlue,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final ent = widget.store.entitlements;
      final active = ent['subscription'] == true;
      final theme = Theme.of(context);
      final heading = theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: _navy,
      );
      return AdviceTheme(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '내 이용 현황',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          active ? 'PSIG 플러스 이용 중' : '무료 플랜',
                          style: const TextStyle(color: psigWhite),
                        ),
                        const Divider(color: psigPlum, height: 26),
                        Wrap(
                          spacing: 16,
                          runSpacing: 8,
                          children: [
                            for (final entry in [
                              ('AI 문진', 'textChecks'),
                              ('보행', 'walkCredits'),
                              ('행동', 'behaviorCredits'),
                              ('서면 상담', 'vetCredits'),
                            ])
                              Text(
                                '${entry.$1} ${ent[entry.$2] ?? 0}회',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.store.preview
                        ? '체험 공간에서는 비용 없이 구독과 건별 이용권을 사용해 볼 수 있습니다.'
                        : '구독과 건별 이용권은 스토어에서 표시한 현지 가격으로 결제합니다.',
                  ),
                  const SizedBox(height: 23),
                  Text('무료 이용', style: heading),
                  const SizedBox(height: 5),
                  const Text('건강 기록을 작성하고 최초 AI 문진 1회를 이용할 수 있습니다.'),
                  const SizedBox(height: 24),
                  Text('월 구독', style: heading),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: psigWhite,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PSIG 플러스',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: _shopBlue,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            '월 10회 AI 문진, 주간 변화 요약과 그래프, 추적 알림, 병원용 기록 PDF를 이용합니다.',
                          ),
                          const SizedBox(height: 10),
                          _button(_plus, 'PSIG 플러스', active: active),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 25),
                  Text('건별 이용권', style: heading),
                  const SizedBox(height: 5),
                  const Text('구독과 별도로 필요한 항목을 한 건씩 이용합니다.'),
                  for (final item in _cases) ...[
                    const Divider(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(item.icon, color: _shopBlue, size: 23),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.label, style: heading),
                              const SizedBox(height: 3),
                              Text(item.description),
                              const SizedBox(height: 6),
                              _button(item.id, item.label),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (!widget.store.preview) ...[
                    if (loading)
                      const LinearProgressIndicator(
                        semanticsLabel: '스토어 상품 조회 중',
                      ),
                    if (!loading &&
                        (loadError != null || products.length < 4)) ...[
                      const SizedBox(height: 13),
                      Text(loadError ?? '현재 스토어에서 조회되지 않는 상품이 있습니다.'),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: busy != null ? null : _load,
                          child: const Text('상품 다시 조회'),
                        ),
                      ),
                    ],
                    const Divider(height: 26),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: busy != null
                            ? null
                            : () => _purchase('restore'),
                        icon: const Icon(Icons.restore),
                        label: const Text('구독 구매 복원'),
                      ),
                    ),
                  ],
                  if (resultFor == 'restore' && notice != null) _notice(),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
