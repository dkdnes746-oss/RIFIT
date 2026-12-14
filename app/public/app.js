const main = document.querySelector("#main");
const embeddedCatalog = document.querySelector("#embedded-catalog");
const demo = Boolean(embeddedCatalog);
const pageUrl = demo ? new URL(location.hash.slice(1) || "/", "https://rifit.invalid") : location;
const path = pageUrl.pathname.replace(/\/+$/, "") || "/";
const params = new URLSearchParams(pageUrl.search);
const flow = path.startsWith("/companies") ? "companies" : "bids";
let pilot;

if (demo) {
  document.addEventListener("click", (event) => {
    const href = event.target.closest("a")?.getAttribute("href");
    if (href === "#main") {
      event.preventDefault();
      main.focus();
    } else if (href?.startsWith("/")) {
      event.preventDefault();
      location.hash = href;
    }
  });
  window.addEventListener("hashchange", () => location.reload());
}

const drawings = {
  bookmark: '<path d="M6 21V5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v16l-6-4-6 4Z"/>',
  download: '<path d="M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4"/>',
  arrow: '<path d="M5 12h14m-6-6 6 6-6 6"/>',
  back: '<path d="M19 12H5m6 6-6-6 6-6"/>',
  search: '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4 4"/>',
  pin: '<path d="M20 10c0 5-8 11-8 11S4 15 4 10a8 8 0 1 1 16 0Z"/><circle cx="12" cy="10" r="2.5"/>',
  people: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2m20 0v-2a4 4 0 0 0-3-3.9M16 3.1a4 4 0 0 1 0 7.8"/><circle cx="9" cy="7" r="4"/>',
  calendar: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 10h18"/>',
  building: '<path d="M3 21h18M6 21V5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v16M10 7h4m-4 4h4m-4 4h4m-3 6v-3h2v3"/>',
  check: '<path d="m5 12 4 4L19 6"/>',
  chevron: '<path d="m9 18 6-6-6-6"/>',
  reset: '<path d="M3 11a9 9 0 1 1 2.5 7M3 4v7h7"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5m0-8v.1"/>',
  briefcase: '<rect x="3" y="7" width="18" height="14" rx="2"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2M3 13h18m-9-1v3"/>',
};

const icon = (name, size = 18) => `<svg class="icon" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${drawings[name]}</svg>`;
const escape = (value) => String(value).replace(/[&<>"']/g, (char) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
})[char]);

function getSession() {
  const create = () => Array.from(crypto.getRandomValues(new Uint8Array(16)), (byte) => byte.toString(16).padStart(2, "0")).join("");
  try {
    const session = sessionStorage.getItem("rifit-session") || create();
    sessionStorage.setItem("rifit-session", session);
    return session;
  } catch {
    return create();
  }
}

const session = getSession();
const tracked = new Set();

function track(event, section) {
  if (demo) return;
  const key = `${event}:${section}`;
  if (tracked.has(key)) return;
  tracked.add(key);
  const body = JSON.stringify({ session, event, flow: section });
  if (navigator.sendBeacon?.("/api/events", new Blob([body], { type: "application/json" }))) return;
  fetch("/api/events", { method: "POST", headers: { "Content-Type": "application/json" }, body, keepalive: true }).catch(() => {});
}

const formatKoreanDay = new Intl.DateTimeFormat("en-CA", {
  timeZone: "Asia/Seoul", year: "numeric", month: "2-digit", day: "2-digit",
});
const sampleDay = formatKoreanDay.formatToParts(new Date());
const datePart = (part) => Number(sampleDay.find(({ type }) => type === part).value);

function dueDate(offset) {
  const date = new Date(Date.UTC(datePart("year"), datePart("month") - 1, datePart("day") + offset));
  const [year, month, day] = date.toISOString().slice(0, 10).split("-");
  return `${year}.${month}.${day}`;
}

function deadlineBadge(days) {
  if (days < 0) return '<span class="badge closed">마감</span>';
  return `<span class="badge ${days <= 3 ? "urgent" : "active"}" aria-label="${days === 0 ? "오늘 마감" : `마감까지 ${days}일`}">${days === 0 ? "D-DAY" : `D-${days}`}</span>`;
}

