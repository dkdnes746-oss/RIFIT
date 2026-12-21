import { mountOnboardingSamples } from './onboarding-samples.js?v=9';
import { mountWorkflowZoom } from './onboarding-workflow-zoom.js?v=journey-card-lanes';

const pages = {
  rfp: ['RFP등록', '/rfp/register'],
  showroom: ['BPO 기업 홍보관', '/work/buyer/showroom'],
  companies: ['기업정보 대시보드', '/work/buyer/companies'],
  compare: ['업체 비교 · 직접선택', '/work/buyer/compare'],
  review: ['계약·후기', '/work/buyer/buyerReviews'],
  bids: ['입찰 공고', '/work/vendor/bids'],
  prepare: ['Workspace · RFP 진행 현황', '/archive/new'],
  workspace: ['Workspace · RFP 진행 현황', '/work/vendor/inbox'],
  history: ['입찰 이력', '/work/vendor/history'],
};

const rfp = {
  stage: 'RFP 등록', page: 'rfp',
  task: '필요한 운영 범위와 입찰 조건을 정리해 제안요청서를 등록해요.',
  summary: '업무 조건을 담아 RFP를 등록해요.',
  keywords: ['업무 범위', '입찰 조건', 'RFP 첨부'],
  note: '체험판에서는 제안요청서가 비공개 문서로 등록돼요.',
  summaryNote: '체험판에서는 비공개로 등록돼요.',
};
const shortlist = {
  stage: '관심기업 찜', page: 'showroom',
  task: '업무 분야와 서비스 키워드로 운영사를 찾고 후보를 저장해요.',
  summary: '분야별 운영사를 찾아 찜해요.',
  keywords: ['업무 분야', '서비스 키워드', '기업 찜'],
};
const review = {
  stage: '후기 작성', page: 'review',
  task: '계약을 마친 운영사에 별점과 후기를 남겨요.',
  summary: '계약한 운영사에 별점과 후기를 남겨요.',
  keywords: ['계약 완료', '별점', '후기 작성'],
  note: '샘플 계약으로 후기 작성을 체험할 수 있어요.',
  summaryNote: '샘플 계약으로 체험할 수 있어요.',
};
const vendorBids = {
  stage: '입찰공고 찾기·찜', page: 'bids',
  task: '우리 업무 분야에 맞는 공고에서 조건과 마감일을 확인하고 찜해요.',
  summary: '맞는 공고의 마감일을 확인하고 찜해요.',
  keywords: ['공고 검색', '마감일', '공고 찜'],
  note: '민간기업 공고 열람은 구독 대상이에요.',
  summaryNote: '민간기업 공고 열람에는 구독이 필요해요.',
};
const vendorPreparation = {
  stage: '입찰 준비 만들기', page: 'prepare',
  task: '찜한 공고를 불러오거나 공고 정보를 직접 입력해 준비 업무함을 만들어요.',
  summary: '찜한 공고를 불러와 준비 업무함을 만들어요.',
  summaryTitle: 'Workspace',
  keywords: ['새 입찰 준비', '찜한 공고 불러오기', '구비서류'],
};
const vendorFiles = {
  stage: '제출서류 준비', page: 'workspace',
  task: '업무함을 열어 구비서류를 확인하고 준비한 파일을 첨부해요.',
  summary: '구비서류를 점검하고 파일을 올려요.',
  summaryTitle: 'Workspace',
  summaryTags: ['업무함 열기', '파일 첨부'],
  keywords: ['업무함 열기', '서류 확인', '파일 첨부'],
};
const vendorRecord = {
  stage: '제출 기록 남기기', page: 'workspace',
  task: '공고에서 안내한 방법으로 제안서를 제출한 뒤, 실제 제출 내역을 업무함에 기록해요.',
  summary: '제안서와 접수증을 보관해요.',
  summaryTitle: 'Workspace',
  keywords: ['제출 일시', '최종 제안서', '접수증'],
};
const vendorHistory = {
  stage: '입찰 이력 확인', page: 'history',
  task: '공고명으로 지난 입찰을 찾아 제출 기록과 보관한 파일을 다시 열어요.',
  summary: '지난 입찰과 제출 파일을 다시 찾아봐요.',
  keywords: ['공고명 검색', '제출 기록', '지난 파일'],
};

