import 'package:material_ui/material_ui.dart';

enum Role {
  buyer('BPO 사용기업', '기업요약'),
  vendor('BPO 운영기업', '입찰 업무함');

  const Role(this.label, this.previewLabel);
  final String label;
  final String previewLabel;
}

enum Sector {
  logistics('물류', Icons.local_shipping_outlined),
  manufacturing('제조', Icons.precision_manufacturing_outlined),
  retail('유통', Icons.storefront_outlined),
  contact('컨택센터', Icons.headset_mic_outlined),
  facilities('시설관리', Icons.domain_outlined),
  healthcare('의료 운영지원', Icons.medical_services_outlined);

  const Sector(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum Contract {
  outsourcing('도급'),
  dispatch('근로자파견');

  const Contract(this.label);
  final String label;
}

T? findOption<T extends Enum>(List<T> options, String? name) {
  for (final option in options) {
    if (option.name == name) return option;
  }
  return null;
}

String sampleLocation(Role role, {Sector? sector, Contract? contract}) => Uri(
  path: '/sample',
  queryParameters: {
    'role': role.name,
    if (sector != null) 'sector': sector.name,
    if (contract != null) 'contract': contract.name,
  },
).toString();

enum DocumentStatus {
  ready('준비 완료'),
  review('검토 중'),
  needed('준비 필요');

  const DocumentStatus(this.label);
  final String label;
}

class SampleDocument {
  const SampleDocument(this.title, this.status);
  final String title;
  final DocumentStatus status;
}

class BidSample {
  const BidSample({
    required this.title,
    required this.sector,
    required this.contract,
    required this.deadline,
    required this.scope,
    required this.proposal,
    this.quoteStatus = DocumentStatus.needed,
  });

  final String title;
  final Sector sector;
  final Contract contract;
  final String deadline;
  final String scope;
  final String proposal;
  final DocumentStatus quoteStatus;

  List<SampleDocument> get documents => [
    const SampleDocument('사업자등록증', DocumentStatus.ready),
    SampleDocument(proposal, DocumentStatus.review),
    SampleDocument('가격 제안서', quoteStatus),
  ];
}

const bids = [
  BidSample(
    title: '동남 물류센터 운영 용역',
    sector: Sector.logistics,
    contract: Contract.outsourcing,
    deadline: '2026.12.18 18:00',
    scope: '입출고, 피킹, 재고 실사 및 일일 운영 보고',
    proposal: '물류 운영 제안서',
  ),
  BidSample(
    title: '생산라인 검사·포장 운영',
    sector: Sector.manufacturing,
    contract: Contract.outsourcing,
    deadline: '2026.12.21 15:00',
    scope: '제품 검사, 포장 및 작업 품질 관리',
    proposal: '생산라인 운영 제안서',
  ),
  BidSample(
    title: '유통 매장 운영 인력 지원',
    sector: Sector.retail,
    contract: Contract.dispatch,
    deadline: '2026.12.22 17:00',
    scope: '매장 안내, 상품 진열 및 재고 파악 지원',
    proposal: '매장 인력 운영 제안서',
  ),
  BidSample(
    title: '고객 문의 상담센터 운영',
    sector: Sector.contact,
    contract: Contract.outsourcing,
    deadline: '2026.12.23 14:00',
    scope: '인바운드 상담, 문의 분류 및 주간 상담 품질 보고',
    proposal: '상담센터 운영 제안서',
    quoteStatus: DocumentStatus.ready,
  ),
  BidSample(
    title: '업무시설 운영 지원 용역',
    sector: Sector.facilities,
    contract: Contract.outsourcing,
    deadline: '2026.12.24 16:00',
    scope: '시설 순회 점검과 현장 요청 접수·기록',
    proposal: '시설 운영 제안서',
  ),
  BidSample(
    title: '의료기관 접수·안내 지원',
    sector: Sector.healthcare,
    contract: Contract.dispatch,
    deadline: '2026.12.28 18:00',
    scope: '접수 창구와 방문객 안내 등 행정 업무 지원',
    proposal: '접수·안내 인력 제안서',
  ),
];
