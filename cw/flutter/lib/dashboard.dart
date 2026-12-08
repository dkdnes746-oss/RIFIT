import 'package:flutter/material.dart';
import 'workspace.dart';

const _navy = Color(0xff182b40);
const _muted = Color(0xff4e605e);

List<Map<String, dynamic>> _rows(dynamic list) =>
    list is List ? list.whereType<Map<String, dynamic>>().toList() : [];
DateTime? _due(Map<String, dynamic> rfp) =>
    DateTime.tryParse(rfp['due']?.toString() ?? '');
DateTime _kstDay(DateTime date) {
  final local = date.toUtc().add(const Duration(hours: 9));
  return DateTime.utc(local.year, local.month, local.day);
}

String _date(DateTime d) => '${d.month}월 ${d.day}일';
String _deadline(DateTime? due) {
  if (due == null) return '마감일 미정';
  final delta = _kstDay(due).difference(_kstDay(DateTime.now())).inDays;
  return delta < 0
      ? '접수 마감'
      : delta == 0
      ? '오늘 마감'
      : 'D-$delta';
}

const _status = {
  'draft': '작성 중',
  'open': '접수 중',
  'expired': '접수 마감',
  'review': '심사 중',
  'closed': '선정 종료',
  'submitted': '제출 완료',
  'revision_requested': '보완 요청',
};

class WorkHome extends StatelessWidget {
  const WorkHome({required this.workspace, required this.navigate, super.key});
  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final rfps = _rows(workspace.data['rfps']);
    final folder = _rows(workspace.data['bidFolder']);
    final alerts = _rows(workspace.data['bidAlerts']);
    final directory = workspace.data['directory'] as Map? ?? {};
    final favs = directory['favoriteIds'] as List? ?? [];
    final open = rfps.where((r) => r['effectiveStatus'] == 'open').toList()
      ..sort((a, b) => (a['due'] as String).compareTo(b['due'] as String));
    final reviews = rfps
        .where((r) => r['effectiveStatus'] == 'review')
        .toList();
    final candidate =
        open.firstOrNull ??
        reviews.firstOrNull ??
        (buyer ? rfps.where((r) => r['status'] == 'draft').firstOrNull : null);
    final kst = _kstDay(DateTime.now());
    final label = buyer ? '발주 현황' : '입찰 현황';
    final primaryAction = candidate == null
        ? buyer
              ? '발주 작성하기'
              : '입찰공고 보기'
        : buyer
        ? (candidate['status'] == 'review' ? '제안서 심사하기' : '발주 상세 보기')
        : '제출 서류 확인';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                '업무 홈',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(_date(kst), style: const TextStyle(color: _muted)),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          decoration: BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width >= 700 ? 32 : 22,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (candidate != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        _status[candidate['effectiveStatus']] ?? '진행 중',
                        style: const TextStyle(color: Colors.white),
                      ),
                      if (candidate['status'] == 'open')
                        Text(
                          _deadline(_due(candidate)),
                          style: const TextStyle(
                            color: Color(0xffffd389),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                ),
              Text(
                candidate?['title']?.toString() ??
                    (buyer ? '첫 제안요청서를 작성하세요' : '참여할 입찰을 찾아보세요'),
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  height: 1.4,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                candidate == null
                    ? (buyer
                          ? '운영 범위와 심사 기준을 정하고 여러 기업의 제안을 받으세요.'
                          : '공개 공고와 우리 회사가 초대받은 입찰을 확인하세요.')
                    : buyer
                    ? '초대 ${(candidate['invited'] as List? ?? []).length}곳 · 제안 제출 ${candidate['submittedCount'] ?? 0}곳'
                    : '${candidate['buyerName']} · ${_due(candidate) == null ? '마감일 미정' : '${_date(_kstDay(_due(candidate)!))} 마감'}',
                style: const TextStyle(color: Color(0xffe0e7ed), height: 1.55),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _navy,
                ),
                onPressed: () => navigate(
                  candidate == null ? 'bids' : 'bidOpen:${candidate['id']}',
                ),
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: Text(primaryAction),
              ),
            ],
          ),
        ),
        const SizedBox(height: 30),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, box) {
            final counts = <(String, int, String)>[
              ('접수 중', open.length, 'bids'),
              if (buyer)
                ('심사 중', reviews.length, 'review')
              else
                ('제출 기록', folder.length, 'review'),
              if (buyer)
                ('찜한 기업', favs.length, 'directory')
              else
                ('입찰 알림', alerts.length, 'bids'),
            ];
            return Wrap(
              runSpacing: 8,
              children: [
                for (final item in counts)
                  SizedBox(
                    width: box.maxWidth / (box.maxWidth < 255 ? 1 : 3),
                    child: InkWell(
                      onTap: () => navigate(item.$3),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.$1,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${item.$2}',
                              style: const TextStyle(
                                color: _navy,
                                fontWeight: FontWeight.bold,
                                fontSize: 27,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 20),
        Text(
          buyer ? '최근 발주' : '입찰 마감 일정',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (rfps.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              buyer ? '작성한 발주가 없습니다.' : '현재 확인할 수 있는 입찰공고가 없습니다.',
              style: const TextStyle(color: _muted),
            ),
          ),
        for (final r in (buyer ? rfps : open).take(4))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r['title'].toString()),
            subtitle: Text(
              '${_status[r['effectiveStatus']] ?? '진행 중'} · ${_deadline(_due(r))}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => navigate('bidOpen:${r['id']}'),
          ),
        if (!buyer && rfps.isNotEmpty && open.isEmpty)
          const Text('접수 중인 입찰이 없습니다.'),
        const SizedBox(height: 22),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => navigate('directory'),
            icon: const Icon(Icons.storefront_outlined),
            label: Text(buyer ? '무료 운영기업 홍보관 열기' : '우리 회사 홍보 관리'),
          ),
        ),
      ],
    );
  }
}