const flows = {
  buyer: {
    open: [
      rfp,
      shortlist,
      {
        stage: '입찰 안내', title: '관심기업에 안내 메일',
        task: '공고 공개 후 참여를 안내할 관심기업을 선택하는 단계예요.',
        summary: '관심기업에 공고와 참여 방법을 안내해요.',
        keywords: ['공개 공고', '관심기업', '안내 메일'],
        note: '공고 공개 연결과 리핏 내 메일 발송은 확인이 필요해요.',
        summaryNote: '공고 공개 연동과 메일 발송은 확인이 필요해요.',
      },
      {
        stage: '지원 제안서 받기', title: '제안서 접수',
        task: '응찰 기업이 보낸 제안서와 구비서류를 모으는 단계예요.',
        summary: '기업별 제안서와 구비서류를 모아요.',
        keywords: ['지원 기업', '제안서', '접수 현황'],
        note: '리핏 내 제안서 접수는 확인이 필요해요.',
        summaryNote: '',
      },
      {
        stage: '지원업체 비교', page: 'compare',
        task: '접수한 제안과 함께 확인할 운영사를 직접 선택해 수행 실적과 재무를 비교해요.',
        summary: '유사 실적과 재무를 비교해요.',
        keywords: ['업체 직접선택', '유사 실적', '재무 비교'],
        note: '지원업체 목록 자동 연결은 확인이 필요해요.',
        summaryNote: '지원업체 자동 연결 확인 필요',
      },
      {
        stage: '심사·선정', title: '운영사 심사·선정',
        task: '제안 내용과 비교 결과를 검토해 운영사를 결정하는 단계예요.',
        summary: '제안을 검토하고 운영사를 선정해요.',
        keywords: ['평가 기준', '제안 검토', '운영사 결정'],
        note: '리핏 내 심사와 선정 결과 관리는 확인이 필요해요.',
        summaryNote: '',
      },
      review,
    ],
    invite: [
      {
        stage: '조건으로 기업 찾기', page: 'companies',
        task: '회사명, 매출규모·매출포지션으로 찾아보고 주력 분야와 수행 실적을 살펴봐요.',
        keywords: ['회사명 검색', '매출규모', '주력 분야'],
      },
      shortlist,
      {
        stage: '초대 후보 비교', page: 'compare',
        task: '찜한 기업을 불러와 같은 기준으로 실적과 재무 정보를 검토해요.',
        keywords: ['찜한 기업 불러오기', '수행 실적', '재무 비교'],
      },
      rfp,
      {
        stage: '지명 초대 발송', title: '선택한 기업에 입찰 초대',
        task: '참여를 요청할 기업을 정하고 입찰 조건과 제출 기한을 전달하는 단계예요.',
        keywords: ['초대 대상', '제출 기한', '지명 안내'],
        note: '리핏 내 지명 초대 발송은 확인이 필요해요.',
      },
      {
        stage: '제안 검토·선정', title: '지명 제안서 검토',
        task: '초대한 기업의 제안서를 검토하고 운영사를 결정하는 단계예요.',
        keywords: ['제안서 접수', '조건 검토', '운영사 결정'],
        note: '리핏 내 제안서 접수와 선정 결과 관리는 확인이 필요해요.',
      },
      review,
    ],
  },
  supplier: {
    open: [
      vendorBids, vendorPreparation, vendorFiles, vendorRecord, vendorHistory,
    ],
    invite: [
      {
        stage: '지명 안내 확인', title: '받은 입찰 안내 확인',
        task: '안내받은 업무 범위, 참가 조건과 제출 일정을 검토해 참여 여부를 정해요.',
        keywords: ['안내 메일', '참가 조건', '제출 기한'],
        note: '리핏 내 지명 초대 수신은 확인이 필요해요.',
      },
      {
        ...vendorPreparation,
        task: '받은 안내문을 보고 공고명, 발주처, 마감일과 필요한 서류를 직접 입력해요.',
        keywords: ['새 입찰 준비', '직접 입력', '구비서류'],
      },
      vendorFiles, vendorRecord, vendorHistory,
    ],
  },
};

const mapSize = 320;
const bentMapStops = [
  { x: 26, y: 48, label: 'top-start' },
  { x: 149, y: 48, label: 'bottom', path: 'H 149' },
  { x: 276, y: 99, label: 'left', path: 'H 237 Q 276 48 276 85 V 99' },
  { x: 170, y: 150, label: 'bottom', path: 'V 112 Q 276 150 237 150 H 170' },
  { x: 52, y: 192, label: 'right', path: 'H 89 Q 52 150 52 186 V 192' },
  { x: 142, y: 252, label: 'top', path: 'V 215 Q 52 252 89 252 H 142' },
  { x: 280, y: 272, label: 'bottom-end', path: 'H 224 Q 242 252 251 262 Q 261 272 280 272' },
];

const rMapStops = [
  { x: 41, y: 254, label: 'r-base' },
  { x: 41, y: 189, label: 'r-stem', path: 'V 189' },
  { x: 51, y: 41, label: 'r-shoulder', path: 'V 51 Q 41 41 51 41' },
  { x: 164, y: 41, label: 'r-crown', path: 'H 164' },
  { x: 238, y: 78, label: 'r-bowl', path: 'C 201 41 225 55 238 78' },
  { x: 224, y: 228, label: 'r-leg', path: 'C 248 93 253 107 253 127 C 253 161 233 179 214 190 C 199 200 198 211 212 220 L 224 228' },
  { x: 260, y: 264, label: 'r-tip', path: 'L 263 255 Q 273 264 260 264' },
  { x: 227, y: 264, label: 'r-sole', path: 'H 227' },
  { x: 150, y: 232.3, label: 'r-inner-leg', path: 'H 184 Q 178 264 174 259 L 150 232.3' },
  { x: 187, y: 125, label: 'r-loop', path: 'L 124 203 Q 117 195 117 183 V 162 Q 117 153 126 153 H 153 C 174 153 187 143 187 125' },
  { x: 41, y: 254, label: 'r-base', path: 'C 187 108 174 97 153 97 H 126 Q 117 97 117 106 V 255 Q 117 264 108 264 H 51 Q 41 264 41 254' },
];
const draftRMapStops = [
  ...rMapStops.slice(0, 8),
  { x: 156, y: 242, label: 'r-inner-leg', path: 'H 184 Q 179 264 174 260 L 156 242' },
  { x: 197, y: 125, label: 'r-loop', path: 'C 147 233 139 231 108 214 Q 97 206 97 192 V 164 Q 97 154 108 154 H 153 C 176 154 197 144 197 125' },
  { x: 116, y: 97, label: 'r-loop', path: 'C 197 108 180 97 153 97 H 116' },
];
const draftRouteEnd = draftRMapStops.length - 1;

const rStopIndices = { buyer: [0, 1, 2, 3, 4, 5, 6], supplier: [6, 7, 8, 9, 10] };
const bentStopIndices = { buyer: [0, 1, 2, 3, 4, 5, 6], supplier: [0, 2, 3, 4, 6] };

const companyNames = { buyer: '사용기업', supplier: '공급기업' };

const tenderJourney = [
  {
    ...rfp, role: 'buyer', stop: 0, stage: '공고 준비', feature: 'RFP 등록', caption: '업무 범위·입찰 조건 정리',
    task: '사용기업이 물류센터 운영 범위와 입찰 조건을 담아 RFP를 등록해요.',
    note: '체험판에서는 RFP가 비공개로 등록돼요. 공고 공개 연동은 확인이 필요해요.',
  },
  {
    ...vendorFiles, role: 'supplier', stop: 2, stage: '서류 준비', feature: '구비서류 확인·첨부', caption: '공고에서 업무함으로',
    handoff: true,
    task: '공급기업이 같은 공고를 업무함으로 불러와 필수 서류를 확인하고 제안서와 구비서류를 첨부해요.',
  },
  {
    ...vendorRecord, role: 'supplier', stop: 4, stage: '제안서 제출', feature: '제출 기록 보관', caption: '제출 일시·접수증 저장',
    previewPage: 'history',
    task: '공고에서 안내한 방식으로 제안서를 제출한 뒤, 업무함에 제출 일시와 접수증을 남겨요.',
  },
  {
    ...flows.buyer.open[4], role: 'buyer', stop: 6, stage: '지원업체 비교', feature: '실적·재무 비교', caption: '제안·실적·재무 검토',
    handoff: true,
    task: '사용기업이 접수한 제안을 검토하고, 비교할 운영사를 직접 선택해 유사 실적과 재무를 나란히 살펴봐요.',
    note: '리핏 내 제안서 접수와 지원업체 자동 연결은 확인이 필요해요.',
  },
  {
    ...flows.buyer.open[5], role: 'buyer', stop: 9, caption: '제안 검토 후 운영사 결정',
  },
];
const draftTenderJourney = [
  ...tenderJourney.slice(0, -1),
  { ...tenderJourney.at(-1), stop: draftRouteEnd },
];
const supplierJourney = [
  { ...vendorBids, role: 'supplier', stop: 0, feature: '입찰공고 검색·찜', caption: '분야별 공고 검색·찜' },
  { ...tenderJourney[1], handoff: false },
  tenderJourney[2],
  { ...vendorHistory, role: 'supplier', stop: draftRouteEnd, feature: '제출 기록·파일 조회', caption: '지난 제출 기록·파일 확인', previewPage: 'history-lookup' },
];

