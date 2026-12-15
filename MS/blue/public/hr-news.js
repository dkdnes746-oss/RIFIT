const tabs = { law: '법령 변경', policy: '고용노동 정책', industry: '업계 뉴스' };
const topics = { wage: '임금·근로시간', dispatch: '파견·도급', safety: '산업안전', relations: '노사관계', employment: '고용지원' };
const sources = { law: '국가법령정보센터', policy: '고용노동부 정책자료', notices: '고용노동부 입법·행정예고' };
const endpoint = '/api/hr-news';
const dateLabel = value => value?.replaceAll('-', '.') || '확인 필요';

async function news(params) {
  const response = await fetch(endpoint + '?' + new URLSearchParams(params), {
    headers: { Accept: 'application/json' }, cache: 'no-store',
  });
  if (!response.ok) throw new Error(response.status === 404 ? 'missing' : 'unavailable');
  return response.json();
}

function filteredParams(raw) {
  return new URLSearchParams({
    tab: Object.hasOwn(tabs, raw.get('tab')) ? raw.get('tab') : 'law',
    ...(Object.hasOwn(topics, raw.get('topic')) && { topic: raw.get('topic') }),
    ...(raw.get('source') && { source: raw.get('source').slice(0, 75) }),
    ...(['7', '30', '90', '365'].includes(raw.get('days')) && { days: raw.get('days') }),
  });
}

