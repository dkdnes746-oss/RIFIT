const initialFields = {
  '물류 운영': ['물류센터 운영', '물류센터 운영대행', '입출고 관리', '피킹·패킹', '재고관리', '반품 분류',
    '물류 운영', '풀필먼트', '피킹·포장', '출고 지원'],
  '제조 운영': ['생산라인 운영', '생산 보조', '공정 운영', '제품 조립', '제품 검사·포장'],
  '유통 운영': ['매장 운영', '판매지원', '상품 진열', '매장 재고관리', '판촉 운영'],
  '컨택센터': ['컨택센터', '콜센터', '고객센터 운영', '상담센터', '전화상담', '민원상담'],
  '시설관리': ['시설관리', '시설 운영', '건물관리', '미화', '청소용역', '경비', '주차관리'],
  '의료 지원': ['병원 운영 지원', '원무 지원', '접수·수납', '환자이송', '병동 지원', '병원 안내', '의료 운영지원'],
};

export const bidFields = Object.keys(initialFields);
export const contractTypes = ['도급', '근로자파견', '확인 필요'];
export const defaultNoticeTerms = ['파견', '업무위탁', '운영대행', '아웃소싱', '인력 운영', '현장 지원', '도급'];

export const normalizeBidText = (value) => String(value ?? '').normalize('NFKC')
  .toLowerCase().replace(/[\s·ㆍ・‧∙⋅]/g, '');

function terms(values, fallback) {
  if (!Array.isArray(values)) return fallback;
  const selected = [...new Set(values.filter((value) => typeof value === 'string')
    .map((value) => value.trim()).filter((value) => value.length >= 2 && value.length <= 40))].slice(0, 30);
  return selected.length ? selected : fallback;
}

export function noticeTerms(config) {
  return terms(config?.keywords, defaultNoticeTerms);
}

export function bidClassificationSettings(config) {
  return {
    keywords: noticeTerms(config),
    fields: Object.fromEntries(bidFields.map((field) =>
      [field, terms(config?.fieldKeywords?.[field], initialFields[field])])),
  };
}

const defaults = bidClassificationSettings();
const generalOnly = new Set(defaultNoticeTerms.map(normalizeBidText).concat(['용역', '인력', '운영', '지원']));
const excluded = /해외파견연수|공무국외출장|파견교원|포장재(?:구매|납품)|(?:장비|물품|자재|소모품)구매|위탁교육|교육생모집/;
const sectorContext = {
  경비: /(?:보안|시설|건물|청사|출입)경비|경비(?:용역|원|업무|운영|업체|실|인력|대원)/,
  미화: /(?:청소|청사|건물|시설|환경)미화|미화(?:용역|원|업무|운영|인력)/,
};
const dispatchTerm = /근로자파견|인력파견|파견근로자|파견사업(?:의)?허가|(?:원무|병동|환자이송)(?:업무|운영|지원)*파견(?:용역|업무|$)/g;
const licenseCode = /(?:^|[^0-9])1172(?![0-9])/;
const statedLicenseCode = /(?:업종(?:분류)?코드|면허(?:제한)?코드|허용업종)[:(\[]*1172(?![0-9])/g;

function dispatchEvidence(value) {
  return String(value ?? '').split(/[\r\n。;]|\.(?=\s|$)/).some((sentence) => {
    const key = normalizeBidText(sentence);
    return [...key.matchAll(dispatchTerm), ...key.matchAll(statedLicenseCode)].some((match) => {
      const following = key.slice(match.index + match[0].length, match.index + match[0].length + 25);
      return !/^(?:은|는|을|를|이|가|의|에|을통한|사업|근로|사용|업체|참여|허용|신청)*?(?:불가|금지|제외|불인정|불필요|아님|할수없|하지않)/.test(following);
    });
  });
}

export function classifyBid({ title = '', subject = '', qualification = '', body = '', licenses = [], industryCode } = {},
  settings = defaults) {
  const name = normalizeBidText(title);
  if (excluded.test(name)) return { fields: [], staffing: false, included: false, excluded: true };
  const licenseText = licenses.join('\n');
  const sourceText = [title, subject, qualification, body, licenseText].join('\n');
  const staffing = licenseCode.test(String(industryCode ?? '').normalize('NFKC')) ||
    licenses.some((entry) => licenseCode.test(entry.normalize('NFKC'))) || dispatchEvidence(sourceText);
  const evidence = [title, subject, qualification, body, licenseText].map(normalizeBidText);
  const fields = bidFields.filter((field) => settings.fields[field].some((keyword) => {
    const term = normalizeBidText(keyword);
    const context = sectorContext[term];
    if (context) return evidence.some((line) => line === term || context.test(line));
    // A store inventory contract establishes a retail field. Inventory alone is ambiguous there.
    if (term === '재고관리' && evidence.some((line) => line.includes('매장재고관리')) &&
        !evidence.some((line) => /물류|입출고|창고|풀필먼트/.test(line))) return false;
    return !generalOnly.has(term) && evidence.some((line) => line.includes(term));
  }));
  const candidate = settings.keywords.some((keyword) => {
    const term = normalizeBidText(keyword);
    return !['용역', '인력', '파견'].includes(term) && evidence.slice(0, 3).some((line) => line.includes(term));
  });
  return { fields, staffing, included: fields.length > 0 || staffing || candidate, excluded: false };
}