const categoryClass = { "물류센터": "logistics", "제조공장": "manufacturing", "F&B": "food", "인력파견": "staffing" };
const categoryBadge = (category) => `<span class="badge category ${categoryClass[category]}">${escape(category)}</span>`;
const sampleBadge = '<span class="badge sample-badge"><span></span>샘플 데이터</span>';
const reissueBadge = '<span class="badge reissue-badge">재공고</span>';
const options = (items, empty) => `<option value="">${empty}</option>${items.map((item) => `<option value="${escape(item)}">${escape(item)}</option>`).join("")}`;

const bidViews = {
  "": { label: "전체", matches: () => true },
  open: { label: "접수 중", matches: (bid) => bid.deadlineOffset >= 0 },
  urgent: { label: "3일 내 마감", matches: (bid) => bid.deadlineOffset >= 0 && bid.deadlineOffset <= 3 },
  reissued: { label: "접수 중인 재공고", matches: (bid) => Boolean(bid.previousBidId) && bid.deadlineOffset >= 0 },
  saved: { label: "찜한 공고", matches: (bid) => pilot.isBookmarked(bid.id) },
  closed: { label: "마감", matches: (bid) => bid.deadlineOffset < 0 },
};

function home(data) {
  const bid = data.bids[0];
  const company = data.companies[0];
  main.innerHTML = `<section class="landing" id="company-intro" aria-labelledby="hero-title">
    <div class="shell landing-grid">
      <div class="landing-intro">
        <h1 id="hero-title" lang="en">BPO Partners &amp; <em>Bid Opportunities</em></h1>
        <p class="landing-description">운영사의 전문 분야와 사업 사례를 살펴보고, 민간 입찰의 참가 자격과 마감일을 확인하세요.</p>
      </div>
      <div class="role-grid" aria-label="기업 유형별 접속">
        <a class="role-card buyer-card" href="/companies?role=buyer" data-home-cta="companies">
          <span class="role-icon">${icon("building", 23)}</span>
          <div><span class="role-caption" lang="en">For Buyers</span><h2>BPO 운영사 찾기</h2><p>분야와 지역으로 검색하고 유사 사업의 운영 사례를 확인하세요.</p></div>
          <span class="role-arrow">${icon("arrow", 20)}</span>
        </a>
        <a class="role-card supplier-card" href="/bids?role=supplier" data-home-cta="bids">
          <span class="role-icon">${icon("briefcase", 23)}</span>
          <div><span class="role-caption" lang="en">For Service Providers</span><h2>입찰공고 찾기</h2><p>업무 범위와 참가 자격을 살펴보고 관심 공고를 저장하세요.</p></div>
          <span class="role-arrow">${icon("arrow", 20)}</span>
        </a>
      </div>
      <nav class="home-bid-shortcuts" aria-label="입찰공고 빠른 보기">
        <a href="/bids?role=supplier&amp;status=urgent" data-home-cta="bids">${icon("calendar", 17)} 3일 내 마감 공고</a>
        <a href="/bids?role=supplier&amp;status=reissued" data-home-cta="bids">${icon("reset", 17)} 접수 중인 재공고</a>
      </nav>
    </div>
  </section>
  <section class="shell landing-section" aria-labelledby="landing-process">
    <h2 id="landing-process" lang="en">Bid Preparation</h2>
    <ol class="landing-steps">
      <li><h3>분야와 지역으로 검색</h3><p>운영 분야와 지역을 선택해 검토할 업체나 공고를 찾습니다.</p></li>
      <li><h3>운영 사례와 참가 자격 확인</h3><p>운영사의 유사 사업 사례를 살펴보고, 공고별 참가 자격을 점검합니다.</p></li>
      <li><h3>제안서 준비</h3><p>실무 양식에 운영 인력, 추진 일정, 제출 서류를 정리합니다.</p></li>
    </ol>
  </section>
  <section class="shell landing-section" aria-labelledby="landing-preview">
    <div class="landing-section-title"><h2 id="landing-preview" lang="en">Bids &amp; Partner Profiles</h2>${sampleBadge}</div>
    <div class="product-preview">
      <div class="preview-canvas">
        <a class="preview-card" href="${detailUrl("bids", bid.id)}">
          <div class="preview-card-top"><span class="preview-symbol">${icon("briefcase", 19)}</span><span>민간 입찰공고</span>${deadlineBadge(bid.deadlineOffset)}</div>
          <h3>${escape(bid.title)}</h3>
          <p>${icon("pin", 14)} ${escape(bid.location)} <span>·</span> ${bid.headcount}명 규모</p>
        </a>
        <a class="preview-card" href="${detailUrl("companies", company.id)}">
          <div class="preview-card-top"><span class="preview-symbol">${icon("building", 19)}</span><span>BPO 운영사</span>${categoryBadge(company.category)}</div>
          <h3>${escape(company.name)}</h3>
          <p>주력 분야 <span>·</span> ${company.jobs.slice(0, 2).map(escape).join(" / ")}</p>
        </a>
      </div>
    </div>
  </section>
  <section class="shell landing-section" aria-labelledby="landing-tools">
    <h2 id="landing-tools" lang="en">Resources &amp; Tools</h2>
    <div class="tool-links">
      <a href="/resources?tab=forms"><span class="preview-symbol">${icon("download", 20)}</span><span><strong lang="en">Resource Library</strong><small>체크리스트와 제안서 양식</small></span>${icon("chevron", 17)}</a>
      <a href="/community"><span class="preview-symbol">${icon("people", 20)}</span><span><strong lang="en">Community</strong><small>입찰 관련 질문과 실무 경험 공유</small></span>${icon("chevron", 17)}</a>
      <a href="/proposals"><span class="preview-symbol">${icon("briefcase", 20)}</span><span><strong lang="en">Proposal Center</strong><small>제안서 제출·검토 절차 체험</small></span>${icon("chevron", 17)}</a>
    </div>
  </section>
  <section class="shell landing-section" aria-labelledby="landing-faq">
    <h2 id="landing-faq" lang="en">FAQ</h2>
    <div class="landing-faq">
      <details><summary>어떤 분야를 검색할 수 있나요?</summary><p>물류센터, 제조공장, F&amp;B, 인력파견 분야를 둘러볼 수 있습니다. 목록에서 분야와 지역을 선택해 검색 범위를 좁히세요.</p></details>
      <details><summary>현재 공고에 실제로 지원할 수 있나요?</summary><p>현재 공고와 운영사 정보는 샘플 데이터입니다. 제안서 메뉴에서 제출 절차를 체험할 수 있습니다.</p></details>
      <details><summary>저장한 공고는 어디에서 관리하나요?</summary><p>관심 공고는 사용 중인 브라우저에 저장됩니다. 마이페이지나 입찰 목록의 ‘찜한 공고’에서 확인하고 해제할 수 있습니다.</p></details>
      <details><summary>사전 신청 후 어떤 안내를 받나요?</summary><p>관심 기능이 준비되면 등록한 이메일로 출시 소식을 안내합니다.</p></details>
    </div>
  </section>
  <section class="shell landing-section landing-signup" aria-labelledby="landing-signup">
    <div>
      <h2 id="landing-signup" lang="en">Launch Updates</h2>
      <p class="landing-section-description">입찰공고 또는 BPO 운영사 탐색을 선택하면 출시 소식을 이메일로 받으실 수 있습니다.</p>
    </div>
    <a class="button primary" href="${applicationLink("header")}">사전 신청하기 ${icon("arrow", 18)}</a>
  </section>`;
  main.addEventListener("click", (event) => {
    const cta = event.target.closest("[data-home-cta]");
    if (cta) track("home_cta", cta.dataset.homeCta);
  });
  track("home_view", "home");
}

