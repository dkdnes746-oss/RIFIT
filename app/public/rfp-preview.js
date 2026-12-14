"use strict";

const links = {
  welcome: "/rfp-preview?view=welcome",
  market: "/rfp-preview?view=market",
  bids: "/rfp-preview?view=bids",
  archive: "/rfp-preview?view=archive",
};
const icons = {
  archive: '<rect x="3" y="4" width="18" height="5" rx="1"/><path d="M5 9v10a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V9m-9 4h4"/>',
  arrow: '<path d="M5 12h14m-6-6 6 6-6 6"/>',
  back: '<path d="M19 12H5m6-6-6 6 6 6"/>',
  briefcase: '<rect x="3" y="7" width="18" height="14" rx="2"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2M3 13a20 20 0 0 0 18 0m-9 0v3"/>',
  building: '<path d="M4 21h16M6 21V5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v16M10 7h4m-4 4h4m-4 4h4m-3 6v-3h2v3"/>',
  check: '<path d="m5 12 4 4L19 6"/>',
  compare: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16M14 8h3m-3 4h3m-3 4h3"/>',
  chevron: '<path d="m9 18 6-6-6-6"/>',
  close: '<path d="m6 6 12 12M18 6 6 18"/>',
  download: '<path d="M12 3v12m-5-5 5 5 5-5M4 16v3a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-3"/>',
  file: '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Zm0 0v6h6M8 13h8m-8 4h6"/>',
  home: '<path d="m3 10 9-7 9 7v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Zm6 11v-7h6v7"/>',
  menu: '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M9 5v14M5.5 9h1m-1 3h1"/>',
  pause: '<path d="M9 5v14m6-14v14"/>',
  play: '<path d="m8 5 12 7-12 7Z"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  replay: '<path d="M3 12a9 9 0 1 1 2.6 6.4M3 12V6m0 6h6"/>',
  search: '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/>',
};
const states = { pending: "미검토", reviewing: "검토 중", completed: "검토 완료" };
const extensions = ["pdf", "doc", "docx", "hwp", "hwpx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "zip"];
const maxFileBytes = 20_000_000;
const dateFormat = new Intl.DateTimeFormat("ko-KR", { timeZone: "Asia/Seoul", month: "short", day: "numeric" });
const countFormat = new Intl.NumberFormat("ko-KR", { maximumFractionDigits: 1 });
const params = new URLSearchParams(location.search);
const requestedView = params.get("view");
const view = Object.hasOwn(links, requestedView) ? requestedView : "welcome";
const main = document.querySelector("#main");
const currentLink = document.querySelector(`[data-view="${view}"]`);
const viewTitle = currentLink.querySelector("span:nth-child(2)").textContent;
const narrowScreen = matchMedia("(max-width: 780px)");
currentLink.setAttribute("aria-current", "page");
document.body.dataset.view = view;
document.title = `리핏 | ${viewTitle}`;
document.querySelector("#current-view").textContent = viewTitle;

let catalog = { categories: [], regions: [], companies: [], bids: [] };
let catalogError = false;
let database;
let documents = [];
let noticeTimeout;

function esc(value) {
  return String(value ?? "").replace(/[&<>"']/g, character => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[character]);
}

function icon(name) {
  return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icons[name]}</svg>`;
}

function selectOptions(values) {
  return values.map(value => `<option value="${esc(value)}">${esc(value)}</option>`).join("");
}

function statusOptions(status) {
  return Object.entries(states).map(([key, label]) =>
    `<option value="${key}" ${status === key ? "selected" : ""}>${label}</option>`).join("");
}

function notify(message) {
  const notice = document.querySelector("#notice");
  window.clearTimeout(noticeTimeout);
  notice.hidden = false;
  notice.textContent = message;
  noticeTimeout = window.setTimeout(() => { notice.hidden = true; }, 4400);
}

function updateCounts() {
  document.querySelectorAll("[data-document-count]").forEach(item => {
    item.hidden = !database || !documents.length;
    item.textContent = documents.length;
  });
}

function matchesQuery(query, values) {
  const words = query.split(/\s+/).filter(Boolean);
  const haystack = values.join(" ").toLocaleLowerCase("ko-KR");
  return words.every(word => haystack.includes(word));
}

function keyboardRows(container, selector) {
  container.addEventListener("keydown", event => {
    if (!["ArrowUp", "ArrowDown", "Home", "End"].includes(event.key)) return;
    const rows = [...container.querySelectorAll(selector)];
    const index = rows.indexOf(event.target.closest(selector));
    if (index === -1) return;
    event.preventDefault();
    const last = rows.length - 1;
    const next = { ArrowUp: Math.max(0, index - 1), ArrowDown: Math.min(last, index + 1), Home: 0, End: last }[event.key];
    rows[next].focus();
  });
}

function inspectorNavigation(rows, detail, selector) {
  const grid = detail.closest(".work-grid");
  keyboardRows(rows, selector);
  detail.addEventListener("click", event => {
    if (!event.target.closest("[data-inspector-back]")) return;
    grid.removeAttribute("data-inspector-open");
    (rows.querySelector('[aria-pressed="true"]') ?? rows.closest(".work-list")).focus();
  });
  function open(focus = true) {
    grid.setAttribute("data-inspector-open", "");
    if (focus && narrowScreen.matches) detail.focus();
  }
  return { open, close: () => grid.removeAttribute("data-inspector-open") };
}

function backButton(label) {
  return `<button class="button button-light inspector-back" type="button" data-inspector-back>${icon("back")} ${label}</button>`;
}

function setupRail() {
  const zone = document.querySelector("#rail-zone");
  const rail = document.querySelector("#workspace-rail");
  const trigger = document.querySelector("#open-rail");
  let openedByPointer = false;

  function setOpen(open, byPointer = false) {
    openedByPointer = open && byPointer;
    zone.toggleAttribute("data-open", open);
    rail.inert = !open;
    trigger.setAttribute("aria-expanded", String(open));
  }

  function closeAndRestoreFocus() {
    setOpen(false);
    trigger.focus({ preventScroll: true });
  }

  zone.addEventListener("pointerenter", event => {
    if (event.pointerType === "mouse" && rail.inert && !document.querySelector("dialog[open]")) setOpen(true, true);
  });
  zone.addEventListener("pointerleave", () => {
    if (openedByPointer && !rail.contains(document.activeElement)) setOpen(false);
  });
  zone.addEventListener("focusout", event => {
    if (!rail.contains(event.relatedTarget) && (event.relatedTarget || !zone.matches(":hover"))) setOpen(false);
  });
  trigger.addEventListener("click", () => {
    if (!rail.inert) {
      closeAndRestoreFocus();
      return;
    }
    setOpen(true);
    rail.querySelector('[aria-current="page"]').focus({ preventScroll: true });
  });
  rail.querySelector("#close-rail").addEventListener("click", closeAndRestoreFocus);
  document.addEventListener("pointerdown", event => {
    if (!rail.inert && !zone.contains(event.target) && !trigger.contains(event.target)) setOpen(false);
  });
  document.addEventListener("keydown", event => {
    if (event.key !== "Escape" || rail.inert || document.querySelector("dialog[open]")) return;
    event.preventDefault();
    if (rail.contains(document.activeElement)) closeAndRestoreFocus();
    else setOpen(false);
  });
}

function setupWorkspaceSearch() {
  const dialog = document.querySelector("#workspace-search");
  const toggle = document.querySelector("#open-search");
  const input = document.querySelector("#quick-query");
  const results = document.querySelector("#quick-results");
  const count = document.querySelector("#quick-count");
  const routeNames = { welcome: "시작 안내", market: "운영사 탐색", bids: "입찰공고", archive: "RFP 보관함" };
  const routeIcons = { welcome: "home", market: "building", bids: "briefcase", archive: "archive" };
  function showResults() {
    const query = input.value.trim().toLocaleLowerCase("ko-KR");
    const groups = [
      { title: "바로 이동", items: Object.entries(routeNames).map(([key, title]) => ({
        title, href: links[key], kind: routeIcons[key], values: [title, key === "welcome" ? "리핏 RIFIT 온보딩 회사 소개" : ""],
      })) },
      { title: "보관한 RFP", items: query ? documents.map(item => ({
        title: item.title, href: `${links.archive}&doc=${encodeURIComponent(item.id)}`, kind: "file",
        values: [item.title, item.filename, item.note, "RFP", states[item.status]],
      })) : [] },
      { title: "민간 입찰공고", items: query ? catalog.bids.map(bid => ({
        title: bid.title, href: `${links.bids}&bid=${encodeURIComponent(bid.id)}`, kind: "briefcase",
        values: [bid.title, bid.issuer, bid.location, bid.category],
      })) : [] },
      { title: "BPO 운영사", items: query ? catalog.companies.map(company => ({
        title: company.name, href: `${links.market}&company=${encodeURIComponent(company.id)}`, kind: "building",
        values: [company.name, company.category, ...company.regions, ...company.jobs],
      })) : [] },
    ].map(group => ({ ...group, items: group.items.filter(item => matchesQuery(query, item.values)) }));
    const total = groups.reduce((sum, group) => sum + group.items.length, 0);
    count.textContent = `검색 결과 ${total}건`;
    results.innerHTML = total ? groups.filter(group => group.items.length).map(group => `
      <section class="quick-group"><h2>${group.title}</h2>
        ${group.items.map(item => `<a href="${item.href}">${icon(item.kind)}<span>${esc(item.title)}</span>${icon("chevron")}</a>`).join("")}
      </section>`).join("") : empty("일치하는 항목이 없습니다. 다른 검색어를 입력해 주세요.");
  }
  function openSearch() {
    if (dialog.open) return;
    if (document.querySelector("dialog[open]")) return;
    input.value = "";
    showResults();
    dialog.showModal();
    input.focus();
  }
  document.querySelector("#search-key").textContent = /Mac/.test(navigator.platform) ? "⌘ K" : "Ctrl K";
  toggle.disabled = false;
  toggle.addEventListener("click", openSearch);
  document.querySelector("#close-search").addEventListener("click", () => dialog.close());
  input.addEventListener("input", showResults);
  input.addEventListener("keydown", event => {
    if (event.isComposing || !["ArrowDown", "Enter"].includes(event.key)) return;
    const first = results.querySelector("a");
    if (!first) return;
    event.preventDefault();
    if (event.key === "Enter") first.click();
    else first.focus();
  });
  keyboardRows(results, "a");
  document.addEventListener("keydown", event => {
    if (!(event.metaKey || event.ctrlKey) || event.key.toLowerCase() !== "k") return;
    if (document.querySelector("dialog[open]") && !dialog.open) return;
    event.preventDefault();
    openSearch();
  });
}

function dateAtOffset(days) {
  return dateFormat.format(new Date(Date.now() + days * 86_400_000));
}

function deadline(bid) {
  const days = bid.deadlineOffset;
  const className = days < 0 ? "closed" : days <= 3 ? "urgent" : "";
  const label = days < 0 ? "마감" : days === 0 ? "오늘 마감" : `D-${days}`;
  return `<span class="deadline ${className}">${label}</span>`;
}

function empty(message) {
  return `<div class="empty"><p>${esc(message)}</p></div>`;
}

function sampleDocument(bid, status = "pending", dayOffset = 0) {
  const title = bid.title;
  const filename = `샘플 RFP - ${title}.txt`;
  const body = [
    "리핏 샘플 제안요청서 (RFP)", title, "",
    `발주사: ${bid.issuer}`, `수행 지역: ${bid.location}`,
    `운영 규모: ${bid.headcount}명`, `계약 기간: ${bid.contract}`,
    "", "업무 범위", bid.scope, "", "참가 요건", ...bid.eligibility.map(item => `- ${item}`),
    "", "이 문서는 가상 공고로 만든 체험용 예시입니다.",
  ].join("\r\n");
  return {
    id: `bid:${bid.id}`, bidId: bid.id, source: "sample", title, filename, status, note: "",
    savedAt: Date.now() - dayOffset * 86_400_000,
    file: new Blob(["\uFEFF", body], { type: "text/plain;charset=utf-8" }),
  };
}

function openArchive(samples) {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open("rifit-rfp-preview", 1);
    request.onupgradeneeded = () => {
      const store = request.result.createObjectStore("documents", { keyPath: "id" });
      samples.forEach(item => store.add(item));
    };
    request.onsuccess = () => {
      const connection = request.result;
      connection.onversionchange = () => {
        connection.close();
        database = undefined;
        notify("보관함을 다시 연결하려면 페이지를 새로고침해 주세요.");
      };
      resolve(connection);
    };
    request.onerror = () => reject(request.error);
    request.onblocked = () => reject(new Error("보관함을 열 수 없습니다."));
  });
}

function archiveTransaction(mode, operation) {
  return new Promise((resolve, reject) => {
    const transaction = database.transaction("documents", mode);
    const request = operation(transaction.objectStore("documents"));
    transaction.oncomplete = () => resolve(request?.result);
    transaction.onabort = () => reject(transaction.error || new Error("보관함 처리에 실패했습니다."));
  });
}

function addSampleIfMissing(sample) {
  return archiveTransaction("readwrite", store => {
    const request = store.get(sample.id);
    request.onsuccess = () => { if (!request.result) store.add(sample); };
  });
}

function updateDocument(id, status, note) {
  return archiveTransaction("readwrite", store => {
    const request = store.get(id);
    request.onsuccess = () => {
      if (request.result) store.put({ ...request.result, status, note });
    };
    return request;
  });
}

async function refreshDocuments() {
  documents = await archiveTransaction("readonly", store => store.getAll());
  documents.sort((first, second) => second.savedAt - first.savedAt);
  updateCounts();
}

async function archiveAction(button, operation, reportError = notify) {
  button.disabled = true;
  try {
    await operation();
  } catch (error) {
    reportError(error.name === "QuotaExceededError"
      ? "브라우저 보관 공간이 부족합니다. 보관함에서 필요 없는 파일을 정리해 주세요."
      : "보관함에서 작업을 처리하지 못했습니다. 잠시 후 다시 시도해 주세요.");
  } finally {
    button.disabled = false;
  }
}

function renderWelcome() {
  const baseline = 100;
  const chartMax = 180;
  const impactMetrics = [
    { key: "time", label: "소요 시간", target: 70, change: "감소" },
    { key: "cost", label: "업무 비용", target: 60, change: "감소" },
    { key: "accuracy", label: "입찰공고 정확도", target: 170, change: "증가" },
  ];
  const chartStyles = [
    { id: "bars", title: "블루 · 가로 막대", note: "점선은 도입 전 지수 100입니다." },
    { id: "columns", title: "보라 · 세로 막대", note: "회색 막대는 도입 전 지수 100입니다." },
    { id: "dumbbell", title: "골드 · 덤벨", note: "빈 원은 도입 전 지수 100, 채운 원은 목표 지수입니다." },
    { id: "diverging", title: "코랄 · 양방향 막대", note: "가운데는 도입 전 기준입니다. 왼쪽은 감소, 오른쪽은 증가입니다." },
    { id: "waffle", title: "시안 · 와플", note: "한 칸은 지수 10, 테두리가 있는 칸은 도입 전 지수 100입니다." },
  ];
  const defaultStyle = chartStyles.find(style => style.id === "dumbbell");

  function chartMarkup(style, metrics = impactMetrics) {
    const parts = {
      columns: '<span class="chart-column baseline"></span><span class="chart-column target"></span>',
      dumbbell: '<span class="chart-join"></span><span class="chart-dot baseline"></span><span class="chart-dot target"></span>',
      diverging: '<span class="chart-delta"></span>',
      waffle: Array.from({ length: chartMax / 10 }, () => '<span class="chart-tile"></span>').join(""),
    };
    return `<ul class="impact-metrics" data-chart="${style.id}" data-metric-count="${metrics.length}">${metrics.map(metric => `
      <li data-metric="${metric.key}">
        <div class="impact-label"><strong>${metric.label}</strong>
          <span class="impact-change"><strong>${Math.abs((metric.target - baseline) / baseline * 100)}%</strong> ${metric.change}</span></div>
        <div class="impact-scale">
          <span class="impact-track" data-target="${metric.target}" ${metric.target > baseline ? "data-higher" : ""} aria-hidden="true">
            ${parts[style.id] ?? `<meter min="0" max="${chartMax}" value="${metric.target}"></meter>`}
          </span>
          <span class="impact-index"><span class="sr-only">목표 지수 </span>${metric.target}</span>
        </div>
      </li>`).join("")}</ul>`;
  }

  function chartPainters(container) {
    container.querySelectorAll(".impact-metrics").forEach(chart => {
      chart.style.setProperty("--chart-baseline", `${baseline / chartMax * 100}%`);
    });
    return [...container.querySelectorAll(".impact-track")].map(track => {
      const target = Number(track.dataset.target);
      const meter = track.querySelector("meter");
      const tiles = [...track.querySelectorAll(".chart-tile")];
      return {
        target,
        draw(value) {
          if (meter) {
            meter.value = value;
            return;
          }
          track.style.setProperty("--position", `${value / chartMax * 100}%`);
          track.style.setProperty("--change", `${Math.abs(value - baseline) / (chartMax - baseline) * 50}%`);
          tiles.forEach((tile, index) => tile.toggleAttribute("data-filled", value >= (index + 1) * 10));
        },
      };
    });
  }

  main.innerHTML = `<div class="page-body welcome-page">
    <section class="welcome-hero" aria-labelledby="welcome-title">
      <div class="welcome-intro">
        <h1 id="welcome-title">BPO 업체 비교부터 <span class="welcome-title-emphasis">입찰 기록까지</span></h1>
        <p class="welcome-description"><strong>리핏(RIFIT)</strong>은 발주사가 운영사를 비교하고, BPO 운영사가 입찰 기회를 찾아 참여 이력을 관리하는 플랫폼입니다.</p>
        <a class="button button-primary" href="/login">로그인 ${icon("arrow")}</a>
      </div>
      <div class="welcome-demo-shell">
      <section class="welcome-demo" aria-labelledby="demo-title">
        <div class="demo-header"><h2 id="demo-title">입찰 업무 미리보기</h2><span class="sample-label">목표 시나리오</span></div>
        <div class="demo-tabs" data-active-index="0" role="tablist" aria-label="업무 미리보기 전환">
          <button type="button" id="demo-impact-tab" role="tab" aria-selected="true" aria-controls="demo-impact">업무 효과</button>
          <button type="button" id="demo-compare-tab" role="tab" aria-selected="false" aria-controls="demo-compare" tabindex="-1">업체 비교</button>
          <button type="button" id="demo-bids-tab" role="tab" aria-selected="false" aria-controls="demo-bids" tabindex="-1">입찰공고</button>
          <button type="button" id="demo-rfp-tab" role="tab" aria-selected="false" aria-controls="demo-rfp" tabindex="-1">RFP 진행도</button>
        </div>
        <div class="impact-header preview-controls">
          <h3 id="impact-style-name" aria-live="polite">${defaultStyle.title}</h3>
          <div class="impact-actions">
            <button type="button" class="impact-replay" id="open-impact-styles">${icon("compare")} 5가지 비교</button>
            <button type="button" class="impact-replay" id="replay-impact">${icon("replay")} 다시 재생</button>
            <button type="button" class="impact-replay" id="toggle-impact-motion">${icon("pause")} 일시정지</button>
          </div>
        </div>
        <div class="demo-panels">
          <div class="demo-panel impact-panel" id="demo-impact" role="tabpanel" aria-labelledby="demo-impact-tab" aria-describedby="impact-note" tabindex="0">
            <div class="stage-chart-slot"><div id="active-impact-chart">${chartMarkup(defaultStyle, [impactMetrics[0]])}</div></div>
            <div class="demo-stage-note">
              <h4>입찰 준비에 드는 시간</h4>
              <p>공고 확인부터 참가 자격 검토와 제출 서류 준비까지 걸리는 시간을 비교합니다.</p>
            </div>
          </div>
          <div class="demo-panel" id="demo-compare" role="tabpanel" aria-labelledby="demo-compare-tab" aria-describedby="impact-note" tabindex="0" hidden>
            <div class="stage-chart-slot"></div>
            <div class="demo-stage-context" id="demo-compare-content"><p class="empty">업체 샘플을 불러오는 중입니다.</p></div>
          </div>
          <div class="demo-panel" id="demo-bids" role="tabpanel" aria-labelledby="demo-bids-tab" aria-describedby="impact-note" tabindex="0" hidden>
            <div class="stage-chart-slot"></div>
            <div class="demo-stage-context" id="demo-bids-content"><p class="empty">입찰공고 샘플을 불러오는 중입니다.</p></div>
          </div>
          <div class="demo-panel" id="demo-rfp" role="tabpanel" aria-labelledby="demo-rfp-tab" aria-describedby="impact-note" tabindex="0" hidden>
            <div class="stage-chart-slot"></div>
            <details class="demo-rfp-sample"><summary>샘플 RFP 체크리스트 ${icon("chevron")}</summary>
              <div id="demo-rfp-content"><p class="empty">샘플을 불러오는 중입니다.</p></div>
            </details>
          </div>
        </div>
        <p id="impact-note" class="impact-note">${defaultStyle.note} 도입 목표를 설명하기 위한 가정입니다.</p>
      </section>
      </div>
    </section>
    <section class="welcome-services" aria-labelledby="services-title">
      <h2 id="services-title" tabindex="-1">리핏의 핵심 기능</h2>
      <ul>
        <li>
          <div class="service-heading">
            <span class="feature-icon">${icon("building")}</span>
            <div><h3>데이터 기반 BPO 비교</h3><span>발주사</span></div>
          </div>
          <div class="service-copy">
            <p>객관적 업체 데이터를 분석해 대시보드로 요약합니다.</p>
            <p>발주사는 같은 기준으로 후보 업체를 비교합니다.</p>
            <a class="text-link" href="${links.market}">BPO 운영사 둘러보기 ${icon("arrow")}</a>
          </div>
        </li>
        <li>
          <div class="service-heading">
            <span class="feature-icon">${icon("briefcase")}</span>
            <div><h3>입찰 마켓플레이스</h3><span>구독 BPO 운영사</span></div>
          </div>
          <div class="service-copy">
            <p>구독 운영사에 공공·공개 입찰공고를 제공합니다.</p>
            <p>업무 분야에 맞는 입찰 기회를 한곳에서 찾습니다.</p>
            <a class="text-link" href="${links.bids}">입찰공고 둘러보기 ${icon("arrow")}</a>
          </div>
        </li>
        <li class="welcome-service-focus">
          <div class="service-heading">
            <span class="feature-icon">${icon("archive")}</span>
            <div><h3>RFP 보관함</h3><span>입찰 담당자</span></div>
          </div>
          <div class="service-copy">
            <p>RFP 기준으로 준비 현황과 빠진 서류를 확인합니다.</p>
            <p>입찰 일시·제안서·견적서를 남겨 퇴사 후에도 인계합니다.</p>
            <a class="text-link" href="${links.archive}">RFP 보관함 열기 ${icon("arrow")}</a>
          </div>
        </li>
      </ul>
    </section>
    <dialog class="impact-gallery" id="impact-gallery" aria-labelledby="impact-gallery-title" aria-describedby="impact-gallery-note">
      <div class="impact-gallery-header">
        <div><h2 id="impact-gallery-title">그래프 시안 5가지</h2>
          <p id="impact-gallery-note">도입 전 100을 기준으로 시간 70, 비용 60, 공고 정확도 170을 비교합니다.</p></div>
        <button type="button" class="icon-button" id="close-impact-styles" aria-label="그래프 시안 닫기">${icon("close")}</button>
      </div>
      <div class="impact-gallery-grid">${chartStyles.map(style => `
        <section class="impact-option" aria-labelledby="impact-option-${style.id}">
          <div class="impact-option-head"><h3 id="impact-option-${style.id}">${style.title}</h3>
            <button type="button" class="button button-light" data-select-chart="${style.id}" aria-label="${style.title} 적용" aria-pressed="${style === defaultStyle}">${style === defaultStyle ? "적용 중" : "적용"}</button>
          </div>
          ${chartMarkup(style)}
          <p class="impact-option-note">${style.note}</p>
        </section>`).join("")}</div>
    </dialog>
  </div>`;

  const tablist = document.querySelector(".demo-tabs");
  const tabs = [...tablist.querySelectorAll('[role="tab"]')];
  const panels = tabs.map(tab => document.getElementById(tab.getAttribute("aria-controls")));
  const panelGroup = document.querySelector(".demo-panels");
  const preview = document.querySelector(".welcome-demo");
  const activeChart = document.querySelector("#active-impact-chart");
  const gallery = document.querySelector("#impact-gallery");
  const replay = document.querySelector("#replay-impact");
  const motionToggle = document.querySelector("#toggle-impact-motion");
  const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
  chartPainters(gallery).forEach(series => series.draw(series.target));
  let activeStyle = defaultStyle;
  let activeIndex = 0;
  let activeSeries = chartPainters(activeChart);
  let visibleChart = false;
  let paused = false;
  let pointerWithin = false;
  let animationFrame = 0;
  let cycleTimer;

  function stopImpact() {
    cancelAnimationFrame(animationFrame);
    animationFrame = 0;
    clearTimeout(cycleTimer);
  }

  function showTargets() {
    activeSeries.forEach(item => item.draw(item.target));
  }

  function canAnimate() {
    return !reducedMotion.matches && visibleChart && !document.hidden && !gallery.open;
  }

  function canAdvance() {
    const focus = document.activeElement;
    return canAnimate() && !paused && !pointerWithin && !tablist.contains(focus) && !panelGroup.contains(focus);
  }

  function queueNextStage() {
    clearTimeout(cycleTimer);
    if (animationFrame || !canAdvance()) return;
    const hold = activeIndex === tabs.length - 1 ? 2550 : 1750;
    cycleTimer = setTimeout(() => {
      if (canAdvance()) selectTab((activeIndex + 1) % tabs.length);
    }, hold);
  }

  function playImpact() {
    stopImpact();
    if (!canAnimate()) {
      showTargets();
      return;
    }
    activeSeries.forEach(item => item.draw(baseline));
    const startTime = performance.now();
    function draw(time) {
      const progress = Math.min(Math.max(time - startTime, 0) / 750, 1);
      const eased = 1 - (1 - progress) ** 3;
      activeSeries.forEach(item => item.draw(baseline + (item.target - baseline) * eased));
      if (progress < 1) animationFrame = requestAnimationFrame(draw);
      else {
        animationFrame = 0;
        queueNextStage();
      }
    }
    animationFrame = requestAnimationFrame(draw);
  }

  function syncImpact() {
    if (!paused && canAnimate()) playImpact();
    else {
      stopImpact();
      showTargets();
    }
  }

  function updateMotionControl() {
    motionToggle.disabled = reducedMotion.matches;
    replay.disabled = reducedMotion.matches;
    motionToggle.innerHTML = reducedMotion.matches ? `${icon("pause")} 모션 줄이기`
      : paused ? `${icon("play")} 자동 전환` : `${icon("pause")} 일시정지`;
    motionToggle.setAttribute("aria-label", reducedMotion.matches ? "시스템 설정으로 모션 줄이기 적용 중"
      : paused ? "미리보기 자동 전환 시작" : "미리보기 자동 전환 일시정지");
  }

  function renderActiveChart() {
    const metrics = activeIndex === tabs.length - 1 ? impactMetrics : [impactMetrics[activeIndex]];
    panels[activeIndex].querySelector(".stage-chart-slot").append(activeChart);
    activeChart.innerHTML = chartMarkup(activeStyle, metrics);
    activeSeries = chartPainters(activeChart);
  }

  function selectTab(index) {
    stopImpact();
    activeIndex = index;
    tablist.dataset.activeIndex = String(index);
    tabs.forEach((item, itemIndex) => {
      const active = itemIndex === index;
      item.setAttribute("aria-selected", String(active));
      item.tabIndex = active ? 0 : -1;
      panels[itemIndex].hidden = !active;
    });
    renderActiveChart();
    playImpact();
  }

  replay.addEventListener("click", () => playImpact());
  motionToggle.addEventListener("click", () => {
    paused = !paused;
    updateMotionControl();
    syncImpact();
  });
  document.querySelector("#open-impact-styles").addEventListener("click", () => {
    gallery.showModal();
    syncImpact();
  });
  document.querySelector("#close-impact-styles").addEventListener("click", () => gallery.close());
  gallery.addEventListener("close", syncImpact);
  gallery.addEventListener("click", event => {
    const button = event.target.closest("[data-select-chart]");
    if (!button) return;
    activeStyle = chartStyles.find(item => item.id === button.dataset.selectChart);
    renderActiveChart();
    document.querySelector("#impact-style-name").textContent = activeStyle.title;
    document.querySelector("#impact-note").textContent = `${activeStyle.note} 도입 목표를 설명하기 위한 가정입니다.`;
    gallery.querySelectorAll("[data-select-chart]").forEach(item => {
      item.setAttribute("aria-pressed", String(item === button));
      item.textContent = item === button ? "적용 중" : "적용";
    });
    gallery.close();
  });
  tablist.addEventListener("click", event => {
    const tab = event.target.closest('[role="tab"]');
    if (tab) selectTab(tabs.indexOf(tab));
  });
  tablist.addEventListener("keydown", event => {
    const index = tabs.indexOf(event.target);
    if (index === -1) return;
    const order = {
      ArrowLeft: (index + tabs.length - 1) % tabs.length,
      ArrowRight: (index + 1) % tabs.length,
      Home: 0,
      End: tabs.length - 1,
    };
    if (!Object.hasOwn(order, event.key)) return;
    event.preventDefault();
    selectTab(order[event.key]);
    tabs[order[event.key]].focus();
  });
  preview.addEventListener("pointerenter", event => {
    if (event.pointerType !== "mouse") return;
    pointerWithin = true;
    clearTimeout(cycleTimer);
  });
  preview.addEventListener("pointerleave", () => {
    pointerWithin = false;
    queueNextStage();
  });
  preview.addEventListener("focusin", event => {
    if (tablist.contains(event.target) || panelGroup.contains(event.target)) clearTimeout(cycleTimer);
  });
  preview.addEventListener("focusout", () => queueMicrotask(queueNextStage));
  if (params.get("charts") === "1") gallery.showModal();
  updateMotionControl();
  showTargets();
  new IntersectionObserver(([entry]) => {
    const next = entry.isIntersecting && entry.intersectionRatio >= .15;
    if (visibleChart === next) return;
    visibleChart = next;
    syncImpact();
  }, { threshold: .15 }).observe(panelGroup);
  document.addEventListener("visibilitychange", syncImpact);
  reducedMotion.addEventListener("change", () => {
    updateMotionControl();
    syncImpact();
  });
}

function populateWelcomePreview() {
  const companies = catalog.companies.slice(0, 2);
  const bids = catalog.bids.filter(bid => bid.deadlineOffset >= 0)
    .sort((first, second) => first.deadlineOffset - second.deadlineOffset)
    .slice(0, 2);
  document.querySelector("#demo-compare-content").innerHTML = companies.length ? `
    <h4>샘플 업체 비교</h4>
    <table class="demo-table">
      <caption class="sr-only">BPO 운영사 비교 예시</caption>
      <thead><tr><th scope="col">운영사</th><th scope="col">운영 규모</th><th scope="col">수행 지역</th></tr></thead>
      <tbody>${companies.map(company => `
        <tr><th scope="row"><strong>${esc(company.name)}</strong><small>${esc(company.category)}</small></th>
          <td class="demo-number">${Number.isFinite(company.headcount) ? `${countFormat.format(company.headcount)}명` : "미공개"}</td>
          <td>${esc(company.regions.join(" · "))}</td></tr>`).join("")}</tbody>
    </table>` : empty("운영사 샘플을 불러오지 못했습니다.");
  document.querySelector("#demo-bids-content").innerHTML = bids.length ? `
    <h4>샘플 입찰공고</h4>
    <ul class="demo-bids">${bids.map(bid => `
      <li><div><strong>${esc(bid.title)}</strong><small>${esc(bid.category)} · ${esc(bid.region)}</small></div>
        ${deadline(bid)}</li>`).join("")}</ul>` : empty("입찰공고 샘플을 불러오지 못했습니다.");
  const checklist = [
    { title: "운영 제안서", ready: true },
    { title: "인력 운영 계획", ready: true },
    { title: "견적서", ready: false },
  ];
  const ready = checklist.filter(item => item.ready).length;
  document.querySelector("#demo-rfp-content").innerHTML = `
    <div class="demo-rfp">
      <div class="demo-rfp-heading"><strong>${esc(bids[0]?.title ?? "물류센터 운영 위탁")}</strong>
        <span class="state-tag reviewing">검토 중</span></div>
      <div class="demo-progress">
        <progress value="${ready}" max="${checklist.length}" aria-label="예시 RFP 기준 제출 서류 준비 현황"></progress>
        <span>${ready}/${checklist.length}건 준비</span>
      </div>
      <ul class="demo-checklist">${checklist.map(item => `
        <li><span>${esc(item.title)}</span><small class="${item.ready ? "demo-ready" : "demo-pending"}">${item.ready ? `${icon("check")} 준비 완료` : "준비 필요"}</small></li>`).join("")}</ul>
    </div>`;
}

function renderMarket() {
  main.innerHTML = `<section class="page-body" aria-labelledby="market-title">
    <div class="market-hero">
      <div class="market-intro">
        <h1 id="market-title" lang="en">BPO Partners</h1>
        <p>물류, 제조, 급식, 인력 운영사를 지역과 업무 분야로 찾고 유사 사업 사례를 비교하세요.</p>
        <form id="company-search" role="search" aria-label="운영사 검색" class="market-search">
          <label class="search-box">${icon("search")}<span class="sr-only">운영사 검색어</span>
            <input type="search" name="query" placeholder="운영사명, 업무 또는 지역" maxlength="80">
          </label>
          <label><span class="sr-only">운영 지역</span><select name="region"><option value="">전체 지역</option>${selectOptions(catalog.regions)}</select></label>
          <button class="button button-primary">검색</button>
        </form>
      </div>
      <figure class="market-photo"><img src="/warehouse.webp" alt="입출고 작업을 점검하는 물류센터 운영 담당자" fetchpriority="high"></figure>
    </div>
    <div id="company-filters" class="filters market-filters" aria-label="운영사 분야" role="group">
      <button type="button" data-category="" aria-pressed="true">전체 분야</button>
      ${catalog.categories.map(category => `<button type="button" data-category="${esc(category)}" aria-pressed="false">${esc(category)}</button>`).join("")}
    </div>
    <div class="work-grid">
      <section class="work-list" aria-labelledby="directory-title" tabindex="-1">
        <div class="work-list-header"><h2 id="directory-title">운영사</h2><span id="company-count" role="status"></span></div>
        <div id="companies"></div>
      </section>
      <section class="work-detail" id="company-detail" aria-label="운영사 상세" tabindex="-1"></section>
    </div>
    </section>`;

  const form = document.querySelector("#company-search");
  const list = document.querySelector("#companies");
  const filters = document.querySelector("#company-filters");
  const details = document.querySelector("#company-detail");
  const inspector = inspectorNavigation(list, details, "[data-company]");
  let selected = params.get("company");
  let category = "";

  function showCompany(company) {
    if (!company) {
      details.innerHTML = empty("표시할 운영사가 없습니다.");
      return;
    }
    details.innerHTML = `${backButton("운영사 목록")}<div class="detail-top"><span class="state-tag">${esc(company.category)}</span></div>
      <h2>${esc(company.name)}</h2><p class="detail-meta">${esc(company.description)}</p>
      <dl class="facts"><div><dt>운영 지역</dt><dd>${esc(company.regions.join(" · "))}</dd></div>
        <div><dt>운영 규모</dt><dd>${company.headcount}명</dd></div></dl>
      <div class="detail-copy"><h3>주요 업무</h3><p>${esc(company.jobs.join(" · "))}</p>
        <h3>유사 사업 운영 사례</h3><ul>${company.cases.map(item => `<li>${esc(item)}</li>`).join("")}</ul></div>`;
  }

  function showCompanies() {
    const query = form.elements.query.value.trim().toLocaleLowerCase("ko-KR");
    const region = form.elements.region.value;
    const items = catalog.companies.filter(company =>
      (!category || company.category === category) && (!region || company.regions.includes(region))
      && matchesQuery(query, [company.name, company.category, ...company.regions, ...company.jobs, ...company.cases]));
    const company = items.find(item => item.id === selected) ?? items[0];
    selected = company?.id;
    document.querySelector("#company-count").textContent = catalogError ? "" : `샘플 ${items.length}곳`;
    list.innerHTML = items.length ? items.map(company => `
      <button class="company-row" type="button" data-company="${esc(company.id)}" aria-pressed="${company.id === selected}" aria-controls="company-detail">
        <span class="company-mark" aria-hidden="true">${esc(company.initial)}</span>
        <span><strong>${esc(company.name)}</strong><small>${esc(company.regions.join(" · "))}</small></span>
        <span class="state-tag">${esc(company.category)}</span>
      </button>`).join("") : empty(catalogError ? "운영사 정보를 불러오지 못했습니다. 페이지를 새로고침해 주세요." : "조건에 맞는 운영사가 없습니다. 검색어나 분야를 바꿔보세요.");
    showCompany(company);
    if (!company) inspector.close();
  }

  function filterCompanies() { inspector.close(); showCompanies(); }
  form.addEventListener("submit", event => { event.preventDefault(); filterCompanies(); });
  form.elements.region.addEventListener("change", filterCompanies);
  filters.addEventListener("click", event => {
    const button = event.target.closest("[data-category]");
    if (!button) return;
    category = button.dataset.category;
    filters.querySelectorAll("button").forEach(item => item.setAttribute("aria-pressed", String(item === button)));
    filterCompanies();
  });
  list.addEventListener("click", event => {
    const button = event.target.closest("[data-company]");
    if (!button) return;
    selected = button.dataset.company;
    list.querySelectorAll("[data-company]").forEach(item => item.setAttribute("aria-pressed", String(item === button)));
    showCompany(catalog.companies.find(item => item.id === selected));
    inspector.open();
  });
  showCompanies();
  if (params.get("company") && selected === params.get("company")) inspector.open(false);
}

const bidFilters = {
  all: { label: "전체 공고", match: () => true },
  open: { label: "접수 중", match: bid => bid.deadlineOffset >= 0 },
  urgent: { label: "3일 내 마감", match: bid => bid.deadlineOffset >= 0 && bid.deadlineOffset <= 3 },
  reissue: { label: "재공고", match: bid => Boolean(bid.previousBidId) && bid.deadlineOffset >= 0 },
};

function renderBids() {
  main.innerHTML = `<section class="page-body" aria-labelledby="desk-title">
      <div class="section-head"><div><h1 id="desk-title">입찰공고</h1>
        <p>민간 BPO 공고의 마감일과 참가 자격을 검토하고 RFP를 보관하세요.</p></div></div>
      <div class="toolbar">
        <div id="bid-filters" class="filters" role="group" aria-label="공고 상태">
          ${Object.entries(bidFilters).map(([key, value]) => `<button type="button" data-filter="${key}" aria-pressed="${key === "all"}">${value.label}</button>`).join("")}
        </div>
        <label class="search-box inline-search">${icon("search")}<span class="sr-only">입찰 검색어</span>
          <input type="search" id="bid-search" placeholder="공고명 또는 발주사" maxlength="80"></label>
      </div>
      <div class="work-grid">
        <section class="work-list" aria-label="입찰공고 목록" tabindex="-1">
          <div class="work-list-header"><h2>마감일 순</h2><span id="bid-count" role="status"></span></div>
          <div id="bid-rows"></div>
        </section>
        <section id="bid-detail" class="work-detail" aria-label="선택한 입찰공고 상세" tabindex="-1"></section>
      </div>
    </section>`;

  const rows = document.querySelector("#bid-rows");
  const detail = document.querySelector("#bid-detail");
  const filters = document.querySelector("#bid-filters");
  const search = document.querySelector("#bid-search");
  const inspector = inspectorNavigation(rows, detail, "[data-bid]");
  let filter = "all";
  let selected = params.get("bid");

  function showBid(bid) {
    if (!bid) {
      detail.innerHTML = empty("표시할 공고가 없습니다.");
      return;
    }
    const inArchive = documents.some(item => item.bidId === bid.id);
    detail.innerHTML = `${backButton("입찰공고 목록")}
      <div class="detail-top"><span class="state-tag">${esc(bid.category)}</span>${deadline(bid)}</div>
      <h2>${esc(bid.title)}</h2><p class="detail-meta">${esc(bid.issuer)} · ${esc(bid.location)}</p>
      <dl class="facts"><div><dt>신청 마감</dt><dd>${dateAtOffset(bid.deadlineOffset)}</dd></div>
        <div><dt>운영 규모</dt><dd>${bid.headcount}명</dd></div>
        <div><dt>계약 기간</dt><dd>${esc(bid.contract)}</dd></div></dl>
      <div class="attached"><span class="feature-icon">${icon("file")}</span>
        <div><strong>제안요청서 (RFP)</strong><small>체험용 텍스트 문서</small></div>
        ${inArchive ? `<a class="button button-light" href="${links.archive}&doc=${encodeURIComponent(`bid:${bid.id}`)}">${icon("check")} 보관함에서 보기</a>` :
          `<button type="button" class="button button-primary" id="save-bid"${database ? "" : " disabled"}>${icon("archive")} RFP 저장</button>`}
      </div>
      <div class="detail-copy"><h3>업무 범위</h3><p>${esc(bid.scope)}</p>
        <h3>참가 자격</h3><ul>${bid.eligibility.map(item => `<li>${esc(item)}</li>`).join("")}</ul></div>
      ${database ? "" : '<p class="storage-message">이 브라우저에서 RFP 보관함을 열 수 없습니다.</p>'}`;
  }

  function showBids() {
    const query = search.value.trim().toLocaleLowerCase("ko-KR");
    const items = catalog.bids.filter(bid => bidFilters[filter].match(bid) &&
      matchesQuery(query, [bid.title, bid.issuer, bid.category, bid.location])).sort((first, second) =>
      (first.deadlineOffset < 0) - (second.deadlineOffset < 0) || first.deadlineOffset - second.deadlineOffset);
    const bid = items.find(item => item.id === selected) ?? items[0];
    selected = bid?.id;
    document.querySelector("#bid-count").textContent = `샘플 ${items.length}건`;
    rows.innerHTML = items.length ? items.map(item => `
      <button type="button" class="bid-row" data-bid="${esc(item.id)}" aria-pressed="${item.id === selected}">
        <span><strong>${esc(item.title)}</strong><small>${esc(item.region)} · ${esc(item.issuer)}${item.previousBidId ? " · 재공고" : ""}</small></span>
        ${deadline(item)}
      </button>`).join("") : empty(catalogError ? "공고를 불러오지 못했습니다. 페이지를 새로고침해 주세요." : "해당 조건의 공고가 없습니다.");
    showBid(bid);
    if (!bid) inspector.close();
  }

  function filterBids() { inspector.close(); showBids(); }
  filters.addEventListener("click", event => {
    const button = event.target.closest("[data-filter]");
    if (!button) return;
    filter = button.dataset.filter;
    filters.querySelectorAll("button").forEach(item => item.setAttribute("aria-pressed", String(item === button)));
    filterBids();
  });
  search.addEventListener("input", filterBids);
  rows.addEventListener("click", event => {
    const button = event.target.closest("[data-bid]");
    if (!button) return;
    selected = button.dataset.bid;
    rows.querySelectorAll("[data-bid]").forEach(item => item.setAttribute("aria-pressed", String(item === button)));
    showBid(catalog.bids.find(item => item.id === selected));
    inspector.open();
  });
  detail.addEventListener("click", event => {
    const button = event.target.closest("#save-bid");
    if (!button || !database) return;
    const bid = catalog.bids.find(item => item.id === selected);
    archiveAction(button, async () => {
      await addSampleIfMissing(sampleDocument(bid));
      await refreshDocuments();
      if (selected === bid.id) {
        showBid(bid);
        detail.querySelector(".attached a")?.focus({ preventScroll: true });
      }
      notify("샘플 RFP를 보관함에 저장했습니다.");
    });
  });
  showBids();
  if (params.get("bid") && selected === params.get("bid")) inspector.open(false);
}

function fileSize(bytes) {
  if (bytes >= 1_000_000) return `${countFormat.format(bytes / 1_000_000)} MB`;
  if (bytes >= 1_000) return `${countFormat.format(bytes / 1_000)} KB`;
  return `${bytes} B`;
}

function download(item) {
  const url = URL.createObjectURL(item.file);
  const link = document.createElement("a");
  link.href = url;
  link.download = item.filename;
  document.body.append(link);
  link.click();
  link.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

function renderArchive() {
  main.innerHTML = `<section class="page-body" aria-labelledby="archive-title">
      <div class="section-head">
        <div><h1 id="archive-title">RFP 보관함</h1><p>제안요청서의 검토 상태와 관련 메모를 관리하세요.</p></div>
        <button type="button" class="button button-primary" id="add-file"${database ? "" : " disabled"}>${icon("plus")} 파일 추가</button>
      </div>
      ${database ? "" : '<p class="storage-message" role="alert">이 브라우저에서 보관함을 열 수 없습니다. 브라우저 저장소를 허용한 뒤 페이지를 새로고침해 주세요.</p>'}
      <div class="toolbar archive-toolbar">
        <div id="archive-filters" class="filters" role="group" aria-label="RFP 검토 상태">
          ${Object.entries({ all: "전체 문서", ...states }).map(([key, value]) => `
            <button type="button" data-status="${key}" aria-pressed="${key === "all"}">${value}<span data-total="${key}"></span></button>`).join("")}
        </div>
        <div class="archive-tools">
          <label class="search-box inline-search">${icon("search")}<span class="sr-only">RFP 검색어</span>
            <input type="search" id="rfp-search" placeholder="문서명 또는 메모" maxlength="80"></label>
          <label><span class="sr-only">문서 정렬</span><select id="archive-order">
            <option value="status">상태별</option><option value="latest">최근 저장순</option><option value="title">제목순</option>
          </select></label>
        </div>
      </div>
      <div class="work-grid">
        <section class="work-list" aria-label="RFP 문서 목록" tabindex="-1">
          <div class="work-list-header"><h2>문서</h2><span role="status" id="archive-count"></span></div><div id="archive-rows"></div>
        </section>
        <section id="archive-detail" class="work-detail" aria-label="선택한 RFP 상세" tabindex="-1"></section>
      </div>
      <p class="archive-privacy">${icon("archive")} 파일과 메모는 이 브라우저에 보관됩니다.</p>
    </section>
    <dialog id="upload-dialog" aria-labelledby="upload-title">
      <form id="upload-form">
        <div class="dialog-head"><h2 id="upload-title">RFP 파일 추가</h2><button type="button" class="icon-button" id="close-upload" aria-label="닫기">${icon("close")}</button></div>
        <label class="field">파일 선택<input type="file" name="document" accept="${extensions.map(ext => `.${ext}`).join(",")}" required aria-describedby="file-hint"></label>
        <p id="file-hint" class="field-hint">PDF, Word, 한글, Excel, PowerPoint, 텍스트, ZIP · 최대 20 MB</p>
        <label class="field">문서명 <span>(선택)</span><input name="title" maxlength="100" placeholder="비워두면 파일명을 사용합니다"></label>
        <p class="field-error" id="upload-error" role="alert" hidden></p>
        <div class="dialog-actions"><button type="button" class="button button-light" id="cancel-upload">취소</button>
          <button class="button button-primary" id="upload-submit">${icon("plus")} 보관함에 추가</button></div>
      </form>
    </dialog>`;

  const rows = document.querySelector("#archive-rows");
  const detail = document.querySelector("#archive-detail");
  const filters = document.querySelector("#archive-filters");
  const search = document.querySelector("#rfp-search");
  const order = document.querySelector("#archive-order");
  const inspector = inspectorNavigation(rows, detail, "[data-doc]");
  const dialog = document.querySelector("#upload-dialog");
  const form = document.querySelector("#upload-form");
  const uploadError = document.querySelector("#upload-error");
  let filter = "all";
  let selected = params.get("doc");
  const drafts = new Map();

  function showDocument(item) {
    if (!item) {
      detail.innerHTML = empty("문서를 선택하면 상세 정보가 표시됩니다.");
      return;
    }
    const draft = drafts.get(item.id) ?? item;
    detail.innerHTML = `${backButton("RFP 목록")}
      <div class="detail-top"><span class="state-tag ${item.status}">${states[item.status]}</span>
        <span class="sample-label">${item.source === "sample" ? "샘플 RFP" : "직접 추가"}</span></div>
      <h2>${esc(item.title)}</h2>
      <p class="detail-meta">${esc(item.filename)} · ${fileSize(item.file.size)}</p>
      <form id="document-form" class="document-form">
        <label class="field">검토 상태<select name="status">${statusOptions(draft.status)}</select></label>
        <label class="field">검토 메모<textarea name="note" maxlength="1000" rows="3" placeholder="확인할 요건이나 다음 작업을 기록하세요.">${esc(draft.note)}</textarea></label>
        <div class="document-actions"><button class="button button-primary" id="save-document">변경사항 저장</button>
          <button type="button" class="button button-light" id="download-document">${icon("download")} 파일 다운로드</button></div>
      </form>
      <div class="document-bottom">
        ${item.bidId ? `<a class="text-link" href="${links.bids}&bid=${encodeURIComponent(item.bidId)}">공고 보기 ${icon("arrow")}</a>` : ""}
        <details class="remove-document"><summary>문서 삭제</summary>
          <p>이 문서와 검토 메모를 보관함에서 삭제합니다.</p><button type="button" class="button button-danger" id="remove-document">삭제 확인</button>
        </details>
      </div>`;
  }

  function documentRows(items) {
    return items.map(item => `
      <button type="button" class="document-row" data-doc="${esc(item.id)}" aria-pressed="${item.id === selected}">
        <span class="doc-icon">${icon("file")}</span>
        <span><strong>${esc(item.title)}</strong><small>${item.source === "sample" ? "샘플 RFP" : "직접 추가"} · ${dateFormat.format(item.savedAt)}</small></span>
        <span class="state-tag ${item.status}">${states[item.status]}</span>
      </button>`).join("");
  }

  function showArchive() {
    const query = search.value.trim().toLocaleLowerCase("ko-KR");
    const items = documents.filter(item => (filter === "all" || item.status === filter)
      && matchesQuery(query, [item.title, item.filename, item.note]));
    if (order.value === "title") items.sort((first, second) => first.title.localeCompare(second.title, "ko"));
    const groups = order.value === "status" && filter === "all"
      ? Object.entries(states).map(([status, label]) => ({ status, label, items: items.filter(item => item.status === status) })).filter(group => group.items.length)
      : [];
    const firstItem = groups[0]?.items[0] ?? items[0];
    const item = items.find(document => document.id === selected) ?? firstItem;
    selected = item?.id;
    filters.querySelectorAll("[data-total]").forEach(total => {
      const status = total.dataset.total;
      total.textContent = status === "all" ? documents.length : documents.filter(item => item.status === status).length;
    });
    document.querySelector("#archive-count").textContent = `${items.length}건`;
    rows.innerHTML = groups.length ? groups.map(group => `
      <section class="review-group" aria-label="${group.label}">
        <h3><span class="status-dot ${group.status}"></span>${group.label}<span class="group-count">${group.items.length}</span></h3>
        ${documentRows(group.items)}
      </section>`).join("") : items.length ? documentRows(items) :
      empty(documents.length ? "검색 조건에 해당하는 문서가 없습니다." : "보관된 RFP가 없습니다. 파일을 추가하거나 입찰공고에서 RFP를 저장하세요.");
    showDocument(item);
    if (!item) inspector.close();
  }

  function chooseFilter(value) {
    filter = value;
    filters.querySelectorAll("[data-status]").forEach(item => item.setAttribute("aria-pressed", String(item.dataset.status === filter)));
  }

  function filterArchive() { inspector.close(); showArchive(); }
  document.querySelector("#add-file").addEventListener("click", () => { if (database) dialog.showModal(); });
  document.querySelector("#close-upload").addEventListener("click", () => dialog.close());
  document.querySelector("#cancel-upload").addEventListener("click", () => dialog.close());
  dialog.addEventListener("close", () => { form.reset(); uploadError.hidden = true; });
  form.addEventListener("submit", event => {
    event.preventDefault();
    if (!database) return;
    const file = form.elements.document.files[0];
    const extension = file?.name.split(".").pop().toLowerCase();
    if (!file?.size || !extensions.includes(extension) || file.size > maxFileBytes) {
      uploadError.hidden = false;
      uploadError.textContent = !file?.size ? "내용이 있는 파일을 선택해 주세요."
        : !extensions.includes(extension) ? "지원하는 파일 형식을 선택해 주세요." : "20 MB 이하의 파일을 선택해 주세요.";
      form.elements.document.focus();
      return;
    }
    uploadError.hidden = true;
    const item = {
      id: crypto.randomUUID(), source: "upload", filename: file.name, file,
      title: form.elements.title.value.trim() || file.name,
      status: "pending", note: "", savedAt: Date.now(),
    };
    archiveAction(document.querySelector("#upload-submit"), async () => {
      await archiveTransaction("readwrite", store => store.add(item));
      await refreshDocuments();
      chooseFilter("all");
      search.value = "";
      selected = item.id;
      showArchive();
      inspector.open(false);
      dialog.close();
      notify("RFP 파일을 추가했습니다.");
    }, message => {
      uploadError.hidden = false;
      uploadError.textContent = message;
    });
  });
  filters.addEventListener("click", event => {
    const button = event.target.closest("[data-status]");
    if (button) { chooseFilter(button.dataset.status); filterArchive(); }
  });
  search.addEventListener("input", filterArchive);
  order.addEventListener("change", filterArchive);
  rows.addEventListener("click", event => {
    const button = event.target.closest("[data-doc]");
    if (!button) return;
    selected = button.dataset.doc;
    rows.querySelectorAll("[data-doc]").forEach(item => item.setAttribute("aria-pressed", String(item === button)));
    showDocument(documents.find(item => item.id === selected));
    inspector.open();
  });
  detail.addEventListener("input", event => {
    const fields = event.target.form?.elements;
    if (selected && fields?.status) drafts.set(selected, { status: fields.status.value, note: fields.note.value });
  });
  detail.addEventListener("submit", event => {
    if (event.target.id !== "document-form" || !database) return;
    event.preventDefault();
    const fields = event.target.elements;
    const id = selected;
    const status = fields.status.value;
    archiveAction(document.querySelector("#save-document"), async () => {
      const previous = await updateDocument(id, status, fields.note.value.trim());
      drafts.delete(id);
      await refreshDocuments();
      if (selected === id && previous && filter !== "all" && filter !== status) chooseFilter(status);
      showArchive();
      (detail.querySelector("#save-document") ?? rows.querySelector("[data-doc]") ?? search).focus({ preventScroll: true });
      notify(previous ? "검토 상태와 메모를 저장했습니다." : "이 문서는 이미 삭제되었습니다.");
    });
  });
  detail.addEventListener("click", event => {
    const item = documents.find(document => document.id === selected);
    if (!item) return;
    if (event.target.closest("#download-document")) download(item);
    const remove = event.target.closest("#remove-document");
    if (remove && database) archiveAction(remove, async () => {
      await archiveTransaction("readwrite", store => store.delete(item.id));
      drafts.delete(item.id);
      await refreshDocuments();
      inspector.close();
      showArchive();
      (rows.querySelector("[data-doc]") ?? search).focus({ preventScroll: true });
      notify("RFP 문서를 삭제했습니다.");
    });
  });
  showArchive();
  if (params.get("doc") && selected === params.get("doc")) inspector.open(false);
}

async function start() {
  document.querySelectorAll("[data-icon]").forEach(element => { element.innerHTML = icon(element.dataset.icon); });
  setupRail();
  if (view === "welcome") {
    renderWelcome();
    main.removeAttribute("aria-busy");
  }
  try {
    const response = await fetch("/catalog.json");
    if (!response.ok) throw new Error("Catalog unavailable");
    catalog = await response.json();
  } catch {
    catalogError = true;
  }
  if (view === "welcome") populateWelcomePreview();
  const seed = [
    ["asan-production", "reviewing", 0],
    ["gimpo-inspection-reissue", "pending", 1],
    ["yeouido-dining", "completed", 2],
  ].flatMap(([id, status, days]) => {
    const bid = catalog.bids.find(item => item.id === id);
    return bid ? [sampleDocument(bid, status, days)] : [];
  });
  try {
    database = await openArchive(seed);
    await refreshDocuments();
  } catch {
    database?.close();
    database = undefined;
  }
  if (view !== "welcome") {
    ({ market: renderMarket, bids: renderBids, archive: renderArchive })[view]();
    main.removeAttribute("aria-busy");
  }
  updateCounts();
  setupWorkspaceSearch();
}

start();
