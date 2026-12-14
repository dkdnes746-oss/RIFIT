import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_comparison.dart';
import '../company_summary/dashboard.dart';
import '../data/buyer_favorites.dart';
import '../data/buyer_showroom.dart';
import 'app.dart' show Panel;
import 'buyer_comparison_table.dart' show comparisonHeading;

class BuyerFavoritePicker extends StatefulWidget {
  const BuyerFavoritePicker({
    super.key,
    required this.favorites,
    required this.session,
    required this.onClose,
    required this.onOpenCompany,
  });

  final BuyerFavorites favorites;
  final BuyerComparisonSession session;
  final VoidCallback onClose;
  final ValueChanged<ComparisonCompany> onOpenCompany;

  @override
  State<BuyerFavoritePicker> createState() => _BuyerFavoritePickerState();
}

class _BuyerFavoritePickerState extends State<BuyerFavoritePicker> {
  final _picked = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.favorites.load());
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.favorites,
    builder: (context, _) {
      final favorites = widget.favorites;
      final session = widget.session;
      final remaining = comparisonLimit - session.companies.length;
      final companies = [
        for (final id in favorites.companyIds)
          (id: id, info: showroomCompany(id)),
      ]..sort((a, b) => a.info.name.compareTo(b.info.name));
      final chosen = [
        for (final company in companies)
          if (company.info.comparable case final option?
              when _picked.contains(company.id) && !session.contains(option))
            option,
      ];
      return Panel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            comparisonHeading(context, '찜한 기업 불러오기'),
            const SizedBox(height: 5),
            Semantics(
              liveRegion: true,
              child: Text(
                remaining == 0
                    ? '기존 업체를 제거한 뒤 추가할 수 있습니다'
                    : '남은 자리 $remaining곳 · ${chosen.length}곳 선택',
                style: const TextStyle(color: summarySecondary),
              ),
            ),
            const SizedBox(height: 12),
            if (favorites.loadFailed)
              Row(
                children: [
                  const Expanded(child: Text('찜한 기업을 불러오지 못했습니다.')),
                  TextButton(
                    onPressed: favorites.load,
                    child: const Text('다시 시도'),
                  ),
                ],
              )
            else if (!favorites.ready) ...[
              const LinearProgressIndicator(semanticsLabel: '찜한 기업을 불러오는 중'),
              const SizedBox(height: 8),
            ] else if (companies.isEmpty)
              const Text('아직 찜한 기업이 없습니다')
            else
              for (final (id: id, info: company) in companies) ...[
                const Divider(height: 1, color: summaryBorder),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        key: ValueKey('favorite-choice-$id'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(company.name),
                        subtitle: Text(
                          company.comparable == null
                              ? '연결된 기업 정보를 찾을 수 없습니다'
                              : [
                                  company.specialty ?? '전문 분야 미확인',
                                  if (company.comparable!
                                      .company.summary.years.isEmpty)
                                    '재무 미확인',
                                  if (session.contains(company.comparable!))
                                    '이미 추가됨',
                                ].join(' · '),
                        ),
                        value:
                            _picked.contains(id) &&
                            chosen.any((option) => option.id == id),
                        onChanged:
                            company.comparable == null ||
                                session.contains(company.comparable!) ||
                                remaining == 0 ||
                                (!_picked.contains(id) &&
                                    chosen.length >= remaining)
                            ? null
                            : (checked) => setState(() {
                                checked == true
                                    ? _picked.add(id)
                                    : _picked.remove(id);
                              }),
                      ),
                    ),
                    if (company.comparable case final option?)
                      TextButton(
                        onPressed: () => widget.onOpenCompany(option),
                        child: const Text('기업정보 보기'),
                      ),
                  ],
                ),
              ],
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(onPressed: widget.onClose, child: const Text('취소')),
                if (favorites.ready && companies.isEmpty)
                  OutlinedButton(
                    onPressed: () => context.go(buyerShowroomPath),
                    child: const Text('BPO 기업 홍보관으로 이동'),
                  )
                else
                  FilledButton(
                    onPressed: chosen.isEmpty || chosen.length > remaining
                        ? null
                        : () {
                            for (final company in chosen) {
                              session.add(company);
                            }
                            widget.onClose();
                          },
                    child: const Text('선택한 기업 추가'),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