function filters(data, type) {
  const isBid = type === "bids";
  return `<form id="filters" class="search-panel ${isBid ? "" : "company-filters"}" role="search" aria-label="${isBid ? "입찰공고 검색" : "BPO 업체 검색"}">
    <label class="search-field">
      ${icon("search", 20)}<span class="sr-only">검색어</span>
      <input name="q" maxlength="100" type="search" placeholder="${isBid ? "공고명, 발주처 또는 키워드 검색" : "업체명 또는 운영 직군 검색"}">
    </label>
    <div class="select-filters">
      <select name="category" aria-label="분야">${options(data.categories, "전체 분야")}</select>
      <select name="region" aria-label="지역">${options(data.regions, "전체 지역")}</select>
      ${isBid ? `<select name="size" aria-label="운영 규모">
        <option value="">운영 규모</option><option value="small">20명 미만</option><option value="medium">20–49명</option><option value="large">50명 이상</option>
      </select>
      <select name="sort" aria-label="공고 정렬">
        <option value="">마감 가까운 순</option><option value="headcount">운영 규모 큰 순</option>
      </select>
      <input type="hidden" name="status">` : ""}
    </div>
  </form>`;
}

function detailUrl(type, id, query) {
  const selected = query?.toString();
  const ref = `/${type}${selected ? `?${selected}` : ""}`;
  return `/${type}/${encodeURIComponent(id)}?${new URLSearchParams({ ref })}`;
}

