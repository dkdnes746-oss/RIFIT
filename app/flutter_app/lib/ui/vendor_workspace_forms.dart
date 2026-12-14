import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart' show newRfpId;
import '../data/models.dart';
import '../data/vendor_workspace.dart';
import 'vendor_workspace_files.dart';

Widget rfpSelect<T>(
  String label,
  T? value,
  List<T> values,
  String Function(T) display,
  ValueChanged<T?> change,
) => DropdownButtonFormField<T>(
  initialValue: value,
  isExpanded: true,
  decoration: InputDecoration(labelText: label),
  items: [
    for (final option in values)
      DropdownMenuItem(
        value: option,
        child: Text(display(option), overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: change,
);

Future<Json?> editRfpPlan(BuildContext context, RfpWorkspacePlan plan) async {
  final agency = TextEditingController(
    text: plan.data['agency'] as String? ?? '',
  );
  var deadline = plan.deadline;
  var phase = plan.phase;
  try {
    return await showDialog<Json>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, change) => _RfpDialog(
          '공고 정보와 제출 단계',
          children: [
            TextField(
              controller: agency,
              maxLength: 130,
              decoration: const InputDecoration(labelText: '발주처'),
            ),
            rfpSelect(
              '현재 제출 단계',
              phase,
              RfpPhase.values,
              (p) => p.label,
              (value) => change(() => phase = value ?? phase),
            ),
            RfpDateField(
              label: '다음 제출 기한',
              value: deadline,
              onChanged: (value) => change(() => deadline = value),
            ),
          ],
          save: () => Navigator.pop(dialog, {
            'agency': agency.text.trim(),
            'deadline': deadline?.toUtc().toIso8601String(),
            'phase': phase.name,
          }),
        ),
      ),
    );
  } finally {
    agency.dispose();
  }
}

Future<Json?> editRfpItem(
  BuildContext context,
  RfpWorkspacePlan plan, [
  RfpItem? item,
]) async {
  final title = TextEditingController(text: item?.title ?? '');
  final sourceRef = TextEditingController(
    text:
        item?.sourceRef ??
        (item?.requirement.page == null ? '' : '${item!.requirement.page}쪽'),
  );
  final assignee = TextEditingController(
    text: item?.assignee ?? plan.archive.assignee ?? '',
  );
  var phase = item?.phase ?? plan.phase;
  var obligation = item?.obligation ?? RfpObligation.required;
  var application = item?.application ?? RfpApplication.pending;
  var method = item?.method ?? RfpMethod.upload;
  var deadline = item?.deadline ?? plan.deadline;
  const noFile = '';
  final sources = plan.archive.files
      .where((file) => file.kind == FileKind.rfp)
      .toList(growable: false);
  var source = sources.any((file) => file.path == item?.sourcePath)
      ? item!.sourcePath!
      : sources.length == 1
      ? sources.single.path
      : noFile;
  try {
    return await showDialog<Json>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, change) => _RfpDialog(
          item == null ? '서류 항목 직접 추가' : '서류 항목 검토',
          save: title.text.trim().isEmpty
              ? null
              : () => Navigator.pop(dialog, {
                  'id': item?.id ?? newRfpId(),
                  'title': title.text.trim(),
                  'sourcePath': source,
                  'sourceRef': sourceRef.text.trim(),
                  'phase': phase.name,
                  'obligation': obligation.name,
                  'application': application.name,
                  'method': method.name,
                  'deadline': deadline?.toUtc().toIso8601String(),
                  'assignee': assignee.text.trim(),
                }),
          children: [
            if (item?.draft == true)
              if (item?.requirement.quote case final quote?)
                SelectableText('원문에서 추출한 초안 근거\n$quote'),
            TextField(
              controller: title,
              maxLength: 120,
              onChanged: (_) => change(() {}),
              decoration: const InputDecoration(labelText: '서류명'),
            ),
            rfpSelect(
              '원문 파일',
              source,
              [noFile, ...sources.map((file) => file.path)],
              (path) => path == noFile
                  ? '직접 확인한 원문'
                  : sources.firstWhere((file) => file.path == path).name,
              (value) => change(() => source = value ?? noFile),
            ),
            TextField(
              controller: sourceRef,
              maxLength: 180,
              decoration: const InputDecoration(
                labelText: '원문 페이지 또는 조항',
                hintText: '예: 공고문 3쪽, 참가 자격 제4항',
              ),
            ),
            rfpSelect(
              '필수 여부',
              obligation,
              RfpObligation.values,
              (v) => v.label,
              (value) => change(() => obligation = value ?? obligation),
            ),
            if (obligation == RfpObligation.conditional)
              rfpSelect(
                '조건부 서류 적용 여부',
                application,
                RfpApplication.values,
                (v) => v.label,
                (value) => change(() => application = value ?? application),
              ),
            rfpSelect(
              '제출 단계',
              phase,
              RfpPhase.values,
              (v) => v.label,
              (value) => change(() => phase = value ?? phase),
            ),
            RfpDateField(
              label: '제출 기한',
              value: deadline,
              onChanged: (value) => change(() => deadline = value),
            ),
            rfpSelect(
              '제출 방식',
              method,
              RfpMethod.values,
              (v) => v.label,
              (value) => change(() => method = value ?? method),
            ),
            TextField(
              controller: assignee,
              maxLength: 60,
              decoration: const InputDecoration(labelText: '담당자'),
            ),
          ],
        ),
      ),
    );
  } finally {
    title.dispose();
    sourceRef.dispose();
    assignee.dispose();
  }
}

