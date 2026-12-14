import { bids, categories, regions, events, cadences, matches, byStatus, matchesEvent } from './bids.js';

const element = id => document.getElementById(id);
const escapeText = value => String(value).replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[char]);
const money = new Intl.NumberFormat('ko-KR');
const narrow = matchMedia('(max-width: 819px)');
const storageKey = 'refit-procurement-preview-v1';
const main = element('main');
const filters = element('filters');
const form = element('rule-form');
const list = element('list');
const detail = element('detail');
const nav = [...document.querySelectorAll('.topbar [data-view]')];
const notice = element('notice');
const baseFilter = { query: '', category: '', region: '' };
let criteria = { ...baseFilter };
let status = 'open';
let view = 'browse';
let selected = '';
let editing = '';
let { saved, rules } = loadState();

for (const target of [filters, form]) {
  for (const category of categories) target.elements.category.add(new Option(category, category));
  for (const region of regions) target.elements.region.add(new Option(region, region));
}

function loadState() {
  try {
    const stored = JSON.parse(localStorage.getItem(storageKey) || '{}');
    const saved = Array.isArray(stored.saved) ? stored.saved.filter(id => bids.some(bid => bid.id === id)) : [];
    const rules = Array.isArray(stored.rules) ? stored.rules.filter(rule => rule && typeof rule.id === 'string' &&
      typeof rule.name === 'string' && typeof rule.query === 'string' && typeof rule.category === 'string' &&
      typeof rule.region === 'string' && Array.isArray(rule.event) && Object.hasOwn(cadences, rule.cadence)) : [];
    return { saved, rules };
  } catch {
    return { saved: [], rules: [] };
  }
}

function persist(message) {
  try {
    localStorage.setItem(storageKey, JSON.stringify({ saved, rules }));
    announce(message);
  } catch {
    announce(`${message} 브라우저 저장 공간을 사용할 수 없어 이 화면에서만 유지됩니다.`);
  }
}

function announce(message) {
  notice.hidden = false;
  notice.textContent = message;
}

function readCriteria(fields) {
  return { query: fields.query.value.trim(), category: fields.category.value, region: fields.region.value };
}

function writeCriteria(fields, values) {
  for (const key of Object.keys(baseFilter)) fields[key].value = values[key];
}

function updateCounts() {
  for (const [id, value] of [['saved-count', saved.length], ['rule-count', rules.length]]) {
    const counter = element(id);
    counter.textContent = value;
    counter.hidden = value === 0;
  }
}

function dateLabel(iso) {
  return `${iso.slice(5, 7)}.${iso.slice(8, 10)}`;
}

function budgetLabel(value) {
  return value == null ? '미공개' : `${money.format(value)}원`;
}

function badge(text, type = '') {
  return `<span class="badge ${type}">${text}</span>`;
}

function bidBadges(bid) {
  let label = bid.closed ? badge('마감', 'closed') : badge(bid.deadline <= 3 ? `D-${bid.deadline}` : '접수 중', bid.deadline <= 3 ? 'urgent' : '');
  if (bid.change) label += badge('정정공고', 'corrected');
  return label;
}

function renderRow(bid) {
  const marked = saved.includes(bid.id);
  return `<li class="bid-item">
    <button class="bid-open" type="button" data-bid="${bid.id}" aria-pressed="${selected === bid.id}" aria-label="${escapeText(bid.title)} 상세 보기" aria-describedby="${bid.id}-status ${bid.id}-meta ${bid.id}-schedule">
      <span class="row-main"><span class="row-labels" id="${bid.id}-status">${bidBadges(bid)}</span><strong class="row-title">${bid.title}</strong><span class="row-meta" id="${bid.id}-meta"><span>${bid.org}</span><span>${bid.category} · ${bid.region}</span></span></span>
      <span class="row-side" id="${bid.id}-schedule"><time datetime="${bid.deadlineDate}">${dateLabel(bid.deadlineDate)} ${bid.time} 마감</time><span>${budgetLabel(bid.budget)}</span></span>
    </button>
    <button class="bookmark" type="button" data-save="${bid.id}" aria-pressed="${marked}" aria-label="${escapeText(bid.title)} 관심 공고" title="${marked ? '관심 공고 해제' : '관심 공고 저장'}">
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 20V5a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v15l-6-4.2Z"/></svg>
    </button>
  </li>`;
}

