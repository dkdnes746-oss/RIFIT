const readingGroups = {
  news: {
    name: 'News',
    articles: [
      {
        slug: 'rebid-checklist', category: '업계 소식', date: '2026-12-09',
        title: '재공고가 올라오면 다시 확인할 3가지',
        body: ['이전 공고와 업무 범위·참가 자격, 질의·제출 일정, 요구 서류·양식을 비교하세요. 기존 제안서를 재사용할 때는 바뀐 항목을 표시하고 공고 번호와 마감일을 다시 확인해 두세요.'],
        source: '리핏 편집 예시 · 재공고 점검 가이드',
      },
      {
        slug: 'submission-deadline', category: '공공기관 안내', date: '2026-12-08',
        title: '공공입찰 공고에서 제출기한 확인하기',
        body: ['공고문과 첨부 안내서에서 입찰서·제안서 제출 시각, 접수 방법, 별도 제출 일정이 있는지 확인하세요. 정정공고가 있으면 최신 안내를 기준으로 팀의 점검 일정을 잡으세요.'],
        source: '리핏 편집 예시 · 공고문 읽기 가이드',
      },
      {
        slug: 'rfp-sample-guide', category: '리핏 공지', date: '2026-12-07',
        title: '리핏 입찰 업무함 샘플 이용 안내',
        body: ['물류 운영 아웃소싱 샘플 공고에서 RFP 제출서류 점검을 열어보세요. 서류 상태를 바꾸면 준비 건수와 다음 할 일이 함께 갱신됩니다. 같은 탭에서 히어로의 샘플 버튼으로 들어가도 체크가 이어집니다.'],
        source: '리핏 온보딩 · 입찰 업무함 샘플',
      },
    ],
  },
  community: {
    name: '커뮤니티',
    articles: [
      {
        slug: 'logistics-reference', category: '입찰·RFP', author: '공급기업',
        title: '다른 사업장의 물류 실적도 제출할 수 있나요?',
        body: ['같은 법인이 다른 사업장에서 수행한 물류 운영 실적이 있습니다. 현재 공고는 유사 업무의 실적증명서를 요구하는데, 실제 수행 범위와 계약 주체를 어떤 기준으로 확인하시는지 궁금합니다.'],
      },
      {
        slug: 'proposal-comparison', category: '실무 Q&A', author: '사용기업',
        title: '협력사 제안서, 어떤 항목부터 비교하시나요?',
        body: ['제안서마다 인력 배치와 견적 항목을 나누는 방식이 다릅니다. 저희는 먼저 업무 범위와 포함 비용을 맞춰 보고 있습니다. 유사 실적이나 교대 인력 계획은 어느 단계에서 비교하시나요?'],
      },
      {
        slug: 'bid-handover', category: '현장 운영', author: '공급기업',
        title: '담당자 변경 시 입찰서류 어떻게 인계하시나요?',
        body: ['담당자가 바뀌는 시기에 제출한 제안서 버전과 견적 근거를 찾느라 시간이 걸렸습니다. 지금은 공고별로 마감, 최종 제출 파일, 미완료 업무를 한 곳에 적고 있습니다. 함께 남겨 두면 좋은 항목이 있을까요?'],
      },
    ],
  },
};

function readSession(key) {
  try {
    return JSON.parse(sessionStorage.getItem(key));
  } catch {
    return null;
  }
}

function writeSession(key, value) {
  try {
    sessionStorage.setItem(key, JSON.stringify(value));
  } catch {
    // The current document still retains checkbox and filter state.
  }
}

function mountBidFilter(pressed) {
  const list = document.getElementById('bid-listing');
  const buttons = [...list.querySelectorAll('[data-kind]')];
  const bids = [...list.querySelectorAll('[data-bid]')];
  const status = list.querySelector('#bid-status');
  const key = 'refit:onboarding:bid-filter';

  function select(button) {
    const kind = button.dataset.kind;
    pressed(buttons, button);
    const visible = bids.filter(bid => {
      const show = kind === 'all' || kind === bid.dataset.bid;
      bid.hidden = !show;
      return show;
    });
    status.textContent = `${button.querySelector('span').textContent} 샘플 공고 ${visible.length}건`;
    writeSession(key, kind);
  }

  const saved = readSession(key);
  select(buttons.find(button => button.dataset.kind === saved) ?? buttons[0]);
  buttons.forEach(button => button.addEventListener('click', () => select(button)));
}