Future<Json?> reviewRfpItem(BuildContext context, RfpItem item) async {
  final evidence = TextEditingController(text: item.evidence ?? '');
  final note = TextEditingController(text: item.note ?? '');
  var checked = item.status == RfpStatus.complete;
  var complete = item.status != RfpStatus.supplement;
  final physical = item.method != RfpMethod.upload;
  try {
    return await showDialog<Json>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, change) => _RfpDialog(
          '서류 확인',
          save:
              (complete
                  ? checked &&
                        (physical
                            ? evidence.text.trim().isNotEmpty
                            : item.attachment != null)
                  : note.text.trim().isNotEmpty)
              ? () => Navigator.pop(dialog, {
                  'id': item.id,
                  'checked': checked,
                  'complete': complete,
                  'evidence': evidence.text.trim(),
                  'note': note.text.trim(),
                })
              : null,
          children: [
            Text(item.title),
            rfpSelect(
              '확인 결과',
              complete,
              const [true, false],
              (value) => value ? '확인 완료' : '보완 필요',
              (value) => change(() {
                complete = value ?? true;
                checked = false;
              }),
            ),
            if (complete && physical)
              TextField(
                controller: evidence,
                maxLength: 400,
                onChanged: (_) => change(() {}),
                decoration: InputDecoration(
                  labelText: '확인 근거',
                  hintText: item.method == RfpMethod.electronic
                      ? '예: 전산 등록 내역 확인'
                      : '예: 인쇄본 및 USB 준비 상태 확인',
                ),
              ),
            if (complete)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: checked,
                onChanged: (value) => change(() => checked = value == true),
                title: Text(
                  physical
                      ? '표시된 방식과 원문 요구사항을 직접 확인했습니다.'
                      : '서식·유효기간·필수 기재사항을 확인했습니다.',
                ),
              ),
            if (!complete)
              TextField(
                controller: note,
                maxLength: 400,
                onChanged: (_) => change(() {}),
                decoration: const InputDecoration(labelText: '보완할 사항'),
              ),
          ],
        ),
      ),
    );
  } finally {
    evidence.dispose();
    note.dispose();
  }
}

Future<Json?> enterRfpSubmission(BuildContext context, Archive archive) async {
  final memo = TextEditingController();
  final files = <String>{};
  final receipts = <String>{};
  final eligible = archive.files
      .where((file) => file.kind != FileKind.rfp)
      .toList(growable: false);
  DateTime? submittedAt;
  String? channel;
  RfpSubmissionType? type;
  var checked = false;
  try {
    return await showDialog<Json>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, change) => _RfpDialog(
          '제출 기록 남기기',
          saveLabel: '제출 기록 저장',
          save:
              submittedAt != null &&
                  channel != null &&
                  type != null &&
                  files.isNotEmpty &&
                  checked &&
                  (memo.text.trim().isNotEmpty || receipts.isNotEmpty)
              ? () => Navigator.pop(dialog, {
                  'id': newRfpId(),
                  'at': submittedAt!.toUtc().toIso8601String(),
                  'channel': channel,
                  'submissionType': type!.name,
                  'checked': true,
                  'files': files.toList(),
                  'receipts': receipts.toList(),
                  'evidence': memo.text.trim(),
                })
              : null,
          children: [
            const Text('담당자 기록으로 저장합니다. 실제 제출을 마친 시각과 최종 제출본을 선택하세요.'),
            rfpSelect(
              '제출 유형',
              type,
              RfpSubmissionType.values,
              (value) => value.label,
              (value) => change(() => type = value),
            ),
            RfpDateField(
              label: '실제 제출일시',
              value: submittedAt,
              submission: true,
              onChanged: (value) => change(() => submittedAt = value),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => change(() => submittedAt = DateTime.now()),
                child: const Text('현재 시각 사용'),
              ),
            ),
            rfpSelect(
              '제출 경로',
              channel,
              rfpSubmissionChannels,
              (value) => value,
              (value) => change(() => channel = value),
            ),
            Text('최종 제출 파일', style: Theme.of(context).textTheme.titleMedium),
            if (eligible.isEmpty) const Text('먼저 업무함에 최종 제출 파일을 등록하세요.'),
            for (final file in eligible.where(
              (file) => !receipts.contains(file.path),
            ))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: files.contains(file.path),
                onChanged: (value) => change(() {
                  value == true
                      ? files.add(file.path)
                      : files.remove(file.path);
                  checked = false;
                }),
                title: Text(file.name),
              ),
            const Divider(),
            Text(
              '접수증 또는 제출 확인 자료',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final file in eligible.where(
              (file) => !files.contains(file.path),
            ))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: receipts.contains(file.path),
                onChanged: (value) => change(() {
                  value == true
                      ? receipts.add(file.path)
                      : receipts.remove(file.path);
                }),
                title: Text(file.name),
              ),
            TextField(
              controller: memo,
              maxLength: 400,
              onChanged: (_) => change(() {}),
              decoration: const InputDecoration(
                labelText: '제출 확인 자료 메모',
                hintText: '접수 번호, 제출 확인 메일 등',
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: checked,
              onChanged: (value) => change(() => checked = value == true),
              title: const Text('선택한 파일이 실제로 제출한 최종본과 같습니다.'),
            ),
          ],
        ),
      ),
    );
  } finally {
    memo.dispose();
  }
}

class _RfpDialog extends StatelessWidget {
  const _RfpDialog(
    this.title, {
    required this.children,
    required this.save,
    this.saveLabel = '저장',
  });
  final String title;
  final List<Widget> children;
  final VoidCallback? save;
  final String saveLabel;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(title),
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    content: SizedBox(
      width: 460,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: child),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(onPressed: save, child: Text(saveLabel)),
    ],
  );
}