function bidCard(bid, query) {
  return `<article class="bid-result"><a class="result-card bid-card" href="${detailUrl("bids", bid.id, query)}">
    <div class="card-top"><div class="bid-card-tags">${categoryBadge(bid.category)}${bid.previousBidId ? reissueBadge : ""}</div>${deadlineBadge(bid.deadlineOffset)}</div>
    <div class="card-main">
      <h3>${escape(bid.title)}</h3>
      <p class="issuer">${icon("building", 15)}${escape(bid.issuer)}</p>
      <div class="card-meta">
        <span>${icon("pin", 15)}${escape(bid.location)}</span>
        <span>${icon("people", 15)}${bid.headcount}명</span>
      </div>
    </div>
    <div class="card-bottom"><span>${icon("calendar", 16)} ${dueDate(bid.deadlineOffset)} 마감</span>${icon("arrow", 18)}</div>
  </a>${pilot.bookmark(bid.id, true)}</article>`;
}

function companyCard(company, query) {
  return `<a class="result-card company-card" href="${detailUrl("companies", company.id, query)}">
    <div class="card-top">${categoryBadge(company.category)}<span class="company-mark ${categoryClass[company.category]}">${escape(company.initial)}</span></div>
    <div class="card-main">
      <h3>${escape(company.name)}</h3>
      <p>${escape(company.description)}</p><p><strong>주력 분야</strong> · ${company.jobs.map(escape).join(" · ")}</p>
      <div class="card-meta">
        <span>${icon("pin", 15)}${company.regions.map(escape).join(" · ")}</span>
        <span>${icon("people", 15)}${company.headcount === null ? "미공개" : `${company.headcount}명`}</span>
      </div>
    </div>
    <div class="card-bottom"><span>업체 상세 보기</span>${icon("arrow", 18)}</div>
  </a>`;
}