function renderDetail(bid) {
  if (!bid) {
    detail.innerHTML = '<div class="empty"><h2>공고 상세</h2><p>목록에 공고가 있으면 과업, 참가 자격과 마감일을 여기서 확인할 수 있습니다.</p></div>';
    return;
  }
  const marked = saved.includes(bid.id);
  detail.innerHTML = `<div class="detail-content">
    <button class="button mobile-back" type="button" data-back>공고 목록으로</button>
    <div class="row-labels">${bidBadges(bid)}${badge('샘플 공고')}</div>
    <h2 class="detail-heading" id="detail-heading" tabindex="-1">${bid.title}</h2>
    <p class="detail-org">${bid.org} · ${bid.category}</p>
    <dl class="detail-docs">
      <div><dt>투찰 마감 · 한국시간</dt><dd><time datetime="${bid.deadlineDate}">${dateLabel(bid.deadlineDate)} ${bid.time}</time></dd></div>
      <div><dt>배정예산</dt><dd>${budgetLabel(bid.budget)}</dd></div>
      <div><dt>참가 가능 지역</dt><dd>${bid.region}</dd></div>
      <div><dt>공고번호·차수</dt><dd>${bid.id} / ${bid.round || '00'}</dd></div>
    </dl>
    <div class="detail-block"><h3>과업 범위</h3><p>${bid.scope}</p></div>
    <div class="detail-block"><h3>참가 자격</h3><p>${bid.eligibility}</p></div>
    ${bid.change ? `<div class="detail-block change"><h3>정정 내용</h3><p>${bid.change}</p></div>` : ''}
    <div class="detail-actions">
      <button class="button" type="button" data-detail-save="${bid.id}" aria-pressed="${marked}">${marked ? '관심 공고 저장됨' : '관심 공고 저장'}</button>
      <button class="button primary" type="button" data-similar="${bid.id}">유사 공고 알림</button>
    </div>
  </div>`;
}

function renderBrowse() {
  const visible = view === 'saved' ? bids.filter(bid => saved.includes(bid.id)) :
    bids.filter(bid => byStatus(bid, status) && matches(bid, criteria));
  const sort = element('sort').value;
  visible.sort((a, b) => {
    if (sort === 'new') return b.postedDate.localeCompare(a.postedDate) || a.deadlineDate.localeCompare(b.deadlineDate);
    if (sort === 'budget') return (b.budget ?? -1) - (a.budget ?? -1);
    return Number(a.closed) - Number(b.closed) || a.deadlineDate.localeCompare(b.deadlineDate);
  });
  const active = visible.find(bid => bid.id === selected) || visible[0];
  selected = active?.id || '';
  element('result-count').textContent = `${visible.length}건`;
  element('list-title').textContent = view === 'saved' ? '저장한 공고' : '공고 목록';
  list.innerHTML = visible.map(renderRow).join('');
  list.hidden = !visible.length;
  element('list-empty').hidden = Boolean(visible.length);
  if (!visible.length) {
    element('list-empty').innerHTML = view === 'saved' ? '<p>저장한 공고가 없습니다. 목록에서 관심 공고로 저장해 보세요.</p><button class="button" type="button" data-empty="browse">공고 둘러보기</button>' : '<p>조건에 맞는 공고가 없습니다. 검색어나 필터를 바꿔 보세요.</p><button class="button" type="button" data-empty="reset">검색 조건 초기화</button>';
  }
  renderDetail(active);
}

function resetFilters() {
  criteria = { ...baseFilter };
  writeCriteria(filters.elements, criteria);
  setStatus('open');
}

function setStatus(next) {
  status = next;
  element('status-filters').querySelectorAll('button').forEach(button => {
    button.setAttribute('aria-pressed', String(button.dataset.status === status));
  });
  renderBrowse();
}

function switchView(next, focus = true) {
  notice.hidden = true;
  view = next;
  main.dataset.view = view;
  delete main.dataset.mobileDetail;
  nav.forEach(button => {
    if (button.dataset.view === view) button.setAttribute('aria-current', 'page');
    else button.removeAttribute('aria-current');
  });
  const copy = {
    browse: ['나라장터 입찰공고', 'BPO 용역 공고를 찾고, 관심 조건에 맞는 새 공고와 변경 사항을 확인하세요.'],
    saved: ['관심 공고', '저장한 공고의 마감과 정정 내용을 다시 확인하세요.'],
    alerts: ['입찰 알림', '업무 분야와 참가 가능 지역을 정해 신규·정정·마감 알림을 모아보세요.'],
  }[next];
  element('page-title').textContent = copy[0];
  element('page-description').textContent = copy[1];
  element('browse-panel').hidden = view === 'alerts';
  element('alerts-panel').hidden = view !== 'alerts';
  filters.hidden = view !== 'browse';
  element('status-filters').hidden = view !== 'browse';
  if (view === 'alerts') renderAlerts();
  else renderBrowse();
  if (focus) element('page-title').focus();
}