const compactCopy = {
  buyer: [
    ['입찰 조건을 등록해요.', '체험판 · 비공개 등록'],
    ['운영사를 찾아 찜해요.'],
    ['관심기업에 안내해요.', '메일 연동 확인 필요'],
    ['제안서를 모아요.'],
    ['실적·재무를 비교해요.', '지원업체 연동 확인 필요'],
    ['제안을 검토해 선정해요.'],
    ['별점과 후기를 남겨요.', '샘플 계약으로 체험'],
  ],
  supplier: [
    ['마감일을 보고 찜해요.', '민간공고 · 구독 필요'],
    ['찜한 공고로 준비해요.'],
    ['서류를 확인·첨부해요.'],
    ['제출본과 접수증 보관'],
    ['지난 제출본을 열어요.'],
  ],
};

const featureCopy = {
  buyer: [
    ['RFP 등록', '업무 범위·조건 정리'],
    ['운영사 찜', '관심 운영사 저장'],
    ['입찰 안내', '메일 발송 확인 필요'],
    ['제안서 접수', '접수 연동 확인 필요'],
    ['실적·재무 비교', '유사 실적·재무 한눈에'],
    ['심사·선정', '선정 기록 확인 필요'],
    ['계약 후기 작성', '별점과 후기 남기기'],
  ],
  supplier: [
    ['입찰공고 검색·찜', '분야·마감일로 찾기'],
    ['입찰 준비 업무함', '찜한 공고로 준비 시작'],
    ['제출서류 확인·첨부', '필수 서류·파일 관리'],
    ['제출 기록 보관', '제안서·접수증 저장'],
    ['지난 입찰 조회', '지난 제출 파일 열기'],
  ],
};

function pressed(buttons, selected) {
  buttons.forEach(button => button.setAttribute('aria-pressed', String(button === selected)));
}

function roundedCornerPath(points, radius) {
  const corners = points.filter((point, index) => {
    const previous = points[index - 1];
    return !previous || previous.x !== point.x || previous.y !== point.y;
  });
  const start = corners[0];
  const end = corners.at(-1);
  let path = `M ${start.x} ${start.y}`;
  for (let index = 1; index < corners.length - 1; index++) {
    const corner = corners[index];
    const previous = corners[index - 1];
    const next = corners[index + 1];
    const incoming = Math.hypot(previous.x - corner.x, previous.y - corner.y);
    const outgoing = Math.hypot(next.x - corner.x, next.y - corner.y);
    const round = Math.min(radius, incoming / 2, outgoing / 2);
    const approachX = corner.x + Math.sign(previous.x - corner.x) * round;
    const approachY = corner.y + Math.sign(previous.y - corner.y) * round;
    const departX = corner.x + Math.sign(next.x - corner.x) * round;
    const departY = corner.y + Math.sign(next.y - corner.y) * round;
    path += ` L ${approachX} ${approachY} Q ${corner.x} ${corner.y} ${departX} ${departY}`;
  }
  return `${path} L ${end.x} ${end.y}`;
}

