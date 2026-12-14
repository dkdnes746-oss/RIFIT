const day = 86_400_000;
const todayInKorea = Math.floor((Date.now() + 9 * 3_600_000) / day) * day;
const sampleDate = offset => new Date(todayInKorea + offset * day).toISOString().slice(0, 10);

export const categories = ['시설관리', '경비·미화', '컨택센터', '물류 운영', '의료 운영지원'];
export const regions = ['전국', '서울', '경기', '인천', '부산', '충청'];
export const events = { new: '신규 공고', corrected: '공고 정정', soon: '마감 3일 전' };
export const cadences = { 'on-event': '공고 발생 시', daily: '매일 오전 9시 (한국시간)' };

const fixtures = [
  { id: 'REFIT-DEMO-001', title: '공공청사 시설관리 운영 용역', org: '가온청사관리단', category: '시설관리', region: '서울', deadline: 1, announced: -1, time: '10:00', budget: 648000000, round: '01', revised: 0,
    scope: '청사 내 기계·전기 설비 점검, 상주 인력 배치 및 운영일지 관리', eligibility: '서울 소재 사업자, 건물시설관리용역 등록 업체', change: '투찰 마감 시간을 09:00에서 10:00으로 변경했습니다.' },
  { id: 'REFIT-DEMO-002', title: '시민상담센터 상담 운영 위탁용역', org: '다온시 시민소통센터', category: '컨택센터', region: '전국', deadline: 3, announced: 0, time: '14:00', budget: 840000000,
    scope: '대표번호 상담, 온라인 문의 응대 및 월별 상담 품질 보고', eligibility: '고객상담 운영 인력 배치와 개인정보 처리 기준 충족' },
  { id: 'REFIT-DEMO-003', title: '공공 물류센터 입출고 운영 용역', org: '한빛물류지원원', category: '물류 운영', region: '경기', deadline: 6, announced: -1, time: '11:00', budget: 420000000,
    scope: '공공 비축물품 입출고, 재고관리, 교대 인력 운영', eligibility: '경기 소재 사업자, 물류 운영 인력 배치 계획 제출' },
  { id: 'REFIT-DEMO-004', title: '시립도서관 경비 및 미화 용역', org: '새봄시 도서관사업소', category: '경비·미화', region: '인천', deadline: 8, announced: -4, time: '17:00', budget: 312000000, round: '01', revised: -1,
    scope: '도서관 출입 관리, 순찰, 열람실과 공용 공간 정기 청소', eligibility: '인천 소재 사업자, 관련 경비·미화 업종 등록 필요', change: '과업 범위에 주말 열람실 청소가 추가되었습니다.' },
  { id: 'REFIT-DEMO-005', title: '공공의료원 외래 안내 운영 지원', org: '바다공공의료원', category: '의료 운영지원', region: '부산', deadline: 11, announced: -2, time: '10:00', budget: null,
    scope: '외래 접수 안내와 환자 이동 지원 인력 운영', eligibility: '부산 소재 사업자, 의료기관 안내 인력 운영 계획 제출' },
  { id: 'REFIT-DEMO-006', title: '체육시설 전기·기계 설비 운영 용역', org: '솔빛시설공단', category: '시설관리', region: '충청', deadline: 14, announced: -5, time: '15:00', budget: 590000000,
    scope: '공공 체육시설 설비 점검, 장애 대응 및 에너지 사용 기록', eligibility: '충청권 소재 사업자, 기계·전기 분야 자격 인력 배치' },
  { id: 'REFIT-DEMO-007', title: '생활민원 콜센터 운영 용역', org: '가람시 민원운영과', category: '컨택센터', region: '서울', deadline: -2, announced: -13, time: '12:00', budget: 275000000,
    scope: '생활민원 접수 및 유관 부서 연결, 민원 유형별 통계 작성', eligibility: '서울 소재 사업자, 컨택센터 운영 실적 제출' },
];

export const bids = fixtures.map(fixture => {
  const deadlineDate = `${sampleDate(fixture.deadline)}T${fixture.time}:00+09:00`;
  return { ...fixture, deadlineDate, postedDate: sampleDate(fixture.announced), closed: Date.parse(deadlineDate) < Date.now() };
});

export function matches(bid, criteria) {
  const haystack = `${bid.title} ${bid.org} ${bid.id} ${bid.category} ${bid.scope}`.toLocaleLowerCase('ko');
  const words = criteria.query.trim().toLocaleLowerCase('ko').split(/\s+/u);
  return words.every(word => haystack.includes(word)) &&
    (!criteria.category || criteria.category === bid.category) &&
    (!criteria.region || criteria.region === bid.region || bid.region === '전국');
}

export function byStatus(bid, status) {
  if (status === 'all') return true;
  if (bid.closed) return false;
  if (status === 'soon') return bid.deadline <= 3;
  if (status === 'corrected') return Boolean(bid.change);
  return true;
}

export function matchesEvent(bid, event) {
  if (bid.closed) return false;
  if (event === 'new') return bid.announced >= -2;
  if (event === 'corrected') return bid.revised >= -2;
  return byStatus(bid, 'soon');
}