function listing(data, type) {
  const isBid = type === "bids";
  const title = isBid ? "입찰공고" : "BPO 업체";
  main.innerHTML = `<section class="shell listing inner-listing" aria-labelledby="listing-title">
      <div class="catalog-heading">
        <div class="section-heading">
          <div class="section-title"><h1 id="listing-title">${title}</h1>${sampleBadge}</div>
          <p>${isBid ? "민간 BPO 공고를 분야와 지역으로 좁히고, 마감 일정과 참가 자격을 확인하세요." : "전문 분야와 운영 지역에 맞는 아웃소싱 업체를 찾아보세요."}</p>
        </div>
        <div class="catalog-actions">
          ${isBid ? pilot.premiumLink("alerts", "", "알림 서비스") : ""}
          ${pilot.premiumLink(type)}
          ${isBid ? '<a class="button outline" href="/proposals">제안서</a>' : ""}
        </div>
      </div>
      ${filters(data, type)}
      ${isBid ? `<div class="bid-views" role="group" aria-label="공고 빠른 필터">
        ${Object.entries(bidViews).map(([value, { label }]) => `<button type="button" data-bid-view="${value}" aria-pressed="false" aria-controls="results">${label} <span data-view-count></span></button>`).join("")}
      </div>` : ""}
      <h2 class="sr-only">검색 결과</h2>
      <div class="results-bar">
        <p id="count" role="status"></p>
        <button class="text-button reset-button" type="button" data-reset>${icon("reset", 15)} 필터 초기화</button>
      </div>
      <div class="result-grid" id="results"></div>
      ${isBid ? pilot.status : ""}
      <div class="listing-action"><a class="button outline" id="list-apply" href="/apply">사전 신청 ${icon("arrow", 17)}</a></div>
    </section>`;

  const form = main.querySelector("#filters");
  const resultGrid = main.querySelector("#results");
  const viewButtons = [...main.querySelectorAll("[data-bid-view]")];
  for (const input of form.elements) {
    const value = params.get(input.name);
    if (value && (input.type !== "select-one" || Array.from(input.options).some((option) => option.value === value))) {
      input.value = value.slice(0, 100);
    }
  }
  if (isBid && !Object.hasOwn(bidViews, form.elements.status.value)) form.elements.status.value = "";

  function showResults(updateUrl = false) {
    const values = new FormData(form);
    const query = values.get("q").trim();
    const category = values.get("category");
    const region = values.get("region");
    const size = values.get("size");
    const status = values.get("status");
    const words = query.toLowerCase().split(/\s+/);
    const matching = data[type].filter((item) => {
      const terms = isBid ? [item.title, item.issuer, item.location, item.scope] : [item.name, item.description, ...item.jobs];
      const keywords = [...terms, item.category].join(" ").toLowerCase();
      const matchesSize = !size || (size === "small" && item.headcount < 20)
        || (size === "medium" && item.headcount >= 20 && item.headcount < 50)
        || (size === "large" && item.headcount >= 50);
      return words.every((word) => keywords.includes(word))
        && (!category || item.category === category)
        && (!region || (isBid ? item.region === region : item.regions.includes(region)))
        && matchesSize;
    });
    let items = matching;
    if (isBid) {
      for (const button of viewButtons) {
        const view = button.dataset.bidView;
        button.setAttribute("aria-pressed", String(view === status));
        button.querySelector("[data-view-count]").textContent = matching.filter(bidViews[view].matches).length;
      }
      items = matching.filter(bidViews[status].matches);
      const byHeadcount = values.get("sort") === "headcount";
      items.sort((a, b) => (byHeadcount ? b.headcount - a.headcount : 0)
        || (a.deadlineOffset < 0) - (b.deadlineOffset < 0) || a.deadlineOffset - b.deadlineOffset);
    }

    const selected = new URLSearchParams([...values].filter(([, value]) => value.trim()));
    main.querySelector("#list-apply").href = applicationLink(`${type}-list`, category, region);
    if (updateUrl) history.replaceState(null, "", `${demo ? "#" : ""}${path}${selected.size ? `?${selected}` : ""}`);
    main.querySelector("#count").innerHTML = `총 <strong>${items.length}</strong>건`;
    resultGrid.innerHTML = items.length
      ? items.map((item) => (isBid ? bidCard(item, selected) : companyCard(item, selected))).join("")
      : `<div class="empty">
        <span class="empty-icon">${icon("search", 25)}</span>
        <h3>검색 결과가 없습니다</h3>
        <p>${status === "saved" ? "공고에서 찜 버튼을 누르면 이 목록에 표시됩니다. 다른 분야나 지역을 선택해 보세요." : "검색어를 다시 입력하거나 필터를 초기화해 주세요."}</p>
        <button class="button outline" type="button" data-reset>필터 초기화</button>
      </div>`;
  }

  form.addEventListener("input", () => showResults(true));
  form.addEventListener("submit", (event) => {
    event.preventDefault();
    showResults(true);
  });
  for (const button of viewButtons) {
    button.addEventListener("click", () => {
      form.elements.status.value = button.dataset.bidView;
      showResults(true);
    });
  }
  main.addEventListener("click", (event) => {
    if (!event.target.closest("[data-reset]")) return;
    form.reset();
    if (isBid) form.elements.status.value = "";
    showResults(true);
    form.elements.q.focus();
  });
  if (isBid) pilot.useBookmarks((button) => {
    showResults();
    const bookmarks = [...resultGrid.querySelectorAll("[data-favorite]")];
    const activeView = viewButtons.find((control) => control.dataset.bidView === form.elements.status.value);
    (bookmarks.find((control) => control.dataset.favorite === button.dataset.favorite) ?? bookmarks[0] ?? activeView).focus();
  });
  showResults();
  track("catalog_entry", type);
}

function returnToList(type) {
  const ref = params.get("ref");
  if (ref && (ref === "/" || ref.startsWith("/?") || ref === `/${type}` || ref.startsWith(`/${type}?`))) return escape(ref);
  return `/${type}`;
}

