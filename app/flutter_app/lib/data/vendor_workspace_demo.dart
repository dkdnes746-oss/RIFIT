import 'models.dart';
import 'vendor_workspace.dart';

Archive changeDemoWorkflow(Archive archive, String action, Json input) {
  final plan = RfpWorkspacePlan(archive);
  final items = [...archive.requirements];
  final data = {...archive.workflow};
  Archive result() => archive.withPlanning(plan: data, requirements: items);
  final at = items.indexWhere((item) => item.id == input['id']);
  final item = at < 0 ? null : RfpItem(items[at]);
  ArchiveFile? file(Object? path) =>
      archive.files.where((file) => file.path == path).firstOrNull;
  void state(RfpItem entry, Json changes) {
    items[at] = workspaceRequirement(
      entry.id,
      entry.title,
      {...entry.details, ...changes},
      page: entry.requirement.page,
      quote: entry.requirement.quote,
    );
  }

  void require(bool valid, String message) {
    if (!valid) throw WorkspaceException(message);
  }

  switch (action) {
    case 'settings':
      if (data['phase'] != input['phase']) data['confirmed'] = false;
      return archive.withPlanning(plan: {...data, ...input});
    case 'finalize':
      require(plan.canFinalize, '초안·조건부 항목·읽지 못한 원문을 먼저 확인하세요.');
      data['confirmed'] = true;
      return result();
    case 'ackSource':
      require(file(input['path'])?.readingIssue != null, '확인할 원문이 없습니다.');
      data['reviewedSources'] = {
        ...(data['reviewedSources'] as List? ?? const []),
        input['path'],
      }.toList();
      return result();
    case 'flagSource':
      data['confirmed'] = false;
      data['sourceExceptions'] = [
        ...plan.sourceExceptions.where((row) => row['id'] != input['id']),
        {...input, 'reviewed': false},
      ];
      return result();
    case 'reviewException':
      data['sourceExceptions'] = [
        for (final row in plan.sourceExceptions)
          if (row['id'] == input['id']) {...row, 'reviewed': true} else row,
      ];
      return result();
    case 'correction':
      data['correction'] = input['note'];
      data['confirmed'] = false;
      for (var index = 0; index < items.length; index++) {
        final entry = RfpItem(items[index]);
        if (!entry.draft &&
            entry.phase == plan.phase &&
            entry.status == RfpStatus.complete) {
          items[index] = workspaceRequirement(
            entry.id,
            entry.title,
            {...entry.details, 'state': 'recheck'},
            page: entry.requirement.page,
            quote: entry.requirement.quote,
          );
        }
      }
      return result();
    case 'sync':
      return archive;
    case 'disposition':
      data['disposition'] = input['disposition'];
      return result();
    case 'item':
      final title = input['title'] as String;
      require(title.trim().isNotEmpty, '서류 이름을 확인하세요.');
      final next = workspaceRequirement(
        input['id'] as String,
        title,
        {
          ...?item?.details,
          ...input,
          'draft': false,
          'state': item?.status == RfpStatus.complete
              ? 'recheck'
              : item?.status.name ?? 'missing',
          if (input['method'] != 'upload') 'attachment': null,
        },
        page: item?.requirement.page,
        quote: item?.requirement.quote,
      );
      if (at < 0) {
        items.add(next);
      } else {
        items[at] = next;
      }
      data['confirmed'] = false;
      return result();
    case 'dismissDraft':
      if (item?.draft == true) items.removeAt(at);
      return result();
    case 'attach':
      require(
        item != null &&
            !item.draft &&
            item.method == RfpMethod.upload &&
            file(input['path']) != null,
        '파일 첨부 방식의 확인된 서류만 첨부할 수 있습니다.',
      );
      if (item!.attachment != input['path']) {
        state(item, {
          'state': 'registered',
          'attachment': input['path'],
          'note': null,
          'evidence': null,
        });
      }
      return result();
    case 'review':
      require(item != null && !item.draft, '초안을 검토한 뒤 서류를 확인하세요.');
      final complete = input['complete'] == true;
      final evidence = input['evidence'] as String? ?? '';
      final note = input['note'] as String? ?? '';
      require(
        complete
            ? input['checked'] == true &&
                  (item!.method == RfpMethod.upload
                      ? file(item.attachment) != null
                      : evidence.trim().isNotEmpty)
            : note.trim().isNotEmpty,
        complete ? '파일 또는 확인 근거와 검토 항목이 필요합니다.' : '보완할 사항을 입력하세요.',
      );
      state(item!, {
        'state': complete ? 'complete' : 'supplement',
        'evidence': evidence,
        'note': note,
      });
      return result();
    case 'submit':
      final at = rfpTime(input['at']);
      final channel = input['channel'] as String;
      final type = input['submissionType'];
      final note = input['evidence'] as String? ?? '';
      final finalFiles = (input['files'] as List)
          .map(file)
          .whereType<ArchiveFile>()
          .toList();
      final receipts = (input['receipts'] as List)
          .map(file)
          .whereType<ArchiveFile>()
          .toList();
      final versions = archive.submissionVersions;
      if (versions.any((row) => row['id'] == input['id'])) return archive;
      require(
        input['checked'] == true &&
            at != null &&
            !at.isAfter(DateTime.now().add(const Duration(minutes: 2))) &&
            rfpSubmissionChannels.contains(channel) &&
            (type == null ||
                RfpSubmissionType.values.any(
                  (option) => option.name == type,
                )) &&
            finalFiles.isNotEmpty &&
            (receipts.isNotEmpty || note.isNotEmpty),
        '실제 제출일시, 제출 방법, 최종 파일과 확인 자료가 필요합니다.',
      );
      return archive.withPlanning(
        firstSubmission: at,
        plan: {...data, 'disposition': 'active'},
        versions: [
          ...versions,
          {
            'id': input['id'],
            'version': versions.length + 1,
            'at': at!.toUtc().toIso8601String(),
            'channel': channel,
            'submissionType': ?type,
            'evidence': note,
            'files': finalFiles.map((file) => file.toJson()).toList(),
            'receipts': receipts.map((file) => file.toJson()).toList(),
          },
        ],
      );
    default:
      throw const WorkspaceException('Workspace 작업을 확인하세요.');
  }
}

