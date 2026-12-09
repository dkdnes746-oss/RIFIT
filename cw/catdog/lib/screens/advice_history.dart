part of 'advice.dart';

class _AdviceHistory extends StatelessWidget {
  const _AdviceHistory({
    required this.store,
    required this.petId,
    required this.onHospitals,
  });
  final PsigStore store;
  final String petId;
  final VoidCallback onHospitals;
  @override
  Widget build(BuildContext context) {
    final list =
        _rows(store.consultations)
            .where(
              (item) => store.isVet
                  ? item['mine'] != true
                  : item['mine'] != false && item['petId'] == petId,
            )
            .toList()
          ..sort(
            (a, b) => _str(b['createdAt']).compareTo(_str(a['createdAt'])),
          );
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: _Feedback(
          store.isVet ? '아직 배정된 서면 상담이 없습니다.' : '이 반려동물의 상담 내역이 없습니다.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in list.indexed)
          _Consultation(
            key: ValueKey(item['id']),
            store: store,
            item: item,
            initiallyExpanded: index == 0,
            onHospitals: onHospitals,
          ),
      ],
    );
  }
}

String _adviceStatus(Object? status) => switch (status) {
  'requested' => '답변 대기',
  'awaiting_info' => '추가 정보 요청',
  'answered' => '답변 도착',
  'cancelled' => '신청 취소',
  'expired' => '기한 만료',
  _ => '상태 확인 중',
};

class _Consultation extends StatefulWidget {
  const _Consultation({
    required this.store,
    required this.item,
    required this.initiallyExpanded,
    required this.onHospitals,
    super.key,
  });
  final PsigStore store;
  final _Data item;
  final bool initiallyExpanded;
  final VoidCallback onHospitals;
  @override
  State<_Consultation> createState() => _ConsultationState();
}

class _ConsultationState extends State<_Consultation> {
  bool busy = false;
  String? error, notice;