function mountRfpChecklist() {
  const card = document.getElementById('rfp-logistics');
  const checklist = [...card.querySelectorAll('.checklist label')].map(row => ({
    input: row.querySelector('input'),
    name: row.querySelector('span').textContent,
    status: row.querySelector('small'),
    pendingStatus: row.dataset.pendingStatus ?? '준비 필요',
    nextTask: row.dataset.nextTask,
  }));
  const progress = card.querySelector('#rfp-progress');
  const progressValue = card.querySelector('#progress-value');
  const nextTask = card.querySelector('#rfp-next-task');
  const status = card.querySelector('#rfp-status');
  const key = `refit:onboarding:rfp:${card.dataset.bidId}`;
  const saved = readSession(key);

  progress.max = checklist.length;
  for (const { input } of checklist) {
    const checked = saved?.[input.value];
    input.checked = typeof checked === 'boolean' ? checked : input.defaultChecked;
  }

  function updateProgress() {
    const pending = checklist.filter(item => !item.input.checked);
    const done = checklist.length - pending.length;
    const next = pending.find(item => item.nextTask) ?? pending[0];
    const task = next ? (next.nextTask ?? `${next.name} 준비`) : '서류 준비 완료 · 접수 확인 전';
    progress.value = done;
    progress.textContent = `${done}/${checklist.length}`;
    progressValue.textContent = `${done}/${checklist.length}개 준비`;
    nextTask.textContent = task;
    checklist.forEach(({ input, status: label, pendingStatus }) => {
      label.textContent = input.checked ? '준비 완료' : pendingStatus;
    });
    status.textContent = `${progressValue.textContent}. ${task}`;
  }

  updateProgress();
  for (const { input } of checklist) {
    input.addEventListener('change', () => {
      updateProgress();
      writeSession(key, Object.fromEntries(checklist.map(({ input: file }) => [file.value, file.checked])));
    });
  }
}

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text) node.textContent = text;
  return node;
}

function articleMeta(article) {
  const meta = element('div', 'sample-meta');
  meta.append(element('span', 'reading-category', article.category));
  if (article.date) {
    const date = element('time', '', article.date.replaceAll('-', '.'));
    date.dateTime = article.date;
    meta.append(date);
  } else {
    meta.append(element('span', '', article.author));
  }
  meta.append(element('span', 'sample-label', '예시 콘텐츠'));
  return meta;
}

function articleRow(groupId, article, placement) {
  const row = element('li');
  const link = element('a', 'reading-entry');
  link.id = `${groupId}-${placement}-${article.slug}`;
  link.href = `#${groupId}-${article.slug}`;
  link.append(articleMeta(article), element('strong', '', article.title));
  row.append(link);
  return row;
}

function readingPanel(id, title, backTitle, backTarget, backFrom = '') {
  const panel = element('section', 'sample-panel reading-panel');
  panel.id = id;
  panel.hidden = true;
  const back = element('a', 'sample-back', backTitle);
  back.href = backTarget;
  back.dataset.sampleBack = '';
  back.dataset.backFrom = backFrom;
  const heading = element('h2', 'reading-panel-title', title);
  heading.id = `${id}-title`;
  heading.tabIndex = -1;
  heading.dataset.routeHeading = '';
  panel.setAttribute('aria-labelledby', heading.id);
  panel.append(back, heading);
  return panel;
}