export function mountWorkflow() {
  const onboardingDraft = document.documentElement.hasAttribute('data-onboarding-draft');
  const root = document.querySelector('[data-workflow]');
  const hasReturnPath = root.dataset.routeShape === 'r';
  const preview = new URLSearchParams(location.search);
  const layout = onboardingDraft ? 'journey' : preview.get('layout');
  const compact = hasReturnPath && ['accordion', 'labels', 'features', 'zoom', 'journey'].includes(layout);
  const accordion = compact && layout === 'accordion';
  const journey = compact && layout === 'journey';
  const zoom = compact && (layout === 'zoom' || journey);
  const features = compact && (layout === 'features' || zoom);
  const intro = root.querySelector('.workflow-intro');
  const roleTabList = root.querySelector('[role="tablist"]');
  if (compact) {
    root.dataset.layout = layout;
    root.toggleAttribute('data-feature-cards', features);
    root.querySelector('.company-circuit__summary').textContent = features
      ? '업체 비교부터 입찰 서류 관리까지.'
      : '기업 아웃소싱 입찰과 제안서를 한곳에서.';
    if (journey) {
      root.querySelector('.workflow-case').hidden = false;
      roleTabList.hidden = !onboardingDraft;
      root.querySelector('.workflow-controls')?.remove();
      root.querySelector('.company-circuit__summary').textContent = '하나의 공고가 제안서 제출과 업체 선정까지 이어지는 과정을 살펴보세요.';
    }
  }
  const mapStops = onboardingDraft ? draftRMapStops : hasReturnPath ? rMapStops : bentMapStops;
  const stopIndices = hasReturnPath ? rStopIndices : bentStopIndices;
  const roleButtons = [...root.querySelectorAll('[data-side]')];
  const modeButtons = [...root.querySelectorAll('[data-mode]')];
  const panel = root.querySelector('#workflow-panel');
  const route = root.querySelector('.workflow-route');
  const routeBody = route.closest('.workflow-body');
  const mapPath = route.querySelector('.workflow-map-line');
  const mapProgress = route.querySelector('.workflow-map-progress');
  const mapOutline = route.querySelector('.workflow-map-outline');
  const mapReturn = route.querySelector('.workflow-map-return');
  const returnProgress = route.querySelector('.workflow-map-return-progress');
  const mapMarkers = route.querySelector('.workflow-map-stops');
  const callout = route.querySelector('.workflow-map-callout');
  const light = route.querySelector('.workflow-light');
  const list = root.querySelector('.workflow-steps');
  const stopTemplate = root.querySelector('[data-stop-detail]');
  const legacyDetail = root.querySelector('.workflow-detail');
  const revealed = { buyer: new Set(), supplier: new Set() };
  const svgNamespace = 'http://www.w3.org/2000/svg';
  const play = onboardingDraft ? document.querySelector('[data-draft-playback]') : root.querySelector('[data-flow-play]');
  const progress = root.querySelector('.workflow-progress');
  const announcement = root.querySelector('[data-flow-announcement]');
  const community = root.querySelector('[data-community]');
  const consulting = root.querySelector('[data-consulting]');
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  const sideLayout = window.matchMedia('(min-width: 960px)');
  const hero = root.closest('.workflow-hero');
  let cameraRegion;
  let backgroundMap;
  if (journey) {
    cameraRegion = document.createElement('div');
    cameraRegion.className = 'workflow-journey-viewport';
    const lens = document.createElement('div');
    lens.className = 'workflow-journey-lens';
    const world = document.createElement('div');
    world.className = 'workflow-journey-world';
    routeBody.before(cameraRegion);
    cameraRegion.append(lens);
    lens.append(world);
    world.append(routeBody);
    if (!onboardingDraft) {
      panel.removeAttribute('role');
      panel.removeAttribute('aria-labelledby');
      panel.setAttribute('aria-label', '물류센터 운영 아웃소싱 입찰 여정');
    }
    const backdrop = document.createElement('div');
    backdrop.className = 'workflow-journey-backdrop';
    backgroundMap = document.createElementNS(svgNamespace, 'svg');
    backgroundMap.classList.add('workflow-journey-background');
    backgroundMap.setAttribute('viewBox', `0 0 ${mapSize} ${mapSize}`);
    backgroundMap.setAttribute('preserveAspectRatio', 'none');
    backgroundMap.setAttribute('aria-hidden', 'true');
    backdrop.append(backgroundMap);
    hero.prepend(backdrop);
  }
  const motion = journey && (onboardingDraft || preview.get('visual') === 'motion');
  const recapPreview = motion && !onboardingDraft && preview.get('view') === 'recap';
  const reviewRecap = onboardingDraft ? document.querySelector('template[data-review-recap]') : null;
  const zoomView = zoom ? mountWorkflowZoom(hero, reducedMotion, cameraRegion, motion) : null;
  const zoomStops = { buyer: [0, 4], supplier: [2] };
  const readingTime = zoom ? 1050 : 2250;
  const openingDelay = motion ? 780 : zoom ? 1050 : 120;
  const draftInitialOverviewDuration = 2000;
  const draftOverviewDuration = 5000;
  const draftScrollOverviewDuration = 2500;
  const journeyVisibilityThreshold = .35;
  let role = 'buyer';
  let mode = 'open';
  let current = 0;
  let lastVisited = 0;
  let lightAtCard = false;
  let nextTimer = 0;
  let travelFrame = 0;
  let playing = false;
  let steps;
  let stageButtons;
  let stageDetails;
  let handoffDistance = 0;
  let distances;
  let routeLength;
  let journeyProgress = [];
  let startObserver;
  let draftPlaybackPaused = false;
  let draftRestartPending = false;
  let draftHasArrived = false;
  let draftOverviewDelay = draftInitialOverviewDuration;
  let draftRoleRequest = 0;
  let draftTourRole;

  function nextTourStep(after = -1) {
    return steps.findIndex((step, index) => index > after && (!draftTourRole || step.role === draftTourRole));
  }

  function workspace(path, stepRole = role) {
    const account = stepRole === 'supplier' ? 'vendor' : 'buyer';
    return './blue-workspace/?role=' + account + '&v=buyer-drawer#' + path;
  }

  function updateControl() {
    if (!play) return;
    if (onboardingDraft) {
      play.hidden = reducedMotion.matches;
      const label = draftPlaybackPaused ? '자동 재생' : '일시정지';
      play.toggleAttribute('data-paused', draftPlaybackPaused);
      play.setAttribute('aria-label', label);
      play.title = label;
      return;
    }
    play.textContent = reducedMotion.matches ? '다음 단계' : playing ? '흐름 멈추기' : '처음부터 보기';
  }

  function drawMap() {
    const first = mapStops[0];
    const measure = document.createElementNS(svgNamespace, 'path');
    const origin = `M ${first.x} ${first.y}`;
    let path = origin;
    const allDistances = [0];
    for (const stop of mapStops.slice(1)) {
      path += ` ${stop.path}`;
      measure.setAttribute('d', path);
      allDistances.push(measure.getTotalLength());
    }
    mapPath.setAttribute('d', path);
    mapProgress.setAttribute('d', path);
    if (journey) {
      mapProgress.removeAttribute('d');
      const parts = steps === supplierJourney
        ? [{ stop: 0, role: 'supplier' }]
        : steps.filter((step, i) => i === 0 || step.handoff);
      const group = document.createElementNS(svgNamespace, 'g');
      group.classList.add('workflow-journey-path');
      route.querySelector('.workflow-journey-path')?.remove();
      journeyProgress = parts.map((part, index) => {
        const end = parts[index + 1]?.stop ?? steps.at(-1).stop;
        const { x, y } = mapStops[part.stop];
        const segments = mapStops.slice(part.stop + 1, end + 1).map(stop => stop.path);
        const path = [`M ${x} ${y}`, ...segments].join(' ');
        const outline = document.createElementNS(svgNamespace, 'path');
        outline.setAttribute('d', path);
        outline.dataset.role = part.role;
        const progressPath = outline.cloneNode();
        progressPath.dataset.progress = '';
        progressPath.setAttribute('pathLength', '1');
        group.append(outline, progressPath);
        return { path: progressPath, start: allDistances[part.stop], end: allDistances[end] };
      });
      mapMarkers.before(group);
      const backgroundPath = group.cloneNode(true);
      backgroundPath.querySelectorAll('[data-progress]').forEach((path, index) => {
        journeyProgress[index].backgroundPath = path;
      });
      backgroundMap.replaceChildren(backgroundPath);
    } else if (mapOutline && mapReturn) {
      const returnStart = rStopIndices.supplier[0];
      const { x, y } = mapStops[returnStart];
      const outerSegments = mapStops.slice(1, returnStart + 1).map(stop => stop.path);
      const returnSegments = mapStops.slice(returnStart + 1).map(stop => stop.path);
      const outerPath = [origin, ...outerSegments].join(' ');
      const innerPath = [`M ${x} ${y}`, ...returnSegments].join(' ');
      handoffDistance = allDistances[returnStart];
      mapOutline.setAttribute('d', outerPath);
      mapProgress.setAttribute('d', outerPath);
      mapReturn.setAttribute('d', innerPath);
      returnProgress.setAttribute('d', innerPath);
      mapReturn.toggleAttribute('data-visible', role === 'supplier');
    }
    routeLength = allDistances.at(-1);
    const indices = journey ? steps.map(step => step.stop) : stopIndices[role];
    distances = indices.map(index => allDistances[index]);
    const stops = indices.map(index => mapStops[index]);
    if (mapMarkers) {
      mapMarkers.replaceChildren(...stops.map(({ x, y }, index) => {
        const dot = document.createElementNS(svgNamespace, 'circle');
        dot.setAttribute('cx', x);
        dot.setAttribute('cy', y);
        if (journey) dot.dataset.role = steps[index].role;
        dot.toggleAttribute('data-handoff', journey && Boolean(steps[index].handoff));
        dot.setAttribute('r', dot.hasAttribute('data-handoff') ? 6 : 3.5);
        return dot;
      }));
      if (backgroundMap) {
        const markers = mapMarkers.cloneNode(true);
        markers.setAttribute('class', 'workflow-background-markers');
        backgroundMap.append(markers);
      }
    }
    return stops;
  }

  function moveMarker({ x, y }) {
    light.style.left = `${100 * x / mapSize}%`;
    light.style.top = `${100 * y / mapSize}%`;
  }

  function drawProgress(path, fraction) {
    const visible = Math.max(0, Math.min(1, fraction));
    path.style.strokeDasharray = `${visible} 1`;
    path.style.visibility = visible > 0 ? 'visible' : 'hidden';
  }

  function moveLight(distance) {
    const point = mapPath.getPointAtLength(distance);
    moveMarker(point);
    drawProgress(mapProgress, distance / (handoffDistance || routeLength));
    if (returnProgress) {
      drawProgress(returnProgress, (distance - handoffDistance) / (routeLength - handoffDistance));
    }
    for (const { path, backgroundPath, start, end } of journeyProgress) {
      const fraction = (distance - start) / (end - start);
      drawProgress(path, fraction);
      drawProgress(backgroundPath, fraction);
    }
    return point;
  }

  function drawCallout(index, parkLight = false) {
    const { left, top, width, height } = route.getBoundingClientRect();
    const button = stageButtons[index];
    const card = button.getBoundingClientRect();
    const { x, y } = mapPath.getPointAtLength(distances[index]);
    const mapX = pixels => (pixels - left) * mapSize / width;
    const mapY = pixels => (pixels - top) * mapSize / height;
    const origin = `M ${x} ${y}`;
    const middleY = mapY(card.top + card.height / 2);
    const onSide = card.right <= left || card.left >= left + width;
    let path;
    if (compact) {
      const lane = button.parentElement.getBoundingClientRect();
      const listBox = list.getBoundingClientRect();
      const secondColumn = lane.left > (listBox.left + listBox.right) / 2;
      const onLeft = sideLayout.matches ? card.right <= left : secondColumn;
      const edge = mapX(onLeft ? card.right + 5 : card.left - 5);
      const gutter = mapX(onLeft ? lane.right + 10 : lane.left - 10);
      // Step off horizontal parts of the R before turning toward a card.
      const placement = button.parentElement.dataset.label;
      const exitY = placement === 'r-crown' ? y - 10 : placement === 'r-sole' ? y + 10 : y;
      path = roundedCornerPath([
        { x, y }, { x, y: exitY }, { x: gutter, y: exitY },
        { x: gutter, y: middleY }, { x: edge, y: middleY },
      ], 6 * mapSize / width);
      if (parkLight) moveMarker({ x: edge, y: middleY });
    } else if (!onSide && card.top >= top + height) {
      const edge = mapX(card.left - 6);
      const gutter = edge - 13;
      path = `${origin} C ${x} ${y + 26} ${gutter} 300 ${gutter} 320 V ${middleY - 10} Q ${gutter} ${middleY} ${edge} ${middleY}`;
    } else {
      const side = card.right <= left ? -1 : 1;
      const edge = mapX(side < 0 ? card.right + 6 : card.left - 6);
      const lane = button.parentElement.getBoundingClientRect();
      const gutter = mapX(side < 0 ? lane.right + 10 : lane.left - 10);
      const turn = Math.min(13, Math.abs(middleY - y) / 2);
      const direction = Math.sign(middleY - y) || 1;
      path = `${origin} H ${gutter - side * turn} Q ${gutter} ${y} ${gutter} ${y + direction * turn} V ${middleY - direction * turn} Q ${gutter} ${middleY} ${edge} ${middleY}`;
    }
    callout.setAttribute('d', path);
    const length = callout.getTotalLength();
    if (parkLight && !compact) moveAlongCallout(length);
    return length;
  }

  function moveAlongCallout(distance) {
    moveMarker(callout.getPointAtLength(distance));
  }

  function updateDetail(detail, index) {
    const { stage, page, title, task, keywords, note, summary, summaryNote, summaryTitle, summaryTags } = steps[index];
    const destination = pages[page];
    const tabName = detail.querySelector('h3');
    const fullTitle = destination ? destination[0] : title;
    tabName.textContent = stopTemplate ? summaryTitle ?? fullTitle : fullTitle;
    if (stopTemplate) tabName.hidden = compact || stage.replace(/\s/g, '') === tabName.textContent.replace(/\s/g, '');
    detail.querySelector('.workflow-detail-label').textContent = destination ? '리핏에서 여는 탭' : '기능 확인 필요';
    const [shortTask, shortNote] = compact && !journey ? compactCopy[role][index] : [];
    const taskElement = detail.querySelector('.workflow-task');
    taskElement.textContent = journey ? steps[index].caption
      : features ? featureCopy[role][index][1] : shortTask ?? (stopTemplate ? summary ?? task : task);
    const activeTags = compact ? [] : stopTemplate ? summaryTags ?? keywords.slice(0, 2) : keywords;
    const tagList = detail.querySelector('.workflow-keywords');
    tagList.hidden = !activeTags.length;
    tagList.replaceChildren(...activeTags.map(text => {
      const item = document.createElement('li');
      item.textContent = text;
      return item;
    }));
    const noteText = (journey ? note : compact ? shortNote : stopTemplate ? summaryNote ?? note : note) ?? '';
    const noteElement = detail.querySelector('.workflow-note');
    noteElement.hidden = !noteText;
    noteElement.textContent = noteText;
    detail.toggleAttribute('data-pending', !destination);
    const link = detail.querySelector('.workflow-open');
    link.hidden = !destination;
    if (compact && destination) {
      link.firstChild.textContent = features ? '업무 화면 열기 ' : `${summaryTitle ?? fullTitle} 열기 `;
      if (features) link.setAttribute('aria-label', `${fullTitle} 업무 화면 열기`);
    }
    if (destination) link.href = workspace(destination[1], steps[index].role);
    else link.removeAttribute('href');
  }

  function revealDetail(index, animate) {
    const detail = stageDetails[index];
    if (!detail.hidden) return;
    revealed[role].add(index);
    updateDetail(detail, index);
    detail.hidden = false;
    detail.toggleAttribute('data-arrival', animate);
    stageButtons[index].setAttribute('aria-expanded', 'true');
  }

  function show(index, announce = false) {
    current = index;
    lastVisited = Math.max(lastVisited, index);
    const step = steps[index];
    if (journey) root.dataset.activeRole = step.role;
    if (onboardingDraft) syncRoleTabs(roleButtons[step.role === 'buyer' ? 0 : 1]);
    stageButtons.forEach((button, order) => {
      if (order === index) button.setAttribute('aria-current', 'step');
      else button.removeAttribute('aria-current');
      if (accordion && order !== index) {
        stageDetails[order].hidden = true;
        button.setAttribute('aria-expanded', 'false');
      }
      if (stopTemplate) button.toggleAttribute('data-visited', order <= lastVisited || revealed[role].has(order));
      mapMarkers?.children[order].toggleAttribute('data-current', order === index);
    });
    if (!features) {
      if (stopTemplate) revealDetail(index, announce || playing);
      else updateDetail(legacyDetail, index);
    }
    const stepRole = companyNames[step.role ?? role];
    if (progress) progress.textContent = `${index + 1} / ${steps.length} 단계`;
    if (announce || (journey && step.handoff)) {
      announcement.textContent = journey ? `${stepRole}, ${step.stage}` : stageButtons[index].textContent;
    }
  }

  function stop() {
    startObserver?.disconnect();
    startObserver = undefined;
    draftRestartPending = false;
    clearTimeout(nextTimer);
    cancelAnimationFrame(travelFrame);
    zoomView?.pause();
    zoomView?.resetTracking();
    route.removeAttribute('data-moving');
    if (distances) moveLight(distances[current]);
    if (lightAtCard) drawCallout(current, true);
    else callout?.removeAttribute('d');
    playing = false;
    updateControl();
  }

  function arrive(index, announce, roleButton) {
    if (onboardingDraft) {
      draftHasArrived = true;
      draftOverviewDelay = draftOverviewDuration;
    }
    route.removeAttribute('data-moving');
    show(index, announce);
    const marker = mapMarkers?.children[index];
    if (zoom && marker) {
      moveMarker({ x: marker.cx.baseVal.value, y: marker.cy.baseVal.value });
    }
    if (compact && lightAtCard) drawCallout(index, true);
    if (legacyDetail) {
      legacyDetail.removeAttribute('data-arrival');
      requestAnimationFrame(() => legacyDetail.setAttribute('data-arrival', ''));
    }
    const automaticZoom = zoom && playing && (journey || zoomStops[role].includes(index));
    if (zoomView && (announce || automaticZoom)) {
      const step = steps[index];
      const destination = pages[step.page];
      const roleRequest = draftRoleRequest;
      const opened = zoomView.open({
        button: roleButton ?? stageButtons[index],
        placement: stageButtons[index].parentElement.dataset.label,
        marker,
        role: step.role ?? role,
        step,
        href: destination ? workspace(destination[1], step.role) : undefined,
        automatic: automaticZoom,
        keepFocus: Boolean(roleButton),
        lastInTour: onboardingDraft && nextTourStep(index) === -1,
      }, continueTour => {
        if (roleRequest !== draftRoleRequest) return;
        if (continueTour && playing) queueNext(motion ? 420 : 550);
        else {
          stop();
          if (recapPreview) root.setAttribute('data-journey-recap', '');
          if (onboardingDraft) resumeDraftTour();
        }
      });
      if (opened) return;
    }
    if (playing) queueNext();
  }

  function animateSegment(start, end, duration, move, done) {
    if (start === end || reducedMotion.matches) {
      move(end, 1);
      done();
      return;
    }
    const started = performance.now();
    function frame(now) {
      const progress = Math.min(1, (now - started) / duration);
      const eased = (1 - Math.cos(Math.PI * progress)) / 2;
      move(start + (end - start) * eased, progress);
      if (progress < 1) travelFrame = requestAnimationFrame(frame);
      else done();
    }
    travelFrame = requestAnimationFrame(frame);
  }

  function calloutDuration(length) {
    return Math.min(620, Math.max(250, length * 1.7));
  }

  function returnToRoute(done) {
    if (!lightAtCard) {
      done();
      return;
    }
    const length = drawCallout(current);
    animateSegment(length, 0, calloutDuration(length), moveAlongCallout, () => {
      lightAtCard = false;
      callout.removeAttribute('d');
      done();
    });
  }

  function travel(index, announce = false) {
    if (!onboardingDraft) root.removeAttribute('data-journey-recap');
    if (index === current && (zoom || !stopTemplate || lightAtCard)) {
      arrive(index, announce);
      return;
    }
    route.setAttribute('data-moving', '');
    returnToRoute(() => {
      const start = distances[current];
      const end = distances[index];
      const follow = zoomView?.trackingRoute(route, mapPath.getPointAtLength(start), mapSize);
      const duration = hasReturnPath
        ? Math.min(1600, Math.max(450, Math.abs(end - start) * 3.2))
        : Math.min(960, Math.max(450, Math.abs(end - start) * 2));
      const move = follow ? (distance, progress) => follow(moveLight(distance), progress) : moveLight;
      animateSegment(start, end, motion ? duration * .85 : duration, move, () => {
        if (zoom || !stopTemplate) {
          arrive(index, announce);
          return;
        }
        const length = drawCallout(index);
        animateSegment(0, length, calloutDuration(length), moveAlongCallout, () => {
          lightAtCard = true;
          arrive(index, announce);
        });
      });
    });
  }

  function queueNext(delay = readingTime) {
    const next = nextTourStep(current);
    if (next === -1) {
      if (journey) {
        zoomView?.resetTracking(true);
        if (motion) root.setAttribute('data-journey-recap', '');
        const recapDelay = onboardingDraft ? draftOverviewDuration : motion ? 3600 : readingTime;
        nextTimer = setTimeout(() => render(true, openingDelay), recapDelay);
        return;
      }
      if (hasReturnPath && role === 'buyer') {
        nextTimer = setTimeout(() => returnToRoute(() => selectRole(roleButtons[1])), readingTime);
        return;
      }
      playing = false;
      zoomView?.resetTracking(true);
      updateControl();
      return;
    }
    nextTimer = setTimeout(() => travel(next), delay);
  }

  function render(auto = false, firstDelay = readingTime) {
    stop();
    root.toggleAttribute('data-journey-recap', onboardingDraft);
    draftHasArrived = false;
    lastVisited = 0;
    lightAtCard = false;
    callout?.removeAttribute('d');
    root.dataset.activeRole = role;
    const journeySteps = draftTourRole === 'supplier' ? supplierJourney : draftTenderJourney;
    steps = onboardingDraft ? journeySteps : journey ? tenderJourney : flows[role][mode];
    const stops = drawMap();
    const rows = steps.map((step, index) => {
      const { stage } = step;
      const { x, y, label: placement } = stops[index];
      const row = document.createElement('li');
      row.dataset.label = placement;
      row.style.setProperty('--map-x', `${100 * x / mapSize}%`);
      row.style.setProperty('--map-y', `${100 * y / mapSize}%`);
      const button = document.createElement('button');
      button.type = 'button';
      button.textContent = features && !journey ? featureCopy[role][index][0] : stage;
      const stepId = `workflow-step-${role}-${index + 1}`;
      if (journey) {
        row.dataset.stepRole = step.role;
        const label = document.createElement('span');
        label.id = `${stepId}-role`;
        label.className = 'workflow-step-role';
        label.textContent = companyNames[step.role];
        row.append(label);
      }
      if (zoom) button.setAttribute('aria-controls', 'workflow-focus-view');
      button.addEventListener('click', () => {
        stop();
        travel(index, true);
      });
      if (stopTemplate) {
        const detail = stopTemplate.content.firstElementChild.cloneNode(true);
        detail.id = stepId;
        if (features) {
          const description = detail.querySelector('.workflow-task');
          description.id = `${detail.id}-description`;
          button.setAttribute('aria-describedby', journey ? `${stepId}-role ${description.id}` : description.id);
          updateDetail(detail, index);
          detail.hidden = false;
        } else {
          button.setAttribute('aria-controls', detail.id);
          button.setAttribute('aria-expanded', 'false');
        }
        row.append(button, detail);
      } else {
        row.append(button);
      }
      if (motion) {
        const icon = zoomView.stageIcon(step);
        if (icon) row.append(icon);
        else if (reviewRecap && step === draftTenderJourney.at(-1)) row.append(reviewRecap.content.cloneNode(true));
      }
      return row;
    });
    list.replaceChildren(...rows);
    stageButtons = rows.map(row => row.querySelector('button'));
    if (stopTemplate) {
      stageDetails = rows.map(row => row.querySelector('.workflow-stop-detail'));
      if (!accordion && !features) {
        for (const index of revealed[role]) revealDetail(index, false);
      }
    }
    const first = nextTourStep();
    moveLight(distances[first]);
    show(first, auto);
    if (auto && !reducedMotion.matches) {
      playing = true;
      updateControl();
      if (stopTemplate) nextTimer = setTimeout(() => travel(first), firstDelay);
      else queueNext(firstDelay);
    }
  }

  function syncRoleTabs(button) {
    roleButtons.forEach(item => {
      item.tabIndex = item === button ? 0 : -1;
      item.setAttribute('aria-selected', String(item === button));
    });
    panel.setAttribute('aria-labelledby', button.id);
  }

  async function showDraftRole(button) {
    const request = ++draftRoleRequest;
    draftTourRole = button.dataset.side;
    draftPlaybackPaused = false;
    stop();
    syncRoleTabs(button);
    await zoomView.dismiss();
    if (request !== draftRoleRequest) return;
    render();
    playing = !draftPlaybackPaused && !reducedMotion.matches;
    arrive(current, true, button);
  }

  function selectRole(button) {
    if (onboardingDraft) return showDraftRole(button);
    role = button.dataset.side;
    syncRoleTabs(button);
    community.href = workspace(role === 'buyer' ? '/work/buyer/buyerCommunity' : '/work/vendor/vendorCommunity');
    consulting.hidden = role === 'supplier';
    render(true);
  }

  roleButtons.forEach(button => button.addEventListener('click', () => selectRole(button)));
  roleTabList.addEventListener('keydown', event => {
    if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) return;
    event.preventDefault();
    const index = event.key === 'Home' ? 0 : event.key === 'End' ? 1 : event.target === roleButtons[0] ? 1 : 0;
    roleButtons[index].focus();
    selectRole(roleButtons[index]);
  });
  modeButtons.forEach(button => button.addEventListener('click', () => {
    mode = button.dataset.mode;
    pressed(modeButtons, button);
    render(true);
  }));

  function whenJourneyIsVisible(start) {
    startObserver?.disconnect();
    startObserver = new IntersectionObserver(([entry]) => {
      if (document.hidden || entry.intersectionRatio < journeyVisibilityThreshold) return;
      startObserver?.disconnect();
      startObserver = undefined;
      start();
    }, { threshold: journeyVisibilityThreshold });
    startObserver.observe(cameraRegion);
  }

  function resumeDraftTour(delay = 0, continueCurrent = false) {
    if (draftPlaybackPaused || reducedMotion.matches) return;
    clearTimeout(nextTimer);
    draftRestartPending = true;
    if (document.hidden) return;
    nextTimer = setTimeout(() => {
      whenJourneyIsVisible(() => {
        draftRestartPending = false;
        if (continueCurrent) {
          playing = true;
          if (zoomView.resume()) return;
          if (draftHasArrived) {
            queueNext(420);
            return;
          }
        }
        render(true, continueCurrent ? openingDelay : draftOverviewDelay);
      });
    }, delay);
  }

  play?.addEventListener('click', () => {
    if (reducedMotion.matches) {
      if (hasReturnPath && role === 'buyer' && current === steps.length - 1) {
        selectRole(roleButtons[1]);
      } else {
        travel((current + 1) % steps.length, true);
      }
    } else if (onboardingDraft) {
      draftPlaybackPaused = !draftPlaybackPaused;
      if (draftPlaybackPaused) stop();
      else resumeDraftTour(0, true);
      updateControl();
    } else if (playing) {
      stop();
    } else {
      if (stopTemplate) {
        revealed.buyer.clear();
        revealed.supplier.clear();
      }
      render(true);
    }
  });
  panel.addEventListener('focusin', event => {
    if (playing && event.target.closest('.workflow-detail')) stop();
  });
  if (stopTemplate) {
    const routeResize = new ResizeObserver(() => {
      if (lightAtCard && !route.hasAttribute('data-moving')) drawCallout(current, true);
      if (onboardingDraft && sideLayout.matches) {
        // Measure the overview baseline without the camera's scale and translation.
        const start = (mapStops[0].y - mapStops[2].y) / mapSize;
        const routeStart = route.offsetTop + route.offsetHeight * start;
        const world = routeBody.parentElement;
        const camera = new DOMMatrixReadOnly(getComputedStyle(world).transform);
        const baseline = world.getBoundingClientRect().top - camera.f + routeStart;
        const currentInset = parseFloat(getComputedStyle(intro).insetBlockStart) || 0;
        const lift = baseline - roleTabList.getBoundingClientRect().bottom + currentInset;
        routeBody.style.setProperty('--overview-r-start', `${routeStart}px`);
        intro.style.setProperty('--overview-intro-inset', `${Math.round(lift * 4) / 4}px`);
      }
    });
    routeResize.observe(route);
    if (compact) routeResize.observe(panel);
    if (onboardingDraft) routeResize.observe(intro);
  }
  if (onboardingDraft) {
    const visibility = new IntersectionObserver(([entry]) => {
      if ((!playing && !draftHasArrived) || entry.intersectionRatio >= journeyVisibilityThreshold) return;
      ++draftRoleRequest;
      zoomView.resetOverview();
      render();
      draftOverviewDelay = draftScrollOverviewDuration;
      resumeDraftTour();
    }, { threshold: journeyVisibilityThreshold });
    visibility.observe(cameraRegion);
  }
  reducedMotion.addEventListener('change', () => {
    stop();
    if (onboardingDraft && !reducedMotion.matches) resumeDraftTour(0, true);
  });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) {
      const resumeOnReturn = onboardingDraft && (playing || draftRestartPending || Boolean(startObserver));
      stop();
      if (resumeOnReturn) resumeDraftTour();
    } else if (onboardingDraft && draftRestartPending) {
      resumeDraftTour(0, draftHasArrived);
    }
  });
  if (journey) {
    render();
    if (recapPreview) {
      const finalStage = steps.length - 1;
      show(finalStage);
      moveLight(distances[finalStage]);
      root.setAttribute('data-journey-recap', '');
    } else if (!reducedMotion.matches) {
      if (onboardingDraft) resumeDraftTour();
      else whenJourneyIsVisible(() => render(true, openingDelay));
    }
  } else if (hasReturnPath && document.hidden && !reducedMotion.matches) {
    render();
    document.addEventListener('visibilitychange', () => render(true, openingDelay), { once: true });
  } else {
    render(hasReturnPath, openingDelay);
  }
}