function applicationLink(source, category = "", region = "") {
  return `/apply?${new URLSearchParams({ source, category, region })}`;
}

function detailHeader(type, category, title, subtitle) {
  return `<a class="back-link" href="${returnToList(type)}">${icon("back", 17)} ${type === "bids" ? "입찰공고 목록" : "BPO 업체 목록"}</a>
    <div class="detail-head">
      <div class="tag-line">${categoryBadge(category)}${sampleBadge}</div>
      <h1>${escape(title)}</h1>
      <p>${escape(subtitle)}</p>
    </div>`;
}

const rows = (fields) => fields.map(([label, value]) => `<div><dt>${escape(label)}</dt><dd>${escape(value ?? "미공개")}</dd></div>`).join("");

function bidHistory(bid, bids) {
  const previous = bids.find((item) => item.id === bid.previousBidId);
  const next = bids.find((item) => item.previousBidId === bid.id);
  if (!previous && !next) return "";
  return `<section class="panel bid-history" aria-labelledby="bid-history-title">
    <h2 id="bid-history-title">이전 공고와 재공고</h2>
    <ol>${[previous, bid, next].filter(Boolean).map((item) => {
      const current = item.id === bid.id;
      const label = item.previousBidId ? "재공고" : "이전 공고";
      const title = current ? `<strong>${escape(item.title)}</strong>` : `<a href="${detailUrl("bids", item.id)}">${escape(item.title)} ${icon("arrow", 16)}</a>`;
      return `<li${current ? ' aria-current="step"' : ""}>
        <div class="bid-history-meta"><span>${label}${current ? " · 현재 보는 공고" : ""}</span>${deadlineBadge(item.deadlineOffset)}</div>
        ${title}<span class="bid-history-date">${dueDate(item.deadlineOffset)} 마감</span>
      </li>`;
    }).join("")}</ol>
  </section>`;
}

function bidDetail(bid, bids) {
  main.innerHTML = `<article class="shell detail">
    ${detailHeader("bids", bid.category, bid.title, bid.issuer)}
    <div class="detail-layout">
      <div class="detail-blocks">
        <section class="panel"><h2>업무 범위</h2><p>${escape(bid.scope)}</p></section>
        ${pilot.bidChecklist(bid)}
        ${bidHistory(bid, bids)}
      </div>
      <aside class="panel summary">
        <div class="summary-top"><h2>공고 주요 정보</h2>${deadlineBadge(bid.deadlineOffset)}</div>
        <dl class="key-values">${rows([
          ["발주사", bid.issuer], ["근무 지역", bid.location], ["운영 규모", `${bid.headcount}명`],
          ["계약 기간", bid.contract], ["마감일", dueDate(bid.deadlineOffset)],
          ...(bid.previousBidId ? [["공고 유형", "재공고"]] : []),
        ])}</dl>
        <div class="page-actions">
          ${pilot.bookmark(bid.id)}
          ${pilot.premiumLink("alerts", "", "알림 서비스")}
        </div>
        ${bid.deadlineOffset >= 0 ? `<a class="button primary block-button" href="/proposals?bid=${bid.id}">제안서 제출 ${icon("arrow", 18)}</a>` : ""}
        <a class="button outline block-button" href="${applicationLink("bids-detail", bid.category, bid.region)}">이런 공고 받아보기 ${icon("arrow", 18)}</a>
        ${pilot.status}
      </aside>
    </div>
  </article>`;
  pilot.useBookmarks();
  pilot.useBidChecklist(bid);
  track("detail_view", "bids");
}