function mountReadingPanels() {
  const container = document.getElementById('reading-panels');
  const panels = [];

  for (const [groupId, group] of Object.entries(readingGroups)) {
    const widget = document.querySelector(`[data-reading-widget="${groupId}"] .reading-list`);
    const list = readingPanel(groupId, `${group.name} 목록`, '위젯으로 돌아가기', '#reading', `${groupId}-all-link`);
    const rows = element('ul', 'reading-list');
    list.append(rows);
    panels.push(list);

    for (const article of group.articles) {
      widget.append(articleRow(groupId, article, 'widget'));
      rows.append(articleRow(groupId, article, 'list'));
      const detail = readingPanel(`${groupId}-${article.slug}`, article.title, `${group.name} 목록으로 돌아가기`, `#${groupId}`);
      const content = element('div', 'reading-body');
      content.append(element('h3', '', article.source ? '요약' : '질문·사례'));
      for (const paragraph of article.body) content.append(element('p', '', paragraph));
      if (article.source) {
        const source = element('dl', 'reading-source');
        source.append(element('dt', '', '출처'), element('dd', '', article.source));
        content.append(source);
      }
      detail.append(articleMeta(article), content);
      panels.push(detail);
    }
  }

  container.append(...panels);
  return panels;
}

function mountSampleNavigation(panels) {
  const companyDashboardLink = document.getElementById('company-dashboard-link');
  const bidList = document.getElementById('bid-listing');
  const bidDetail = document.getElementById('bid-logistics');
  const rfp = document.getElementById('rfp-logistics');
  const rfpReturn = document.getElementById('rfp-return');
  const reading = document.getElementById('reading');
  const widgets = document.getElementById('reading-widgets');
  const readingNav = [...document.querySelectorAll('#nav-news-link, #nav-community-link')];
  const readingById = new Map(panels.map(panel => [panel.id, panel]));
  const targets = new Map([bidList, bidDetail, rfp, reading, ...panels].map(panel => [panel.id, panel]));

  function render({ restoreFocus = false } = {}) {
    const id = location.hash.slice(1);
    if (id === 'company-dashboard') {
      location.replace(companyDashboardLink.href);
      return;
    }
    const state = history.state ?? {};
    bidDetail.hidden = id !== bidDetail.id;
    bidList.hidden = !bidDetail.hidden;
    widgets.hidden = readingById.has(id);
    panels.forEach(panel => { panel.hidden = panel.id !== id; });
    for (const link of readingNav) {
      const group = link.hash.slice(1);
      if (id === group || id.startsWith(`${group}-`)) link.setAttribute('aria-current', 'location');
      else link.removeAttribute('aria-current');
    }

    rfpReturn.hidden = id !== rfp.id;
    const fromBid = state.sampleOpener === 'bid-rfp-link';
    const fromHero = state.sampleOpener === 'hero-rfp-link';
    rfpReturn.href = fromBid ? `#${bidDetail.id}` : fromHero ? '#main' : `#${bidList.id}`;
    rfpReturn.textContent = fromBid ? '공고 상세로 돌아가기' : fromHero ? '첫 화면으로 돌아가기' : '공고 목록으로 돌아가기';

    const previous = restoreFocus ? document.getElementById(state.sampleFocus ?? '') : null;
    if (previous && !previous.closest('[hidden]')) {
      previous.focus({ preventScroll: true });
      previous.scrollIntoView({ block: 'center', behavior: 'instant' });
      return;
    }
    const target = targets.get(id);
    if (target) {
      (target.querySelector('[data-route-heading]') ?? target).focus({ preventScroll: true });
      target.scrollIntoView({ block: 'start', behavior: 'instant' });
    }
  }

  document.addEventListener('click', event => {
    const link = event.target.closest('a[href^="#"]');
    if (!link || event.defaultPrevented || event.button || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    const href = link.getAttribute('href');
    const state = history.state ?? {};
    const cameFrom = link.dataset.backFrom?.split(' ').includes(state.sampleOpener);
    if (link.hasAttribute('data-sample-back') && (cameFrom || state.sampleFrom === href)) {
      event.preventDefault();
      history.back();
      return;
    }
    if (!targets.has(href.slice(1))) return;
    event.preventDefault();
    if (location.hash !== href) {
      history.replaceState({ ...state, sampleFocus: link.id }, '');
      history.pushState({ sampleFrom: location.hash, sampleOpener: link.id }, '', href);
    }
    render();
  });

  window.addEventListener('hashchange', () => render({ restoreFocus: true }));
  render();
}

export function mountOnboardingSamples(pressed) {
  mountBidFilter(pressed);
  mountRfpChecklist();
  mountSampleNavigation(mountReadingPanels());
}