if (!document.documentElement.hasAttribute('data-onboarding-draft')) {
  mountWorkflow();
  mountOnboardingSamples(pressed);

  const summaryCharts = document.querySelector('.summary-trends');
  const summaryTrends = [...summaryCharts.querySelectorAll('[data-summary-trend]')];
  const summaryChoices = [...document.querySelectorAll('[data-summary-choice]')];
  const signedPercent = new Intl.NumberFormat('ko-KR', {
    style: 'percent', minimumFractionDigits: 2, maximumFractionDigits: 2, signDisplay: 'exceptZero',
  });

  summaryChoices.forEach(button => {
    button.addEventListener('click', () => {
      pressed(summaryChoices, button);
      summaryCharts.dataset.activeTrend = button.dataset.summaryChoice;
    });
  });

  summaryTrends.forEach(trend => {
    const buttons = [...trend.querySelectorAll('[data-year]')];
    const amounts = buttons.map(button => Number(button.querySelector('.summary-value').textContent));
    const caption = trend.querySelector('[data-summary-delta]');
    buttons.forEach((button, index) => {
      button.addEventListener('click', () => {
        pressed(buttons, button);
        const previous = amounts[index - 1];
        const rate = previous ? (amounts[index] - previous) / Math.abs(previous) : null;
        const year = `${button.dataset.year}년`;
        caption.textContent = rate == null ? year : `${year} · ${signedPercent.format(rate).replace('-', '−')}`;
        caption.setAttribute('aria-label', rate == null ? '선택한 연도' : '전년 대비 변화');
        trend.toggleAttribute('data-decline', rate < 0);
      });
    });
  });

  if ('IntersectionObserver' in window) {
    const entrance = new IntersectionObserver(entries => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue;
        entry.target.setAttribute('data-entering', '');
        entrance.unobserve(entry.target);
      }
    }, { threshold: .4 });
    summaryTrends.forEach(trend => entrance.observe(trend));
  }
}