function companyDetail(company) {
  const source = '<span class="data-source">기업 제출자료 예시 · 2025년 기준</span>';
  main.innerHTML = `<article class="shell detail">
    ${detailHeader("companies", company.category, company.name, company.description)}
    <div class="detail-layout">
      <div class="detail-blocks">
        <section class="panel"><h2>주력 분야와 운영 직군</h2><p>${company.jobs.map(escape).join(" · ")}</p>${source}</section>
        <section class="panel"><h2>유사 운영 사례</h2><ul>${company.cases.map((item) => `<li>${escape(item)}</li>`).join("")}</ul>${source}</section>
        <section class="panel"><h2>직종별 매출 비중</h2>
          ${company.revenue ? `<div class="revenue">${company.revenue.map(({ label, share }) => `<div>
            <label><span>${escape(label)}</span><strong>${share}%</strong>
            <progress max="100" value="${share}" aria-label="${escape(label)} 매출 비중"></progress></label>
          </div>`).join("")}</div>` : "<p>미공개</p>"}${source}
        </section>
        ${pilot.companyRating(company)}
      </div>
      <aside class="panel summary">
        <h2>업체 주요 정보</h2>
        <dl class="key-values">${rows([
          ["전문 분야", company.category], ["운영 지역", company.regions.join(" · ")],
          ["운영인력 규모", company.headcount === null ? null : `${company.headcount}명`],
        ])}</dl>
        ${source}
        <a class="button primary block-button" href="${applicationLink("companies-detail", company.category)}">이런 업체 정보 받아보기 ${icon("arrow", 18)}</a>
      </aside>
    </div>
  </article>`;
  track("detail_view", "companies");
}

const privacyCopy = `<dl class="privacy-facts key-values">
  <div><dt>수집 목적</dt><dd>서비스 수요 확인, 출시 및 관련 안내</dd></div>
  <div><dt>수집 항목</dt><dd>역할, 업무용 이메일, 관심 기능·분야, 관심 지역(선택), 신청 경로</dd></div>
  <div><dt>보관 기간</dt><dd>신청일로부터 90일</dd></div>
</dl>`;

function application(data) {
  const sources = ["bids-list", "bids-detail", "companies-list", "companies-detail", "header"];
  const source = sources.includes(params.get("source")) ? params.get("source") : "header";
  const interest = source.startsWith("companies-") ? "companies" : source.startsWith("bids-") ? "bids" : "";
  main.innerHTML = `<section class="shell narrow apply">
    <div class="section-heading"><h1>서비스 사전 신청</h1><p>${demo ? "HTML 체험판입니다. 입력 정보는 전송되거나 저장되지 않습니다." : "관심 있는 정보를 알려주시면 서비스가 준비될 때 안내해 드립니다."}</p></div>
    <form class="panel signup-form" id="signup" method="post" action="/api/signups">
      <div class="signup-fields">
        <div>
          <label for="role">신청자 역할 <span aria-hidden="true">*</span></label>
          <select id="role" name="role" required>
            <option value="">선택해 주세요</option><option value="supplier">BPO 운영기업 (영업·운영)</option>
            <option value="buyer">BPO 사용기업 (구매·입찰)</option>
          </select>
        </div>
        <div>
          <label for="email">업무용 이메일 <span aria-hidden="true">*</span></label>
          <input id="email" name="email" autocomplete="email" maxlength="254" placeholder="name@company.com" type="email" required>
        </div>
        <div>
          <label for="interest">관심 기능 <span aria-hidden="true">*</span></label>
          <select id="interest" name="interest" required>
            <option value="">선택해 주세요</option><option value="bids">입찰공고</option>
            <option value="companies">BPO 업체 정보</option>
          </select>
        </div>
        <div>
          <label for="category">관심 분야 <span aria-hidden="true">*</span></label>
          <select id="category" name="category" required>${options(data.categories, "선택해 주세요")}</select>
        </div>
        <div>
          <label for="region">관심 지역 <span class="optional">(선택)</span></label>
          <select id="region" name="region">${options(data.regions, "지역 무관")}</select>
        </div>
      </div>
      <div class="consent">
        <label><input type="checkbox" name="consent" required> 개인정보 수집 및 이용에 동의합니다. <span aria-hidden="true">*</span></label>
        <details><summary>수집 및 이용 안내 보기</summary>${privacyCopy}</details>
      </div>
      <p class="form-error" role="alert" hidden></p>
      <button class="button primary block-button" type="submit">사전 신청하기 ${icon("arrow", 18)}</button>
    </form>
  </section>`;
  const form = main.querySelector("#signup");
  form.elements.interest.value = interest;
  const category = params.get("category");
  const region = params.get("region");
  if (data.categories.includes(category)) form.elements.category.value = category;
  if (data.regions.includes(region)) form.elements.region.value = region;

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (demo) {
      confirmation();
      return;
    }
    const button = form.querySelector("button[type=submit]");
    const error = form.querySelector(".form-error");
    const fields = Object.fromEntries(new FormData(form));
    error.hidden = true;
    button.disabled = true;
    button.textContent = "신청 중…";
    try {
      const response = await fetch("/api/signups", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ ...fields, consent: form.elements.consent.checked, session, source }),
      });
      const result = await response.json();
      if (!response.ok) {
        error.textContent = result.error || "신청을 저장하지 못했습니다. 다시 시도해 주세요.";
        error.hidden = false;
        return;
      }
      confirmation();
    } catch {
      error.textContent = "연결이 원활하지 않습니다. 잠시 후 다시 시도해 주세요.";
      error.hidden = false;
    } finally {
      button.disabled = false;
      button.innerHTML = `사전 신청하기 ${icon("arrow", 18)}`;
    }
  });
}