function openBid(id, fromInbox = false) {
  const bid = bids.find(item => item.id === id);
  if (!bid) return;
  selected = id;
  if (fromInbox) {
    criteria = { ...baseFilter };
    writeCriteria(filters.elements, criteria);
    switchView('browse', false);
    selected = id;
    setStatus('all');
  } else {
    list.querySelectorAll('[data-bid]').forEach(button => button.setAttribute('aria-pressed', String(button.dataset.bid === id)));
    renderDetail(bid);
  }
  if (narrow.matches) main.dataset.mobileDetail = '';
  element('detail-heading').focus();
}

function toggleSaved(id, fromDetail) {
  const bid = bids.find(item => item.id === id);
  const marked = saved.includes(id);
  saved = marked ? saved.filter(item => item !== id) : [...saved, id];
  if (view === 'saved' && marked) delete main.dataset.mobileDetail;
  persist(marked ? '관심 공고에서 해제했습니다.' : '관심 공고에 저장했습니다.');
  updateCounts();
  renderBrowse();
  if (fromDetail && selected === id) detail.querySelector('[data-detail-save]').focus({ preventScroll: true });
  else if (list.querySelector(`[data-save="${bid.id}"]`)) list.querySelector(`[data-save="${bid.id}"]`).focus({ preventScroll: true });
  else if (selected) list.querySelector(`[data-bid="${selected}"]`).focus();
  else element('list-empty').querySelector('button')?.focus();
}

function readEvents() {
  return new FormData(form).getAll('event');
}

function updateMatching() {
  const options = readCriteria(form.elements);
  const eventTypes = readEvents();
  const count = bids.filter(bid => matches(bid, options) && eventTypes.some(event => matchesEvent(bid, event))).length;
  element('matching-count').textContent = `현재 일치하는 샘플 공고 ${count}건`;
  if (eventTypes.length) element('event-error').hidden = true;
}

function openRule(options, rule = null) {
  if (view !== 'alerts') switchView('alerts', false);
  form.reset();
  editing = rule?.id || '';
  element('form-heading').textContent = rule ? '알림 조건 수정' : '새 알림 조건';
  form.elements.name.value = rule?.name || '';
  form.elements.cadence.value = rule?.cadence || 'on-event';
  writeCriteria(form.elements, rule || options);
  if (rule) for (const input of form.querySelectorAll('[name="event"]')) input.checked = rule.event.includes(input.value);
  form.hidden = false;
  element('event-error').hidden = true;
  form.elements.name.setCustomValidity('');
  updateMatching();
  element('form-heading').focus();
}

function matchingAlerts() {
  const alerts = new Map();
  for (const rule of rules.filter(rule => rule.enabled)) {
    for (const bid of bids.filter(bid => matches(bid, rule))) {
      for (const event of rule.event.filter(event => Object.hasOwn(events, event) && matchesEvent(bid, event))) {
        const key = `${bid.id}:${event}`;
        if (!alerts.has(key)) alerts.set(key, { bid, event, rules: [] });
        alerts.get(key).rules.push(rule.name);
      }
    }
  }
  return [...alerts.values()].sort((a, b) => a.bid.deadline - b.bid.deadline);
}

function renderAlerts() {
  element('alert-rule-count').textContent = `${rules.length}개`;
  element('rules').innerHTML = rules.length ? `<ul class="rule-list">${rules.map(rule => `<li class="rule-item" data-rule="${escapeText(rule.id)}">
    <div class="rule-title"><h3>${escapeText(rule.name)}</h3>${badge(rule.enabled ? '켜짐' : '일시정지', rule.enabled ? 'corrected' : 'closed')}</div>
    <p>${escapeText(rule.category || '전체 분야')} · ${escapeText(rule.region || '전체 지역')}${rule.query ? ` · 검색어 ${escapeText(rule.query)}` : ''}</p>
    <p>${rule.event.map(event => events[event]).filter(Boolean).join(' · ')} · ${cadences[rule.cadence]}</p>
    <div class="rule-actions"><button class="button" type="button" data-rule-action="toggle">${rule.enabled ? '일시정지' : '다시 켜기'}</button><button class="button" type="button" data-rule-action="edit">조건 수정</button><button class="button text" type="button" data-rule-action="remove">삭제</button></div>
  </li>`).join('')}</ul>` : '<div class="empty"><p>저장한 조건이 없습니다. 맞춤 알림을 만들어 관련 용역 공고를 놓치지 마세요.</p></div>';
  const alerts = matchingAlerts();
  element('inbox-count').textContent = `${alerts.length}건`;
  element('inbox').innerHTML = alerts.length ? `<ul class="inbox-list">${alerts.map(({ bid, event, rules }) => `<li class="alert-item">
    ${badge(event === 'soon' ? `마감 D-${bid.deadline}` : events[event], event === 'soon' ? 'urgent' : 'corrected')}
    <button type="button" data-inbox-bid="${bid.id}">${bid.title}</button>
    <p>${rules.map(escapeText).join(' · ')}</p>
  </li>`).join('')}</ul>` : '<div class="empty"><p>켜진 조건에 맞는 샘플 알림이 아직 없습니다.</p></div>';
}