export function mountHrNews({ element, readingPanel }) {
  const widget = document.querySelector('[data-reading-widget="news"]');
  const widgetRows = widget.querySelector('.reading-list');
  const widgetStatus = widget.querySelector('[data-news-widget-status]');
  const list = readingPanel('news', '인사·노무 뉴스', '위젯으로 돌아가기', '#reading', 'news-all-link nav-news-link');
  const detail = readingPanel('news-detail', '인사·노무 뉴스', '목록으로 돌아가기', '#news');
  let listKey = '';
  let next = null;
  let generation = 0;
  const tabBar = element('div', 'hr-news-tabs');
  tabBar.setAttribute('role', 'tablist');
  tabBar.setAttribute('aria-label', '뉴스 유형');
  const form = element('form', 'hr-news-filters');
  const makeSelect = (name, label, choices) => {
    const wrap = element('label', '', label);
    const select = element('select');
    select.name = name;
    for (const [value, text] of choices) select.add(new Option(text, value));
    wrap.append(select);
    return wrap;
  };
  const source = element('label', '', '출처');
  const input = element('input');
  input.name = 'source';
  input.placeholder = '기관·매체명';
  input.maxLength = 75;
  source.append(input);
  form.append(
    makeSelect('topic', '주제', [['', '전체 주제'], ...Object.entries(topics)]),
    source,
    makeSelect('days', '게시 기간', [['', '전체 기간'], ['7', '최근 7일'], ['30', '최근 30일'], ['90', '최근 90일'], ['365', '최근 1년']]),
    element('button', 'hr-news-action', '필터 적용'),
  );
  const panel = element('div', 'hr-news-results');
  panel.id = 'hr-news-results';
  panel.setAttribute('role', 'tabpanel');
  const status = element('p', 'hr-news-message');
  status.setAttribute('role', 'status');
  const sourceStatus = element('p', 'hr-news-message');
  const rows = element('ul', 'reading-list');
  const more = element('button', 'hr-news-action', '소식 더 보기');
  more.type = 'button';
  more.hidden = true;
  panel.append(sourceStatus, status, rows, more);
  list.append(tabBar, form, panel);

  const tabButtons = Object.entries(tabs).map(([key, label]) => {
    const button = element('button', 'hr-news-action', label);
    button.type = 'button';
    button.id = `hr-news-tab-${key}`;
    button.dataset.key = key;
    button.setAttribute('role', 'tab');
    button.setAttribute('aria-controls', panel.id);
    button.addEventListener('click', () => {
      const filters = filteredParams(new URLSearchParams(listKey));
      filters.set('tab', key);
      filters.delete('source');
      location.hash = `news?${filters}`;
    });
    return button;
  });
  tabBar.append(...tabButtons);
  tabBar.addEventListener('keydown', event => {
    if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) return;
    const index = tabButtons.indexOf(event.target);
    if (index < 0) return;
    event.preventDefault();
    const delta = event.key === 'ArrowLeft' ? -1 : 1;
    const nextButton = event.key === 'Home' ? tabButtons[0] : event.key === 'End' ? tabButtons.at(-1)
      : tabButtons[(index + delta + tabButtons.length) % tabButtons.length];
    // Manual activation keeps Arrow keys available without adding browser history entries.
    nextButton.focus();
  });
  form.addEventListener('submit', event => {
    event.preventDefault();
    const filters = new URLSearchParams(new FormData(form));
    filters.set('tab', new URLSearchParams(listKey).get('tab') || 'law');
    const key = filteredParams(filters).toString();
    if (key === listKey) loadList(new URLSearchParams(key));
    else location.hash = `news?${key}`;
  });

  function time(value) {
    const tag = element('time', '', dateLabel(value));
    if (value) tag.dateTime = value;
    return tag;
  }

  function meta(row, compact = false) {
    const line = element('div', 'sample-meta');
    line.append(element('span', 'reading-category', row.sourceName), time(row.postedOn));
    if (row.status) line.append(element('span', 'hr-news-badge', row.status));
    if (!compact) for (const key of row.topics ?? []) if (topics[key]) line.append(element('span', 'sample-label', topics[key]));
    return line;
  }

  function outbound(url, label) {
    if (typeof url !== 'string' || !url.startsWith('https://')) return null;
    const link = element('a', 'reading-all', label);
    link.href = url;
    link.target = '_blank';
    link.rel = 'noopener noreferrer';
    return link;
  }

  function actions(row) {
    const items = element('div', 'hr-news-links');
    const original = outbound(row.url, '원문 보기');
    const terms = outbound(row.termsUrl, '고용노동부 저작권정책');
    if (original) items.append(original);
    if (terms) items.append(terms);
    return items;
  }

  function lawDates(law) {
    const dates = element('p', 'hr-news-message');
    dates.append('공포일 ', time(law.promulgatedOn), ' · 시행일 ',
      law.clauseReview ? '조문별 확인 필요' : time(law.effectiveOn));
    return dates;
  }

  function entry(row, filters, compact = false) {
    const item = element('li', 'hr-news-item');
    const link = element('a', 'reading-entry');
    link.id = `${compact ? 'news-widget' : 'news-list'}-${row.id}`;
    link.href = '#news-detail?' + new URLSearchParams({ ...Object.fromEntries(filters), id: row.id });
    link.append(meta(row, compact), element('strong', '', row.title));
    if (!compact && row.law) link.append(lawDates(row.law));
    else if (!compact && row.kind === 'proposal') link.append(element('p', 'hr-news-message', '공포일 미확정 · 시행일 미확정'));
    item.append(link);
    if (!compact) item.append(actions(row));
    return item;
  }

  async function loadList(filters, append = false) {
    const token = ++generation;
    if (!append) {
      listKey = filters.toString();
      rows.replaceChildren();
      next = null;
      sourceStatus.textContent = '';
    }
    more.disabled = true;
    status.textContent = '소식을 불러오는 중입니다.';
    try {
      const params = new URLSearchParams(filters);
      if (append && next) params.set('cursor', next);
      const data = await news(params);
      if (token !== generation) return;
      rows.append(...data.rows.map(row => entry(row, filters)));
      next = data.next;
      const relevant = filters.get('tab') === 'law' ? ['law', 'notices']
        : filters.get('tab') === 'policy' ? ['policy', 'notices'] : [];
      sourceStatus.textContent = data.sources.filter(item => relevant.includes(item.id)).map(item => {
        const state = { failed: '수집 실패', 'no-new': '신규 소식 없음', new: '갱신됨',
          disabled: '자동 수집 미설정', 'not-configured': '갱신 기록 없음' }[item.state];
        return `${sources[item.id]} · ${state || '확인 필요'}`;
      }).join(' / ');
      status.textContent = rows.children.length ? '' : next ? '현재 페이지에 조건과 맞는 소식이 없습니다.' : '조건에 맞는 공개 소식이 없습니다.';
    } catch {
      if (token !== generation) return;
      status.textContent = '소식을 불러오지 못했습니다. 잠시 후 다시 시도하세요.';
    } finally {
      if (token === generation) {
        more.hidden = !next;
        more.disabled = false;
      }
    }
  }
  more.addEventListener('click', () => loadList(new URLSearchParams(listKey), true));

  const detailBody = element('div', 'reading-body');
  detail.append(detailBody);
  async function loadDetail(raw, filters) {
    const token = ++generation;
    detail.querySelector('.sample-back').href = `#news?${filters}`;
    const heading = detail.querySelector('h2');
    heading.textContent = '인사·노무 뉴스';
    detailBody.replaceChildren(element('p', '', '소식을 불러오는 중입니다.'));
    try {
      const { item: row } = await news({ id: raw.get('id') || '' });
      if (generation !== token) return;
      heading.textContent = row.title;
      detailBody.replaceChildren(meta(row), actions(row));
      if (row.law) {
        detailBody.append(lawDates(row.law), element('p', '', [row.law.revisionName, `공포번호 ${row.law.number}`].filter(Boolean).join(' · ')));
        if (row.law.clauses.length) {
          const clauses = element('ul', 'hr-news-clauses');
          for (const clause of row.law.clauses) {
            clauses.append(element('li', '', [clause.label, `시행 ${dateLabel(clause.effectiveOn)}`,
              clause.changedOn && `개정 ${dateLabel(clause.changedOn)}`, clause.reason].filter(Boolean).join(' · ')));
          }
          detailBody.append(element('h3', '', '관련 조문'), clauses);
        }
      } else if (row.kind === 'proposal') {
        detailBody.append(element('p', 'hr-news-message', '공포일 미확정 · 시행일 미확정'));
      }
      if (row.important) {
        const highlights = element('dl', 'hr-news-facts');
        for (const [key, label] of [['when', '언제부터'], ['who', '적용 대상'], ['practice', '실무 확인사항']]) {
          highlights.append(element('dt', '', label), element('dd', '', row.important[key] || '확인 필요'));
        }
        detailBody.append(highlights);
      }
    } catch (error) {
      if (generation !== token) return;
      detailBody.replaceChildren(element('p', '', error.message === 'missing'
        ? '공개된 소식을 찾을 수 없습니다.' : '소식을 불러오지 못했습니다. 잠시 후 다시 시도하세요.'));
    }
  }

  async function loadWidget() {
    try {
      const data = await news({ latest: '1' });
      widgetRows.replaceChildren(...data.rows.map(row => entry(row, new URLSearchParams({ tab: row.tab }), true)));
      widgetStatus.textContent = data.rows.length ? '' : '공개된 소식이 없습니다.';
    } catch {
      widgetStatus.textContent = '소식을 불러오지 못했습니다.';
    }
  }
  if ('IntersectionObserver' in window) {
    const visible = new IntersectionObserver(entries => {
      if (!entries.some(row => row.isIntersecting)) return;
      visible.disconnect();
      loadWidget();
    });
    visible.observe(widget);
  } else loadWidget();

  return {
    panels: [list, detail],
    render(route, search) {
      const raw = new URLSearchParams(search);
      const filters = filteredParams(raw);
      if (route === 'news-detail') loadDetail(raw, filters);
      else if (route === 'news') {
        for (const button of tabButtons) {
          const selected = button.dataset.key === filters.get('tab');
          button.setAttribute('aria-selected', String(selected));
          button.tabIndex = selected ? 0 : -1;
          if (selected) panel.setAttribute('aria-labelledby', button.id);
        }
        for (const key of ['topic', 'source', 'days']) form.elements[key].value = filters.get(key) || '';
        if (filters.toString() !== listKey || (!rows.children.length && !next)) loadList(filters);
      } else generation++;
    },
  };
}
