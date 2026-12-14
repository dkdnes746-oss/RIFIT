import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_comparison.dart';
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;
import 'preferences.dart';

typedef _Contract = ({String id, String company, String work, bool completed});
typedef _Review = ({int rating, String text});

final _sampleContracts = <_Contract>[
  (
    id: 'sample-logistics-contract',
    company: logisticsComparisonA.name,
    work: '물류센터 운영 위탁',
    completed: true,
  ),
  (
    id: 'sample-not-yet-contracted',
    company: logisticsComparisonB.name,
    work: '물류 운영 지원',
    completed: false,
  ),
];

class BuyerContractReviews extends StatefulWidget {
  const BuyerContractReviews({super.key, required this.demo});

  final bool demo;

  @override
  State<BuyerContractReviews> createState() => _BuyerContractReviewsState();
}

class _BuyerContractReviewsState extends State<BuyerContractReviews> {
  Map<String, _Review> _read() {
    try {
      final raw = readBuyerContractReviews();
      if (raw == null) return {};
      if (jsonDecode(raw) case final Map<String, dynamic> data) {
        return {
          for (final entry in data.entries)
            if (entry.value case {'rating': final int rating, 'text': final String text}
                when rating >= 1 && rating <= 5)
              entry.key: (rating: rating, text: text),
        };
      }
    } catch (_) {
      // Keep the sample contracts visible when browser storage is unavailable.
    }
    return {};
  }

  Future<void> _open(_Contract contract, _Review? saved) async {
    if (!contract.completed) return;
    final changed = await showDialog<bool>(
      context: context,
      builder: (context) => _ReviewEditor(
        company: contract.company,
        saved: saved,
        onSave: (review) {
          final reviews = {..._read(), contract.id: review};
          writeBuyerContractReviews(jsonEncode({
            for (final entry in reviews.entries)
              entry.key: {'rating': entry.value.rating, 'text': entry.value.text},
          }));
        },
      ),
    );
    if (mounted && changed == true) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final reviews = widget.demo ? _read() : const <String, _Review>{};
    final theme = Theme.of(context).textTheme;
    return PageSurface(
      children: [
        const PageHeading('계약·후기', '계약을 완료한 운영기업에 후기를 남길 수 있습니다.'),
        if (!widget.demo)
          const Panel(child: Text('샘플 체험에서 계약 후기를 작성해 볼 수 있습니다.'))
        else ...[
          const Text('체험용 계약 · 후기는 이 브라우저에 저장됩니다.'),
          const SizedBox(height: 12),
          for (final contract in _sampleContracts) ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(contract.company, style: theme.titleMedium),
                      StatusLabel(
                        contract.completed ? '계약 완료' : '계약 대기',
                        accent: contract.completed,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(contract.work),
                  const SizedBox(height: 12),
                  if (reviews[contract.id] case final review?) ...[
                    Text('${review.rating}/5점', style: theme.labelLarge),
                    const SizedBox(height: 4),
                    Text(review.text),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => _open(contract, review),
                      child: const Text('후기 수정'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: contract.completed ? () => _open(contract, null) : null,
                      child: const Text('후기 작성'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

class _ReviewEditor extends StatefulWidget {
  const _ReviewEditor({
    required this.company,
    required this.saved,
    required this.onSave,
  });

  final String company;
  final _Review? saved;
  final ValueChanged<_Review> onSave;

  @override
  State<_ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<_ReviewEditor> {
  late final _text = TextEditingController(text: widget.saved?.text);
  late var _rating = widget.saved?.rating ?? 0;
  var _failed = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    try {
      widget.onSave((rating: _rating, text: _text.text.trim()));
      Navigator.pop(context, true);
    } catch (_) {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${widget.company} 계약 후기'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_rating > 0 ? '평점 $_rating/5점' : '평점을 선택하세요'),
          Wrap(
            children: [
              for (var rating = 1; rating <= 5; rating++)
                IconButton(
                  tooltip: '$rating점',
                  isSelected: _rating == rating,
                  onPressed: () => setState(() => _rating = rating),
                  icon: Icon(rating <= _rating ? Icons.star : Icons.star_border),
                ),
            ],
          ),
          TextField(
            controller: _text,
            decoration: const InputDecoration(labelText: '계약 후기'),
            minLines: 3,
            maxLines: 5,
            maxLength: 500,
            onChanged: (_) => setState(() {}),
          ),
          if (_failed) const Text('브라우저에 후기를 저장하지 못했습니다.'),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
      FilledButton(
        onPressed: _rating == 0 || _text.text.trim().isEmpty ? null : _save,
        child: const Text('후기 저장'),
      ),
    ],
  );
}