function closeRule() {
  form.hidden = true;
  editing = '';
}

function closeMobileDetail() {
  delete main.dataset.mobileDetail;
  list.querySelector(`[data-bid="${selected}"]`)?.focus();
}

nav.forEach(button => button.addEventListener('click', () => switchView(button.dataset.view)));
element('add-rule').addEventListener('click', () => openRule(view === 'browse' ? readCriteria(filters.elements) : baseFilter));
element('reset-filters').addEventListener('click', resetFilters);
element('sort').addEventListener('change', renderBrowse);
filters.addEventListener('submit', event => {
  event.preventDefault();
  criteria = readCriteria(filters.elements);
  renderBrowse();
});
filters.addEventListener('change', () => {
  criteria = readCriteria(filters.elements);
  renderBrowse();
});
element('status-filters').addEventListener('click', event => {
  const button = event.target.closest('[data-status]');
  if (button) setStatus(button.dataset.status);
});
list.addEventListener('click', event => {
  const selectButton = event.target.closest('[data-bid]');
  const saveButton = event.target.closest('[data-save]');
  if (selectButton) openBid(selectButton.dataset.bid);
  if (saveButton) toggleSaved(saveButton.dataset.save, false);
});
detail.addEventListener('click', event => {
  const button = event.target.closest('button');
  if (!button) return;
  const { back, detailSave, similar } = button.dataset;
  if (back !== undefined) closeMobileDetail();
  if (detailSave) toggleSaved(detailSave, true);
  if (similar) {
    const bid = bids.find(item => item.id === similar);
    openRule({ ...baseFilter, category: bid.category, region: bid.region === '전국' ? '' : bid.region });
  }
});
element('list-empty').addEventListener('click', event => {
  if (event.target.dataset.empty === 'browse') switchView('browse');
  if (event.target.dataset.empty === 'reset') {
    resetFilters();
    filters.elements.query.focus();
  }
});
element('inbox').addEventListener('click', event => {
  const button = event.target.closest('[data-inbox-bid]');
  if (button) openBid(button.dataset.inboxBid, true);
});
element('cancel-rule').addEventListener('click', () => {
  closeRule();
  element('add-rule').focus();
});
form.addEventListener('input', event => {
  if (event.target === form.elements.name) form.elements.name.setCustomValidity('');
  updateMatching();
});
form.addEventListener('submit', event => {
  event.preventDefault();
  const name = form.elements.name.value.trim();
  if (!name) {
    form.elements.name.setCustomValidity('알림 이름을 입력하세요.');
    form.elements.name.reportValidity();
    return;
  }
  const eventTypes = readEvents();
  if (!eventTypes.length) {
    element('event-error').hidden = false;
    form.querySelector('[name="event"]').focus();
    return;
  }
  const previous = rules.find(rule => rule.id === editing);
  const rule = { ...readCriteria(form.elements), id: previous?.id || crypto.randomUUID(), name,
    event: eventTypes, cadence: form.elements.cadence.value, enabled: previous?.enabled ?? true };
  rules = previous ? rules.map(item => item.id === rule.id ? rule : item) : [...rules, rule];
  closeRule();
  persist('알림 조건을 저장했습니다. 알림함에서 샘플을 확인할 수 있습니다.');
  renderAlerts();
  updateCounts();
  element('rule-heading').focus();
});
element('rules').addEventListener('click', event => {
  const button = event.target.closest('[data-rule-action]');
  if (!button) return;
  const rule = rules.find(item => item.id === button.closest('[data-rule]').dataset.rule);
  if (button.dataset.ruleAction === 'edit') {
    openRule(baseFilter, rule);
    return;
  }
  if (button.dataset.ruleAction === 'remove') {
    rules = rules.filter(item => item.id !== rule.id);
    if (editing === rule.id) closeRule();
    persist('알림 조건을 삭제했습니다.');
  } else {
    rule.enabled = !rule.enabled;
    persist(rule.enabled ? '알림 조건을 다시 켰습니다.' : '알림 조건을 일시정지했습니다.');
  }
  renderAlerts();
  updateCounts();
  element('rules').querySelector(`[data-rule="${CSS.escape(rule.id)}"] [data-rule-action="toggle"]`)?.focus();
  if (button.dataset.ruleAction === 'remove') element('add-rule').focus();
});

updateCounts();
const requestedView = new URLSearchParams(location.search).get('view');
const initialView = nav.find(button => button.dataset.view === requestedView)?.dataset.view ?? 'browse';
switchView(initialView, false);