function confirmation() {
  main.innerHTML = `<section class="shell narrow confirmation">
    <div class="panel empty" tabindex="-1" id="confirmation">
      <span class="empty-icon success">${icon("check", 26)}</span>
      <h1>${demo ? "사전 신청 화면 체험을 완료했습니다" : "사전 신청이 접수되었습니다"}</h1>
      <p>${demo ? "이 HTML에서 입력한 정보는 저장되지 않습니다." : "서비스가 준비되면 입력하신 이메일로 안내해 드리겠습니다."}</p>
      <a class="button primary" href="/">홈으로 돌아가기 ${icon("arrow", 17)}</a>
    </div>
  </section>`;
  main.querySelector("#confirmation").focus();
}

function privacy() {
  main.innerHTML = `<section class="shell narrow apply">
    <div class="section-heading"><h1>개인정보 안내</h1></div>
    <div class="panel">${privacyCopy}<p>${demo ? "운영 웹의 사전 신청 안내 예시입니다. HTML 체험판은 신청 정보를 저장하지 않습니다." : "신청에 필요한 정보는 동의하신 경우에만 저장됩니다."}</p></div>
  </section>`;
}

function notFound(type) {
  main.innerHTML = `<div class="shell narrow confirmation"><div class="panel empty">
    <h1>페이지를 찾을 수 없습니다</h1>
    <a class="button outline" href="/${type}">목록으로 돌아가기 ${icon("arrow", 18)}</a>
  </div></div>`;
}

async function start() {
  const data = demo ? JSON.parse(embeddedCatalog.textContent) : await loadCatalog();
  pilot = createPilot({ main, icon, escape, options, sampleBadge }, data, params);
  const nav = Array.from(document.querySelectorAll("[data-nav]")).find((link) => link.dataset.nav === path.split("/")[1]);
  nav?.setAttribute("aria-current", "page");

  const routes = {
    "/": () => home(data),
    "/apply": () => application(data),
    "/privacy": privacy,
    "/resources": pilot.resources,
    "/community": pilot.community,
    "/my": pilot.profile,
    "/proposals": pilot.proposals,
    "/premium": pilot.premium,
    "/welcome": pilot.welcome,
    "/login": pilot.login,
    "/terms": pilot.terms,
    "/recover": pilot.recover,
    "/settings": pilot.settings,
    "/billing": pilot.billing,
    "/notices": pilot.notices,
  };
  if (Object.hasOwn(routes, path)) {
    routes[path]();
    const section = pageUrl.hash.slice(1);
    if (section) document.getElementById(section)?.scrollIntoView();
    return;
  }
  if (path === `/${flow}`) {
    listing(data, flow);
    return;
  }
  const item = data[flow].find(({ id }) => path === `/${flow}/${id}`);
  if (!item) {
    notFound(flow);
    return;
  }
  if (flow === "bids") bidDetail(item, data.bids);
  else companyDetail(item);
}

async function loadCatalog() {
  const response = await fetch("/catalog.json");
  if (!response.ok) throw new Error("Catalog is unavailable");
  return response.json();
}

start().catch(() => {
  main.innerHTML = '<div class="shell narrow confirmation"><div class="panel empty" role="alert"><h1>페이지를 불러올 수 없습니다</h1><p>연결 상태를 확인한 뒤 다시 시도해 주세요.</p><button type="button" class="button primary" id="retry-load">다시 불러오기</button></div></div>';
  document.querySelector("#retry-load").onclick = () => location.reload();
});