Map<String, Archive> vendorWorkspaceSamples() {
  final now = DateTime.now().toUtc();
  final deadline = DateTime.utc(now.year, now.month, now.day + 6, 7);
  Archive fixture(
    String id,
    String title,
    String agency,
    List<Requirement> items,
    List<ArchiveFile> files,
  ) => Archive(
    id: id,
    title: title,
    requirements: items,
    files: files,
    workflow: {
      'agency': agency,
      'deadline': deadline.toIso8601String(),
      'phase': 'initial',
      'confirmed': true,
    },
  );
  ArchiveFile file(String id, String name, [FileKind kind = FileKind.other]) =>
      ArchiveFile(
        path: 'vws-sample-$id',
        name: name,
        kind: kind,
        uploadedAt: now,
      );
  Archive submittedSample(
    String id,
    String title,
    String agency,
    DateTime at, {
    DateTime? priceAt,
    bool legacy = false,
  }) {
    final proposal = file('$id-proposal', '$title 제안서.pdf', FileKind.proposal);
    final receipt = file('$id-receipt', '제안서 접수증.pdf');
    final price = file('$id-price', '가격입찰서.pdf', FileKind.quote);
    final priceReceipt = file('$id-price-receipt', '가격입찰 접수증.pdf');
    final prepared = changeDemoWorkflow(
      Archive(
        id: id,
        title: title,
        requirements: const [],
        files: [
          proposal,
          receipt,
          if (priceAt != null) ...[price, priceReceipt],
        ],
        workflow: {'agency': agency},
      ),
      'submit',
      {
        'id': '$id-v1',
        'at': at.toIso8601String(),
        'channel': '나라장터',
        if (!legacy) 'submissionType': 'proposal',
        'checked': true,
        'files': [proposal.path],
        'receipts': [receipt.path],
      },
    );
    if (priceAt == null) return prepared;
    return changeDemoWorkflow(prepared, 'submit', {
      'id': '$id-v2',
      'at': priceAt.toIso8601String(),
      'channel': '나라장터',
      'submissionType': 'price',
      'checked': true,
      'files': [price.path],
      'receipts': [priceReceipt.path],
    });
  }

  Requirement item(
    String id,
    String name,
    String filePath,
    String loc, {
    String method = 'upload',
    String phase = 'initial',
    String state = 'missing',
    String? attachment,
    String? evidence,
    String? note,
    String obligation = 'required',
  }) => workspaceRequirement(id, name, {
    'phase': phase,
    'obligation': obligation,
    'application': 'applies',
    'method': method,
    'state': state,
    'sourcePath': filePath,
    'sourceRef': loc,
    'assignee': '예시 운영 담당',
    'deadline': deadline.toIso8601String(),
    'attachment': attachment,
    'evidence': evidence,
    'note': note,
  });
  final a = file('a-source', '시설관리 공고문.pdf', FileKind.rfp);
  final aProposal = file('a-proposal', '시설관리 운영제안서.pdf', FileKind.proposal);
  final b = file('b-source', '병원 인력파견 공고문.pdf', FileKind.rfp);
  final bReport = file('b-report', '실적증명서_병상수미기재.pdf');
  final c = file('c-source', '물류 운영 RFP.pdf', FileKind.rfp);
  final cFiles = [
    file('c-application', '입찰참가신청서.pdf'),
    file('c-business', '사업자등록증.pdf'),
    file('c-experience', '물류 운영 실적증명서.pdf'),
    file('c-proposal', '물류 운영 제안서.pdf', FileKind.proposal),
    file('c-price-v1', '가격제안서_V1.pdf', FileKind.quote),
    file('c-price-v2', '가격제안서_V2.pdf', FileKind.quote),
    file('c-receipt', '접수증.pdf'),
  ];
  return {
    'sample-history-logistics': submittedSample(
      'sample-history-logistics',
      '물류 거점 운영 용역',
      '예시 물류사업단',
      DateTime.utc(2025, 11, 30, 15),
      priceAt: DateTime.utc(2026, 1, 2, 2),
    ),
    'sample-history-facilities': submittedSample(
      'sample-history-facilities',
      '시설 통합관리 용역',
      '예시 시설서비스원',
      DateTime.utc(2025, 11, 18, 4),
    ),
    'sample-history-healthcare': submittedSample(
      'sample-history-healthcare',
      '의료 지원 인력 운영',
      '예시 의료지원단',
      DateTime.utc(2024, 12, 12, 2),
      legacy: true,
    ),
    'sample-case-a': fixture(
      'sample-case-a',
      '시설관리용역',
      '예시 시설운영단',
      [
        item(
          'a-electronic',
          '입찰참가자격 확인',
          a.path,
          '참가 자격 3항',
          method: 'electronic',
          state: 'complete',
          evidence: '예시 전산 등록 정보 확인',
        ),
        item(
          'a-proposal',
          aProposal.name,
          a.path,
          '제출서류 1항',
          state: 'complete',
          attachment: aProposal.path,
        ),
        item('a-price', '가격제안서', a.path, '제출서류 2항'),
        item(
          'a-qual',
          '적격심사 자기평가표',
          a.path,
          '개찰 후 적격심사 2항',
          phase: 'qualification',
        ),
      ],
      [a, aProposal],
    ),
    'sample-case-b': fixture(
      'sample-case-b',
      '병원 인력파견',
      '예시 의료원',
      [
        item(
          'b-evidence',
          '병원 운영 실적증명서',
          b.path,
          '실적 기준 4항',
          state: 'supplement',
          attachment: bReport.path,
          note: '병상 수가 누락됐습니다. 병상 수가 기재된 증명서가 필요합니다.',
        ),
        item('b-print', '제안서 인쇄본', b.path, '방문 제출 1항', method: 'onsite'),
        item('b-usb', '제안서 수록 USB', b.path, '방문 제출 2항', method: 'onsite'),
      ],
      [b, bReport],
    ),
    'sample-case-c': fixture(
      'sample-case-c',
      '물류센터 운영 지원',
      '예시 물류지원기관',
      [
        for (var index = 0; index < 4; index++)
          item(
            'c-item-$index',
            cFiles[index].name.replaceAll('.pdf', ''),
            c.path,
            '제출서류 ${index + 1}항',
            state: 'complete',
            attachment: cFiles[index].path,
          ),
        item(
          'c-price',
          '가격제안서 및 산출내역서',
          c.path,
          '제출서류 5항',
          state: 'registered',
          attachment: cFiles[4].path,
        ),
      ],
      [c, ...cFiles],
    ),
  };
}