  Future<void> _act(String action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      final payload = <String, dynamic>{'id': widget.item['id']};
      if (action == 'cancel') {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('상담을 취소할까요?'),
            content: const Text('취소하면 이 질문의 서면 상담이 종료됩니다.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('돌아가기'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('상담 취소'),
              ),
            ],
          ),
        );
        if (confirm != true || !mounted) return;
      } else {
        final entry = switch (action) {
          'reply' => (
            label: '수의사 서면 답변',
            key: 'answer',
            limit: 3000,
            submit: '답변 보내기',
          ),
          'askInfo' => (
            label: '추가로 확인할 내용',
            key: 'question',
            limit: 1000,
            submit: '보완 요청 보내기',
          ),
          _ => (
            label: '수의사에게 전달할 정보',
            key: 'information',
            limit: 2000,
            submit: '추가 정보 보내기',
          ),
        };
        final text = await showDialog<String>(
          context: context,
          builder: (_) => _ResponseEditor(
            label: entry.label,
            limit: entry.limit,
            submit: entry.submit,
          ),
        );
        if (text == null || !mounted) return;
        payload[entry.key] = text;
      }
      final result = await widget.store.action('advice.$action', payload);
      if (mounted) {
        setState(
          () => notice = result['status'] == 'expired'
              ? '응답 기한이 지나 상담이 종료됐습니다.'
              : switch (action) {
                  'cancel' => '상담을 취소했습니다.',
                  'reply' => '보호자에게 답변을 보냈습니다.',
                  'askInfo' => '추가 정보를 요청했습니다.',
                  _ => '수의사에게 정보를 보냈습니다.',
                },
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = _err(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.item, h = Theme.of(context).textTheme;
    final vet = widget.store.isVet,
        status = _str(c['status']),
        question = _str(c['question']);
    final open = status == 'requested' || status == 'awaiting_info';
    final details = _rows(c['sharedRecords']);
    final report = c['report'] is Map
        ? Map<String, dynamic>.from(c['report'] as Map)
        : null;
    final urgent =
        report?['status'] == 'urgent' ||
        (c['urgentFlags'] is List && (c['urgentFlags'] as List).isNotEmpty);
    final date = _day(c['createdAt'], time: true),
        expected = _day(c['expectedAt'], time: true);
    final provider = _str(c['vetName']);
    final pet = c['pet'] is Map ? _str(c['pet']['name']) : '';
    final answer = _str(c['answer']);
    Widget block(String label, String body, {bool physician = false}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: physician ? _ink : _tint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: h.labelLarge?.copyWith(
                    color: physician ? psigWhite : _blue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                SelectableText(
                  body,
                  style: TextStyle(color: physician ? Colors.white : _ink),
                ),
              ],
            ),
          ),
        );
    return ExpansionTile(
      key: PageStorageKey('psig-consultation-${c['id']}'),
      initiallyExpanded: widget.initiallyExpanded,
      tilePadding: EdgeInsets.zero,
      title: Text(
        question.isEmpty ? '서면 상담' : question,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: h.titleSmall?.copyWith(color: _ink, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [
          _adviceStatus(status),
          if (vet && pet.isNotEmpty) pet,
          if (provider.isNotEmpty && !vet) provider,
          date,
        ].where((s) => s.isNotEmpty).join(' · '),
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (open && expected.isNotEmpty) ...[
          Text('예상 답변 시각 · $expected'),
          _gap,
        ],
        if (urgent) ...[
          const _Feedback(
            '응급 신호가 포함된 자료입니다. 서면 답변을 기다리지 말고 동물병원에 연락하세요.',
            error: true,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: widget.onHospitals,
              child: const Text('동물병원 찾기'),
            ),
          ),
        ],
        if (question.isNotEmpty) block('보호자 질문', question),
        if (report != null && report.isNotEmpty)
          block(
            '보호자가 공유한 AI 요약',
            _summary(report).isEmpty ? _reportName(report) : _summary(report),
          ),
        if (details.isNotEmpty) ...[
          ExpansionTile(
            key: PageStorageKey('psig-received-records-${c['id']}'),
            tilePadding: EdgeInsets.zero,
            title: Text('공유한 건강 기록 ${details.length}건'),
            children: [
              for (final r in details)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(_recordName(r)),
                ),
            ],
          ),
          _gap,
        ],
        if (_str(c['infoQuestion']).isNotEmpty)
          block('수의사의 추가 질문', _str(c['infoQuestion'])),
        if (_str(c['information']).isNotEmpty)
          block('보호자가 추가한 정보', _str(c['information'])),
        if (answer.isNotEmpty)
          block(
            provider.isEmpty ? '담당 수의사 답변' : '담당 수의사 답변 · $provider',
            answer,
            physician: true,
          ),
        if (error != null) _Feedback(error!, error: true),
        if (notice != null) _Feedback(notice!),
        if (open)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (vet) ...[
                FilledButton(
                  onPressed: busy ? null : () => _act('reply'),
                  child: const Text('답변 작성'),
                ),
                if (status == 'requested')
                  OutlinedButton(
                    onPressed: busy ? null : () => _act('askInfo'),
                    child: const Text('추가 정보 요청'),
                  ),
              ] else ...[
                if (status == 'awaiting_info')
                  FilledButton(
                    onPressed: busy ? null : () => _act('provideInfo'),
                    child: const Text('추가 정보 작성'),
                  ),
                TextButton(
                  onPressed: busy ? null : () => _act('cancel'),
                  child: const Text('신청 취소'),
                ),
              ],
            ],
          ),
        _gap,
      ],
    );
  }
}

class _ResponseEditor extends StatefulWidget {
  const _ResponseEditor({
    required this.label,
    required this.limit,
    required this.submit,
  });
  final String label, submit;
  final int limit;
  @override
  State<_ResponseEditor> createState() => _ResponseEditorState();
}

class _ResponseEditorState extends State<_ResponseEditor> {
  final text = TextEditingController();
  bool invalid = false;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.label),
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    content: TextField(
      controller: text,
      minLines: 3,
      maxLines: 6,
      maxLength: widget.limit,
      decoration: InputDecoration(
        labelText: widget.label,
        border: const OutlineInputBorder(),
        errorText: invalid ? '내용을 입력해 주세요.' : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('닫기'),
      ),
      FilledButton(
        onPressed: () {
          final value = text.text.trim();
          if (value.isEmpty || value.length > widget.limit) {
            setState(() => invalid = true);
            return;
          }
          Navigator.pop(context, value);
        },
        child: Text(widget.submit),
      ),
    ],
  );
}
