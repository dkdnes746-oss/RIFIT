export const lawGuide = {
  'labor-standards': {
    name: '근로기준법',
    clauses: [
      ['제50조', '근로시간', '근무표를 짤 때 휴게시간을 제외한 법정근로시간과 대기시간의 처리 기준을 확인하세요.'],
      ['제53조', '연장 근로의 제한', '연장근로에 필요한 합의와 한도, 현장에 해당하는 예외를 확인하세요.'],
      ['제54조', '휴게', '근무 중 휴게 부여 기준과 4시간 근로자가 휴게를 쓰지 않겠다고 명시적으로 요청하는 경우의 예외를 확인하세요.'],
      ['제60조', '연차 유급휴가', '출근율·근속기간에 따른 연차 부여 기준을 확인하세요. 시간 단위 연차 개정의 시행일은 아래에서 따로 확인할 수 있습니다.'],
    ],
  },
  'occupational-safety': {
    name: '산업안전보건법',
    clauses: [
      ['제29조', '근로자에 대한 안전보건교육', '정기교육, 채용·작업 변경 시 교육, 유해·위험 작업의 추가 교육 요건을 확인하세요.'],
      ['제63조', '도급인의 안전조치 및 보건조치', '수급인 근로자가 도급인의 사업장에서 일할 때 도급인이 부담하는 안전·보건조치의 범위를 확인하세요.'],
      ['제64조', '도급에 따른 산업재해 예방조치', '협의체, 작업장 점검, 수급인의 교육 지원·확인 중 현장에 적용되는 항목을 점검하세요.'],
    ],
  },
  'labor-relations': {
    name: '노동조합 및 노동관계조정법',
    clauses: [
      ['제29조', '교섭 및 체결권한', '교섭과 단체협약 체결에 참여하는 대표의 권한과 위임 범위를 확인하세요.'],
      ['제31조', '단체협약의 작성', '협약 서면 작성과 서명·날인, 신고 절차를 확인하세요.'],
      ['제81조', '부당노동행위', '노동조합 활동을 이유로 한 불이익이나 정당한 이유 없는 교섭 거부에 해당할 수 있는지 확인하세요.'],
    ],
  },
  'temporary-agency': {
    name: '파견근로자 보호 등에 관한 법률',
    clauses: [
      ['제5조', '근로자파견 대상 업무', '계약 명칭과 함께 실제 업무가 파견 허용 범위에 해당하는지 확인하세요.'],
      ['제6조', '파견기간', '계약 전 업무별 파견기간과 연장 조건, 예외를 확인하세요.'],
      ['제34조', '근로기준법의 적용에 관한 특례', '근로시간·휴게 등 근로기준법상 의무를 파견사업주와 사용사업주 중 누가 부담하는지 확인하세요.'],
      ['제35조', '산업안전보건법의 적용에 관한 특례', '파견 현장에서 두 사업주에게 적용되는 안전보건 조항을 확인하세요.'],
    ],
  },
};

export function currentClauseUrl(name, label) {
  return `https://www.law.go.kr/법령/${encodeURIComponent(name)}/${encodeURIComponent(label)}`;
}

const laborStandards21784 = {
  제54조: '4시간 근로자가 휴게를 사용하지 않겠다고 명시적으로 요청한 경우의 예외를 신설합니다.',
  제60조: '일정 범위에서 시간 단위 연차의 청구·부여를 허용하고, 청구나 사용을 이유로 한 불리한 처우를 금지합니다.',
};

export function amendmentNote(law, clause) {
  if (law.lawId === '001872' && law.number === '21784' && law.promulgatedOn === '2026-06-09') {
    return laborStandards21784[clause.label] || '';
  }
  return '';
}

export function comparisonUrl(law) {
  if (!/^\d{1,12}$/.test(law.number) || !/^\d{4}-\d{2}-\d{2}$/.test(law.promulgatedOn)) return null;
  return `https://www.law.go.kr/법령/신구법비교/${encodeURIComponent(law.name)}/(${law.number},${law.promulgatedOn.replaceAll('-', '')})`;
}

export function amendmentUrl(law, fallback) {
  if (!/^\d{1,12}$/.test(law.version)) return fallback;
  return `https://www.law.go.kr/LSW/lsInfoP.do?lsiSeq=${law.version}&urlMode=lsEfInfoR&viewCls=lsRvsDocInfoR`;
}
