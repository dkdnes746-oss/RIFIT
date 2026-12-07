(() => {
"use strict";

const {demoApi, demoCompanies, demoOwner} = window.rifitProposalDemo;
const integrated = Boolean(document.querySelector("#embedded-catalog"));
const route = integrated ? new URL(location.hash.slice(1), "https://rifit.invalid") : new URL(location.href);
const href = (query = "") => integrated ? `#/work${query}` : query || "./";
const activeRole = document.documentElement.dataset.rifitRole;
const buyerSide = activeRole !== "supplier";
const proKey = `rifit-pro-trial-${activeRole}`;
const inboxKey = "rifit-a-inbox-invitation";
const sampleInvite = "example-supplier-2";
const hasPro = () => !integrated || localStorage.getItem(proKey) === "active";

const output = document.querySelector("#workspace");
const feedback = document.querySelector("#feedback");
const params = route.searchParams;
const tab = params.get("tab") || "exchange";
const storeKey = "rifit-demo-work-requests";
const esc = value => String(value ?? "").replace(/[&<>"']/g, char => (
  {"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"}[char]
));
const input = (label, name, options = "") => `<label>${label}<input name="${name}" ${options}></label>`;
const area = (label, name, options = "") => `<label>${label}<textarea name="${name}" ${options}></textarea></label>`;
const button = label => `<button class="button primary" type="submit">${label}</button>`;
const message = text => { feedback.textContent = text; };
const panel = contents => `<div class="work-panel">${contents}</div>`;
const link = (id, role = "buyer") => href(
  `?tab=exchange&id=${encodeURIComponent(id)}${integrated ? `&view=${role}&role=${role}` : ""}`
);
const savedRequestLink = record => {
  if (record.id) return link(record.id);
  const previous = new URL(record.link, "https://rifit.invalid");
  const query = previous.hash.startsWith("#/work") ? previous.hash.split("?")[1] : previous.search;
  const id = new URLSearchParams(query).get("id");
  return id ? link(id) : href("?tab=mine");
};
const records = () => JSON.parse(localStorage.getItem(storeKey) || "[]");
const companyLines = value => value.split("\n").map(name => name.trim()).filter(Boolean);

function api(action, data) {
  if (integrated && action === "evaluate" && !hasPro()) throw new Error("원청 PRO 체험을 먼저 시작하세요.");
  return demoApi(action, integrated ? {...data, role: activeRole, pro: hasPro()} : {...data, pro: hasPro()});
}

function form(id, handler) {
  const node = document.getElementById(id);
  node.addEventListener("submit", async event => {
    event.preventDefault();
    const control = event.submitter;
    if (control) control.disabled = true;
    message("");
    try {
      await handler(Object.fromEntries(new FormData(node)), node, control);
    } catch (error) {
      message(error.message);
    } finally {
      if (control) control.disabled = false;
    }
  });
}

function showLinks(invitations) {
  document.querySelector("#links").innerHTML = invitations.map(item =>
    `<a href="${esc(link(item.id, "supplier"))}">${esc(item.name)} · 업체 화면 열기</a>`
  ).join("");
}

const fixedCriteria = [
  {name: "운영 인력 계획", points: 35, required: true},
  {name: "유사 운영 실적", points: 30, required: false},
  {name: "비용과 별도 조건", points: 35, required: false},
];

function criteriaControls(initial) {
  const rows = document.querySelector("#criteria-rows");
  const add = document.querySelector("#add-criterion");
  const total = document.querySelector("#points-total");
  let sequence = 0;
  const read = () => [...rows.children].map(row => ({
    name: row.querySelector("[data-criterion-name]").value.trim(),
    points: Number(row.querySelector("[data-points]").value),
    required: row.dataset.required === "true",
  }));
  function update() {
    const sum = read().reduce((amount, item) => amount + item.points, 0);
    total.textContent = `합계 ${sum} / 100점`;
    total.dataset.valid = sum === 100;
    add.disabled = rows.children.length >= 12;
  }

  function append(item, fixed) {
    const index = ++sequence;
    const row = document.createElement("div");
    row.className = "criterion-row";
    row.dataset.required = item.required === true;
    const label = fixed ? item.name : `자율 항목 ${index - fixedCriteria.length}`;
    row.innerHTML = fixed
      ? `<div class="criterion-name">${esc(item.name)}${item.required ? ' <small>필수 요건</small>' : ""}
        <input type="hidden" data-criterion-name value="${esc(item.name)}"></div>`
      : `<label>자율 평가 항목<input data-criterion-name required maxlength="120" value="${esc(item.name)}"></label>`;
    row.insertAdjacentHTML("beforeend", `<label class="criterion-score">배점<input data-points
      aria-label="${esc(label)} 배점" type="number" min="1" max="100" required value="${esc(item.points)}"></label>
      ${fixed ? "" : '<button type="button" class="button outline compact-button" data-remove>삭제</button>'}`);
    rows.append(row);
    update();
    return row;
  }

  for (const item of fixedCriteria) {
    const stored = initial.find(criterion => criterion.name === item.name);
    append(stored || (initial.length ? {...item, points: ""} : item), true);
  }
  initial.filter(item => !fixedCriteria.some(fixed => fixed.name === item.name)).forEach(item => append(item, false));
  add.onclick = () => append({name: "", points: "", required: false}, false).querySelector("input").focus();
  rows.addEventListener("input", update);
  rows.addEventListener("click", event => {
    if (!event.target.closest("[data-remove]")) return;
    event.target.closest(".criterion-row").remove();
    update();
    add.focus();
  });
  return read;
}

function legacyCriteria(value) {
  return companyLines(value || "").map(line => {
    const [name, points, required] = line.split("|").map(part => part.trim());
    return {name, points: Number(points), required: required === "필수"};
  }).filter(item => item.name && Number.isInteger(item.points) && item.points > 0);
}

function invitationControls(firstCompany) {
  const list = document.querySelector("#company-chips");
  const direct = document.querySelector("#direct-company");
  const load = document.querySelector("#load-favorites");
  const feedback = document.querySelector("#favorites-feedback");
  const selected = new Set(firstCompany ? [firstCompany] : []);

  function render() {
    list.innerHTML = [...selected].map(name => `<li><span>${esc(name)}</span>
      <button type="button" data-remove-company="${esc(name)}" aria-label="${esc(name)} 초대에서 제외">×</button></li>`).join("");
    list.hidden = selected.size === 0;
  }

  function appendDirect() {
    const name = direct.value.trim();
    if (!name) return;
    selected.add(name);
    direct.value = "";
    render();
  }

  load.onclick = () => {
    const favorites = window.rifitCompanyFavorites.read();
    const before = selected.size;
    favorites.forEach(name => selected.add(name));
    render();
    feedback.textContent = !favorites.length
      ? "찜한 운영업체가 없습니다. 업체 찾기에서 먼저 찜해 주세요."
      : selected.size > before ? `찜한 업체 ${selected.size - before}곳을 불러왔습니다.` : "찜한 업체가 이미 초대 목록에 있습니다.";
  };
  document.querySelector("#add-company").onclick = appendDirect;
  direct.addEventListener("keydown", event => {
    if (event.key !== "Enter") return;
    event.preventDefault();
    appendDirect();
  });
  list.addEventListener("click", event => {
    const control = event.target.closest("[data-remove-company]");
    if (!control) return;
    selected.delete(control.dataset.removeCompany);
    render();
    load.focus();
  });
  render();
  return () => [...new Set([...selected, direct.value.trim()].filter(Boolean))];
}

async function createScreen() {
  output.innerHTML = `<h1>제안서 요청하기</h1><p class="work-muted">업무 요청서 한 건을 여러 업체에 보내고, 받은 제안서를 한 곳에서 비교합니다.</p>
    <form id="create" class="work-panel work-stack">
      ${input("요청 제목", "title", 'required maxlength="150"')}
      ${area("업무 범위 및 운영 조건", "scope", 'required maxlength="5000"')}
      <div class="work-grid">
        ${input("지역", "region")}${input("예상 인원", "headcount")}
        ${input("운영 시작 희망일", "start", 'type="date"')}${input("예산 범위 · 선택", "budget")}
        ${input("계약 기간 · 개월, 선택", "months", 'type="number" min="1" max="120"')}
        ${input("제안 마감 · 한국시간", "deadline", 'type="datetime-local" required')}
      </div>
      <fieldset><legend>평가 기준과 배점</legend>
        <div id="criteria-rows" class="work-stack"></div>
        <div class="work-actions work-control-footer">
          <button type="button" id="add-criterion" class="button outline compact-button">+ 자율 항목 추가</button>
          <output id="points-total" aria-live="polite"></output>
        </div>
      </fieldset>
      <fieldset><legend>초대할 운영업체</legend>
        <div class="work-actions">
          <button type="button" id="load-favorites" class="button outline compact-button">찜 운영업체 불러오기</button>
          ${integrated ? '<a href="#/companies">업체 찾기</a>' : ""}
        </div>
        <p id="favorites-feedback" class="work-muted" aria-live="polite"></p>
        <ul class="company-chips" id="company-chips" aria-label="초대할 업체"></ul>
        <div class="work-actions">
          <label class="compact-company">업체명 직접 입력<input id="direct-company" maxlength="100" placeholder="업체명"></label>
          <button type="button" id="add-company" class="button outline compact-button">업체 추가</button>
        </div>
      </fieldset>
      <div>${button("요청 생성 및 초대 링크 받기")}</div>
    </form><div id="created"></div>`;
  const previous = params.has("copy") ? records()[Number(params.get("copy"))]?.template : null;
  if (previous) {
    const node = document.querySelector("#create");
    for (const name of ["title", "scope", "region", "headcount", "start", "budget", "months"]) {
      node.elements.namedItem(name).value = previous[name] || "";
    }
  }
  const criteria = criteriaControls(previous?.criteria || legacyCriteria(previous?.rubric));
  const companies = invitationControls(params.get("company")?.trim());
  form("create", async data => {
    const evaluation = criteria();
    if (new Set(evaluation.map(item => item.name)).size !== evaluation.length) {
      throw new Error("같은 이름의 평가 항목은 한 번만 입력해 주세요.");
    }
    const result = await api("create", {...data, companies: companies(), criteria: evaluation});
    const ownerLink = link(result.id);
    const saved = records();
    const {title, scope, region, headcount, start, budget, months} = data;
    saved.unshift({id: result.id, title, template: {title, scope, region, headcount, start, budget, months, criteria: evaluation}});
    localStorage.setItem(storeKey, JSON.stringify(saved));
    document.querySelector("#created").innerHTML = panel(`<h2>제안 요청이 생성되었습니다</h2>
      <p>아래 링크를 같은 브라우저에서 열면 업체 역할로 참여하거나 제안할 수 있습니다.</p>
      <div class="work-stack" id="links"></div><p><a href="${esc(ownerLink)}">내 요청 관리 열기</a></p>`);
    showLinks(result.invitations);
    node.hidden = true;
    message("요청을 저장했습니다.");
  });

}

function dateLabel(date) {
  return date ? new Date(date).toLocaleString("ko-KR", {timeZone: "Asia/Seoul", dateStyle: "short", timeStyle: "short"}) : "—";
}

function dueLabel(date) {
  const zone = {timeZone: "Asia/Seoul"};
  const calendarDay = value => new Intl.DateTimeFormat("sv-SE", zone).format(new Date(value));
  const days = (Date.parse(calendarDay(date)) - Date.parse(calendarDay(Date.now()))) / 86400000;
  return Date.parse(date) <= Date.now() ? "마감" : days ? `D-${days}` : "오늘 마감";
}

function filterPanel(title, choices) {
  return `<label class="compact-company">${title}<select id="status-filter">
    <option value="">전체</option>${choices.map(choice => `<option>${choice}</option>`).join("")}
  </select></label>`;
}

async function mine() {
  const requests = await api("owner-list");
  const saved = records();
  output.innerHTML = `<h1>제안 관리</h1><p class="work-muted">마감일 순으로 요청과 제안 접수 현황을 확인합니다.</p>
    <div class="work-actions">
      <a class="button primary" href="${href("?tab=create")}">새 제안 요청</a>
      <a class="button outline" href="${href("?tab=exchange")}">예시 제안 비교</a>
    </div><div class="work-control-footer">${filterPanel("진행 상태", ["접수 중", "심사 중", "선정 완료"])}</div>
    <div id="owner-requests" class="work-grid"></div>`;
  const filter = document.querySelector("#status-filter");
  function render() {
    const visible = requests.filter(item => !filter.value || item.status === filter.value);
    document.querySelector("#owner-requests").innerHTML = visible.map(item => {
      const index = saved.findIndex(row => savedRequestLink(row) === link(item.id));
      return panel(`<p class="market-label">${esc(item.status)} · ${dueLabel(item.deadline)}</p>
        <h2>${esc(item.title)}</h2><p class="work-muted">마감 ${esc(dateLabel(item.deadline))}</p>
        <p>초대 <strong>${item.invited}곳</strong> · 참여 예정 <strong>${item.participating}곳</strong> · 제안 제출 <strong>${item.submitted}곳</strong></p>
        <progress aria-label="초대 대비 제출" value="${item.submitted}" max="${Math.max(1, item.invited)}"></progress>
        <div class="work-actions"><a href="${esc(link(item.id))}">요청 상세·비교</a>
        <a href="${esc(link(item.id) + "&section=invitations")}">초대 현황</a>
        ${index < 0 ? "" : `<a href="${href(`?tab=create&copy=${index}`)}">요청서 복제</a>`}</div>`);
    }).join("") || panel("선택한 상태의 요청이 없습니다.");
  }
  filter.addEventListener("change", render);
  render();
}

function inboxStatus(item) {
  if (item.closed) return "마감";
  if (item.submitted) return "제출 완료";
  if (item.draft || item.participation === "참여 예정") return "준비 중";
  return item.participation === "참여 어려움" ? "참여 안 함" : "미응답";
}

async function inbox() {
  const id = sessionStorage.getItem(inboxKey) || sampleInvite;
  let requests;
  try {
    requests = await api("inbox", {id});
  } catch (error) {
    if (id === sampleInvite) throw error;
    sessionStorage.removeItem(inboxKey);
    return inbox();
  }
  output.innerHTML = `<h1>받은 요청</h1><p class="work-muted">${esc(requests[0]?.name || "")} · 마감일 순으로 확인합니다.</p>
    ${filterPanel("요청 상태", ["미응답", "준비 중", "제출 완료", "마감", "참여 안 함"])}
    <div id="supplier-requests" class="work-panel work-scroll"></div>`;
  const filter = document.querySelector("#status-filter");
  function render() {
    const visible = requests.filter(item => !filter.value || inboxStatus(item) === filter.value);
    document.querySelector("#supplier-requests").innerHTML = `<table><thead><tr><th scope="col">받은 요청</th>
      <th scope="col">마감</th><th scope="col">상태</th><th scope="col">다음 행동</th></tr></thead><tbody>
      ${visible.map(item => `<tr><th scope="row">${esc(item.title)}</th><td>${dueLabel(item.deadline)}<br>${esc(dateLabel(item.deadline))}</td>
        <td>${inboxStatus(item)}</td><td><a href="${esc(link(item.id, "supplier"))}">
        ${item.submitted ? "제출 내역 보기" : item.closed ? "요청 상세 열기" : item.draft ? "작성 이어서 하기" : item.participation === "참여 예정" ? "제안 작성" : "참여 회신"}</a></td></tr>`).join("")}
      ${!visible.length ? '<tr><td colspan="4">선택한 상태의 요청이 없습니다.</td></tr>' : ""}</tbody></table>`;
  }
  filter.addEventListener("change", render);
  render();
}
const labels = {staff: "투입 인원", hours: "운영 시간", start: "시작 가능일", monthly: "월 운영비", extras: "별도 조건·비용", alternative: "대안"};

function supplier(result, required) {
  const item = result.invitations[0];
  const draft = item.draft || item.proposal || {};
  const stage = item.submitted && !item.revision ? "제안 제출" : item.draft || item.participation === "참여 예정" ? "제안 작성" : "참여 회신";
  return panel(`<h2>${esc(item.name)}의 응답</h2><p>${esc(item.participation || "미응답")} · ${item.submitted ? "제안서 제출 완료" : "제안서 미제출"}</p>
    <ol class="step-list" aria-label="제출 단계">${["참여 회신", "제안 작성", "제안 제출"].map(label =>
      `<li${label === stage ? ' aria-current="step"' : ""}>${label}</li>`).join("")}</ol>
    ${item.revision ? `<p class="demo-notice"><strong>보완 요청</strong> · ${esc(item.revision)}</p>` : ""}
    ${item.submitted ? `<details><summary>제출 내역 보기 · ${esc(dateLabel(item.submittedAt))}</summary>
      <dl>${Object.entries(labels).map(([key, label]) => `<div><dt>${label}</dt><dd>${esc(item.proposal[key] || "—")}</dd></div>`).join("")}</dl></details>` : ""}
    ${result.closed && !item.revision ? "<p>제출이 마감되었습니다.</p>" : `
      ${result.closed ? "" : `<form id="participation" class="work-stack"><label>참여 의사<select name="participation">
        <option${item.participation === "참여 예정" ? " selected" : ""}>참여 예정</option>
        <option${item.participation === "참여 어려움" ? " selected" : ""}>참여 어려움</option></select></label><div>${button("참여 회신")}</div></form>`}
      <hr><form id="submit" class="work-stack">
        <div class="work-grid">${Object.entries(labels).map(([key, label]) => input(label, key, `${["extras", "alternative"].includes(key) ? "" : "required"} value="${esc(draft[key])}"`)).join("")}
        ${input("초기비 · 만 원, 선택", "initialCost", `type="number" min="0" value="${esc(draft.initialCost)}"`)}</div>
        <label>유사 운영 실적·증빙<textarea name="experience">${esc(draft.experience || "")}</textarea></label>
        <div><button class="button outline" type="button" id="reuse-profile">내 업체 운영 사례 가져오기</button></div>
        ${required.map((criterion, index) => `<label>${esc(criterion.name)}<select name="requirement">
          ${["충족", "조건부 충족", "미충족"].map(answer => `<option ${answer === draft.requirements?.[index] ? "selected" : ""}>${answer}</option>`).join("")}</select></label>`).join("")}
        <div class="work-actions"><button class="button outline" type="submit" id="save-proposal" formnovalidate>임시저장</button>
          ${button(item.submitted ? "수정 제안서 제출" : "제안서 제출")}</div>
      </form>`}`);
}

function scoreComparison(result) {
  const submitted = result.invitations.filter(item => item.submitted);
  if (!submitted.length) return "";
  function table(title, scores) {
    return `<h3>${title}</h3><div class="work-scroll"><table class="score-table"><thead><tr>
      <th scope="col">평가 항목</th>${submitted.map(item => `<th scope="col">${esc(item.name)}</th>`).join("")}</tr></thead>
      <tbody>${result.details.criteria.map((criterion, index) => `<tr><th scope="row">${esc(criterion.name)} · ${criterion.points}점</th>
        ${submitted.map(item => {
          const value = scores(item)?.[index];
          return `<td>${value == null ? "미평가" : `<strong>${value} / ${criterion.points}점</strong><progress aria-label="${esc(criterion.name)} ${esc(item.name)}" value="${value}" max="${criterion.points}"></progress>`}</td>`;
        }).join("")}</tr>`).join("")}
      <tr><th scope="row">총점</th>${submitted.map(item => {
        const values = scores(item);
        return `<td>${values ? `<strong>${values.reduce((sum, points) => sum + points, 0)} / 100점</strong>` : "미평가"}</td>`;
      }).join("")}</tr></tbody></table></div>`;
  }
  return panel(`<h2>평가 점수 비교</h2>
    ${hasPro() ? table("AI 예비 점수 · 예시", item => item.aiScores) : `<p><a href="${href("?tab=plans")}">PRO 체험으로 AI 예비 점수 보기</a></p>`}
    ${table("심사자 확정 점수", item => item.review?.scores)}
    ${submitted.filter(item => item.review).map(item => `<details><summary>${esc(item.name)} 심사 근거</summary><p class="work-text">${esc(item.review.reason)}</p></details>`).join("")}`);
}

function contractTotal(item, months) {
  const amount = item?.monthly?.match(/^([0-9]+(?:,[0-9]{3})*)\s*만\s*원$/);
  if (!amount || !months || !item.initialCost || !/^\d+$/.test(item.initialCost)) return "—";
  const total = Number(amount[1].replaceAll(",", "")) * Number(months) + Number(item.initialCost);
  return Number.isSafeInteger(total) && total >= 0 ? `${total.toLocaleString("ko-KR")}만 원` : "—";
}

function buyer(result, required) {
  const rows = result.invitations.map(item => `<tr><th scope="row">${esc(item.name)}</th>
    <td>${esc(item.participation || "미응답")} · ${item.submitted ? "제출" : "미제출"}</td>
    ${Object.keys(labels).map(key => `<td>${esc(item.proposal?.[key] || "—")}</td>`).join("")}
    <td>${item.proposal?.initialCost ? `${esc(item.proposal.initialCost)}만 원` : "—"}</td>
    <td>${esc(contractTotal(item.proposal, result.details.months))}</td>
    <td>${item.proposal ? (item.proposal.requirements || []).map((answer, index) => `<div class="${answer === "충족" ? "" : "requirement-alert"}">${esc(required[index]?.name)} · ${esc(answer)}</div>`).join("") || "—" : "—"}</td>
    <td>${item.review ? `${item.review.total}점` : "—"}${result.selected === item.id ? " · 우선 협의" : ""}</td></tr>`).join("");
  return panel(`<h2>업체 비교</h2>${result.visible ? "" : "<p>마감 후 제안 내용이 공개됩니다.</p>"}
    ${result.closed ? "<p>제안 접수가 종료되었습니다.</p>" : `<form id="reschedule" class="work-actions">
      ${input("마감 변경 · 한국시간", "deadline", 'type="datetime-local" required')}
      ${button("마감 변경 공유")}
      <button class="button outline" type="button" data-action="close">요청 종료</button>
    </form>`}
    <div class="work-scroll"><table><thead><tr><th>업체</th><th>응답</th>${Object.values(labels).map(label => `<th>${label}</th>`).join("")}<th>초기비</th><th>계약 총액</th><th>필수 요건</th><th>확정 점수</th></tr></thead>
    <tbody>${rows}${result.closed ? "" : `<tr><td colspan="${Object.keys(labels).length + 6}">
      <details class="comparison-add">
        <summary>+ 개인 초대 업체 추가</summary>
        <form id="invite" class="work-actions">
          <label class="compact-company">개인 초대 업체명<input name="company" maxlength="100" required></label>
          ${button("비교표에 추가")}
        </form>
      </details>
    </td></tr>`}</tbody></table></div>
    <p class="work-muted">계약 총액은 계약 개월 수, 월 운영비, 초기비가 입력된 경우에만 표시합니다.</p>
    <div id="links" class="work-stack"></div>`) + scoreComparison(result) +
    panel(`<details id="invitation-status"${params.get("section") === "invitations" ? " open" : ""}>
      <summary>업체별 초대 링크 다시 열기</summary>
      <ul>${result.invitations.map(item => `<li>${esc(item.name)} · <a href="${esc(link(item.id, "supplier"))}">업체 화면 열기</a>
        <button class="button outline compact-button" type="button" data-action="copy-invite" data-id="${item.id}" aria-label="${esc(item.name)} 초대 링크 복사">복사</button></li>`).join("")}</ul>
    </details>`) + (hasPro() ? panel('<button class="button outline" type="button" id="export-review">선정 검토표 내려받기</button>') : "") +
    result.invitations.filter(item => item.filename).map(item => panel(`
      <h2>${esc(item.name)} 제안서</h2><div class="work-actions">
        ${item.versions.map(version => `<button class="button outline" data-action="download" data-version="${version}" data-id="${item.id}">이전 제안서 v${version}</button>`).join("")}
        ${result.selected ? "" : `<button class="button outline" data-action="select" data-id="${item.id}">우선 협의 업체 선정</button>`}
      </div>
      ${item.previous?.length ? `<details><summary>수정 전후 제안 비교</summary><div class="work-scroll"><table><thead><tr>
        <th>항목</th><th>직전 제출</th><th>현재 제출</th></tr></thead><tbody>
        ${Object.entries(labels).map(([key, label]) => `<tr><th scope="row">${label}</th><td>${esc(item.previous.at(-1).proposal[key] || "—")}</td><td>${esc(item.proposal[key] || "—")}</td></tr>`).join("")}
        </tbody></table></div></details>` : ""}
      ${result.selected ? "" : `<details><summary>제안 보완 요청</summary>
        ${item.revision ? `<p>${esc(item.revision)}</p>` : ""}
        <form id="revision-${item.id}" class="work-stack">${area("보완 요청 내용", "reason", 'required maxlength="500"')}
          <div>${button("보완 요청 보내기")}</div></form></details>`}
      ${hasPro() ? `<form id="ai-${item.id}" class="work-stack">
        <input type="hidden" name="consent" value="demo">
        <div>${button("AI 요약·예비 점수 체험")}</div>
      </form><div class="work-text" id="analysis-${item.id}"></div>` : `<p><a href="${href("?tab=plans")}">PRO 체험으로 AI 요약과 예비 점수 보기</a></p>`}
      <form id="review-${item.id}" class="work-stack">
        <div class="work-grid">${result.details.criteria.map((criterion, index) => input(`${esc(criterion.name)} · ${criterion.points}점`, "score", `type="number" min="0" max="${criterion.points}" value="${item.review?.scores[index] ?? ""}" required`)).join("")}</div>
        <label>심사 근거<textarea name="reason" required>${esc(item.review?.reason)}</textarea></label>
        <label>현장 확인 결과 · 선택<input name="field" maxlength="200" value="${esc(item.review?.field)}"></label>
        <div>${button("확정 점수 저장")}</div>
      </form>`)).join("");
}

function exportReview(result) {
  const quote = value => {
    const text = String(value ?? "");
    return `"${(/^(?:[\t\r]|\s*[=+@-])/.test(text) ? "'" + text : text).replaceAll('"', '""')}"`;
  };
  const rows = [
    ["요청", "선정 상태", "업체", "월 운영비", "초기비", "계약 총액", "AI 예비 점수", "확정 점수", "심사 근거", "현장 확인"],
    ...result.invitations.filter(item => item.submitted).map(item => [
      result.details.title, item.id === result.selected ? "우선 협의" : "검토", item.name, item.proposal.monthly,
      item.proposal.initialCost, contractTotal(item.proposal, result.details.months),
      item.aiScores?.reduce((sum, score) => sum + score, 0), item.review?.total, item.review?.reason,
      item.review?.field || "미기록",
    ]),
  ];
  const blob = new Blob(["\uFEFF", rows.map(row => row.map(quote).join(",")).join("\r\n")], {type: "text/csv;charset=utf-8"});
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = "RIFIT-선정-검토표.csv";
  anchor.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

async function exchange(newInvitations = []) {
  const id = params.get("id") || (buyerSide ? demoOwner : sampleInvite);
  const request = (action, data) => api(action, {id, ...data});
  const result = await request("view");
  if (integrated && !result.owner) sessionStorage.setItem(inboxKey, id);
  const details = result.details;
  const required = details.criteria.filter(item => item.required);
  output.innerHTML = `<h1>${esc(details.title)}</h1>
    ${panel(`<h2>요청 내용</h2><p class="work-text">${esc(details.scope)}</p>
      <p>마감 ${esc(dateLabel(details.deadline))} (한국시간)${details.months ? ` · 계약 ${esc(details.months)}개월` : ""}</p>
      <p>${[details.region, details.headcount, details.start, details.budget].filter(Boolean).map(esc).join(" · ")}</p>
      <ul>${details.criteria.map(item => `<li>${esc(item.name)} · ${item.points}점${item.required ? " · 필수" : ""}</li>`).join("")}</ul>
      ${result.brief_filename ? `<button class="button outline" data-action="brief-download">${esc(result.brief_filename)} 다운로드</button>` :
        result.brief_restricted ? "<p>제한 자료는 원청 승인 후 열람할 수 있습니다.</p>" : ""}
      ${result.owner && result.brief_restricted ? `<ul>${result.invitations.map(item => `<li>${esc(item.name)}
        <button class="button outline" data-action="brief-grant" data-id="${item.id}" data-grant="${!item.brief_granted}">
        ${item.brief_granted ? "첨부 권한 해제" : "첨부 권한 부여"}</button></li>`).join("")}</ul>` : ""}
      ${result.reminder ? `<p role="status">${esc(result.reminder)}</p>` : ""}`)}
    ${result.owner ? buyer(result, required) : supplier(result, required)}
    ${panel(`<details><summary>요청 변경·제출 이력</summary>
      ${result.events?.length ? `<ul>${result.events.map(item => `<li>${esc(dateLabel(item.date))} · ${esc(item.text)}</li>`).join("")}</ul>` : "<p>기록된 변경이 없습니다.</p>"}
      </details>`)}
    ${panel(`<h2>공통 질의응답</h2>${result.messages.map(item => `<p class="work-text"><strong>${esc(item.role)}</strong> ${esc(item.text)}</p>`).join("")}
      ${result.closed ? "" : `<form id="message" class="work-stack">${area("초대 업체에 공개할 내용", "message", "required")}<div>${button(result.owner ? "답변 공유" : "질문 올리기")}</div></form>`}`)}`;
  const refresh = async (action, data) => {
    await request(action, data);
    await exchange();
    message("저장했습니다.");
  };
  if (!result.closed) {
    form("message", data => refresh("message", data));
    if (result.owner) {
      form("invite", async data => {
        const added = await request("invite", {companies: [data.company.trim()]});
        await exchange(added.invitations);
        message("업체를 비교표에 추가했습니다.");
        document.querySelector("#links a")?.focus();
      });
      form("reschedule", data => refresh("reschedule", data));
    } else {
      form("participation", data => refresh("participation", data));
    }
  }
  const submit = document.querySelector("#submit");
  if (submit) {
    document.querySelector("#reuse-profile")?.addEventListener("click", () => {
      const profile = window.rifitMarketingProfile?.();
      submit.elements.experience.value = profile?.example || "고객 응대 직군의 교육·교대 운영";
      message("내 업체 운영 사례를 가져왔습니다. 요청에 맞게 수정할 수 있습니다.");
    });
    form("submit", async (data, node, control) => {
      const action = control?.id === "save-proposal" ? "save-draft" : "submit";
      await request(action, {...data, requirements: new FormData(node).getAll("requirement")});
      await exchange();
      message(action === "save-draft" ? "이 요청의 제안을 임시저장했습니다." : "제출을 완료했습니다. 제출 내역을 다시 확인할 수 있습니다.");
    });
  }
  document.querySelector("#export-review")?.addEventListener("click", () => exportReview(result));
  if (params.get("section") === "invitations") document.querySelector("#invitation-status")?.scrollIntoView();
  if (newInvitations.length) showLinks(newInvitations);
  if (result.owner) result.invitations.filter(item => item.filename).forEach(item => {
    if (hasPro()) form(`ai-${item.id}`, async data => {
      const target = document.getElementById(`analysis-${item.id}`);
      target.textContent = "분석 중입니다.";
      try {
        target.textContent = (await request("evaluate", {invitation: item.id, consent: !!data.consent})).analysis;
      } catch (error) {
        target.textContent = "";
        throw error;
      }
    });
    if (document.getElementById(`revision-${item.id}`)) form(`revision-${item.id}`, data =>
      refresh("revision-request", {invitation: item.id, reason: data.reason}));
    form(`review-${item.id}`, (data, node) => refresh("review", {
      invitation: item.id, reason: data.reason, field: data.field, scores: new FormData(node).getAll("score").map(Number)
    }));
  });
  output.querySelectorAll("[data-action]").forEach(control => control.addEventListener("click", async () => {
    try {
      if (control.dataset.action === "copy-invite") {
        await navigator.clipboard.writeText(new URL(link(control.dataset.id, "supplier"), location.href).href);
        message("이 브라우저에서 체험할 수 있는 초대 링크를 복사했습니다.");
      }
      if (control.dataset.action === "brief-grant") await refresh("brief-grant", {invitation: control.dataset.id, grant: control.dataset.grant === "true"});
      if (control.dataset.action === "close" && confirm("제안 접수를 종료할까요?")) await refresh("close");
      if (control.dataset.action === "select" && confirm("우선 협의 업체를 선정하고 제안 접수를 종료할까요?")) {
        await refresh("select", {invitation: control.dataset.id});
      }
    } catch (error) {
      message(error.message);
    }
  }));
}

const plansByRole = {
  buyer: [
    {name: "무료", items: ["BPO 운영업체 검색과 상세 보기", "여러 업체에 제안 요청 및 공통 질의응답", "인력·비용·필수 요건 비교와 수동 심사"]},
    {name: "PRO 구독", items: ["원청 기준에 맞춘 AI 요약·예비 점수", "운영업체 매출 비중·주력 분야, RIFIT 등급과 회사 요약"]},
    {name: "별도 유료 지원", items: ["평가 기준 수립과 발표 심사", "현장실사와 선정 결과 보고"]},
  ],
  supplier: [
    {name: "무료", items: ["민간 입찰공고 검색과 찜", "초대받은 요청 확인, 참여 회신과 제안 제출", "입찰 양식과 자료실"]},
    {name: "PRO 구독", items: ["원청 평가 기준 분석과 제안서 준비 체크리스트", "공고 알림과 추천 예시"]},
    {name: "별도 유료 지원", items: ["제안서 피드백과 발표 리허설", "현장 대응 준비"]},
    {name: "별도 홍보 구독", items: ["운영업체 홍보관 광고 영역 노출", "노출·클릭·찜·제안 후보 추가 집계"]},
  ],
};

function plans() {
  const role = buyerSide ? "원청기업" : "하청기업";
  const groups = plansByRole[buyerSide ? "buyer" : "supplier"];
  const trialLinks = buyerSide
    ? [["exchange", "AI 제안서 평가"], ["reports", "운영업체 리포트"]]
    : [["criteria", "원청 평가 기준 분석"]];
  output.innerHTML = `<h1>${role} 요금·체험</h1>
    <div class="work-grid">${groups.map(group => panel(`<h2>${group.name}</h2><ul>${group.items.map(item => `<li>${item}</li>`).join("")}</ul>`)).join("")}</div>
    ${!buyerSide ? `<p><a href="${href("?tab=marketing")}">별도 홍보 구독 체험 열기</a></p>` : ""}
    ${panel(`<h2>${hasPro() ? "PRO 체험 이용 중" : "PRO 기능을 먼저 체험하세요"}</h2>
      <p>이 브라우저에서 ${role} PRO 기능을 결제 없이 열어볼 수 있습니다.</p>
      <button class="button primary" id="trial-toggle">${hasPro() ? "무료 상태로 돌아가기" : "PRO 무료 체험 시작"}</button>
      ${hasPro() ? `<div class="work-actions trial-links">
        ${trialLinks.map(([tab, label]) => `<a href="${href(`?tab=${tab}`)}">${label}</a>`).join("")}
      </div>` : ""}`)}`;
  document.querySelector("#trial-toggle").onclick = () => {
    localStorage.setItem(proKey, hasPro() ? "inactive" : "active");
    plans();
    message(hasPro() ? "PRO 체험을 시작했습니다. 아래 기능을 골라보세요." : "무료 상태로 돌아왔습니다.");
  };
}

function gate(title, description) {
  output.innerHTML = `<h1>${title}</h1><p>${description}</p>` + panel(`
    <h2>PRO 기능</h2><p>무료 체험을 켜면 이 화면의 전체 예시를 볼 수 있습니다.</p>
    <a href="${href("?tab=plans")}" class="button primary">PRO 무료 체험 시작</a>`);
}

const reportsSeed = [
  {name: "한빛 운영", category: "물류센터", primary: "물류 현장 운영", shares: [["물류 현장 운영", 72], ["검수·포장", 18], ["기타", 10]],
    score: [18, 19, 17, 18, 18], summary: "수도권 물류 현장 운영이 주력입니다. 성수기 인원 증원 계획과 초기 교육이 강점이며, 주말 근무 조건은 추가 확인이 필요합니다."},
  {name: "다온 물류", category: "물류센터", primary: "물류센터 위탁 운영", shares: [["물류센터 위탁 운영", 58], ["품질 검수", 27], ["기타", 15]],
    score: [17, 16, 15, 17, 15], summary: "저녁까지 운영 가능한 인력 계획이 강점입니다. 시스템 연동 범위와 초기 도입 비용을 먼저 확인하세요."},
  {name: "새길 파트너스", category: "인력파견", primary: null, shares: [],
    score: null, summary: "인력 운영 분야 등록 예시입니다. 매출 자료와 실적 증빙이 제출되면 평가할 수 있습니다."},
];
const scoreLabels = ["유사 운영 실적", "인력 수급·교육", "다현장 운영", "품질·안전", "증빙 신뢰도"];

function reports() {
  if (!hasPro()) return gate("운영업체 리포트", "분야별 매출 비중, RIFIT 역량 등급과 업체 요약을 확인합니다.");
  const catalog = integrated ? JSON.parse(document.querySelector("#embedded-catalog").textContent).companies : [];
  const reportExamples = [...reportsSeed, ...catalog.map((item, index) => ({
    name: item.name,
    primary: item.revenue ? item.revenue.reduce((highest, part) => part.share > highest.share ? part : highest).label : null,
    shares: (item.revenue || []).map(part => [part.label, part.share]),
    score: item.revenue ? [[18, 18, 17, 18, 17], [17, 16, 16, 16, 15], [19, 18, 17, 18, 17]][index % 3] : null,
    summary: [item.description, item.cases?.[0]].filter(Boolean).join(" "),
  }))];
  output.innerHTML = `<h1>운영업체 리포트</h1><p class="work-muted">PRO 체험 자료 · 2025년 예시 · 금액 결제 없이 열람할 수 있습니다.</p>
    <label>업체 선택<select id="report-company">${reportExamples.map(item => `<option>${esc(item.name)}</option>`).join("")}</select></label>
    <div id="report-content"></div>`;
  const select = document.querySelector("#report-company");
  const company = params.get("company");
  if (reportExamples.some(item => item.name === company)) select.value = company;
  function render() {
    const item = reportExamples.find(row => row.name === select.value);
    const total = item.score?.reduce((sum, score) => sum + score, 0);
    const grade = total == null ? "평가 보류" : total >= 85 ? "A" : total >= 70 ? "B" : "C";
    document.querySelector("#report-content").innerHTML = `<div class="work-grid">
      ${panel(`<h2>매출 구성과 주력 분야</h2><p>주력 분야 · ${esc(item.primary || "자료 미제출")}</p>
      ${item.shares.length ? `<div class="revenue-composition" aria-hidden="true">${item.shares.map(([label, value]) =>
        `<span style="--slice:${Number(value)}%" title="${esc(label)} ${value}%">${value >= 10 ? `${value}%` : ""}</span>`).join("")}</div>
        <table class="metric-table"><thead><tr><th>분야</th><th>매출 비중</th></tr></thead><tbody>${item.shares.map(([label, value]) =>
        `<tr><th scope="row">${esc(label)}</th><td>${value}%</td></tr>`).join("")}</tbody></table>` : "<p>확인된 매출 자료가 없습니다.</p>"}
      <p class="work-muted">2025년 · 전체 매출 대비 · 기업 제출자료 예시 · 실제 검수 전</p>`)}
      ${panel(`<h2>RIFIT 등급 · ${grade}</h2>
      ${total == null ? "<p>증빙 확인 후 평가합니다.</p>" : `<p class="rating-total"><strong>${total}점</strong> / 100점</p>
      <table class="metric-table"><thead><tr><th>역량 항목</th><th>점수</th></tr></thead><tbody>${scoreLabels.map((label, index) =>
        `<tr><th scope="row">${label}</th><td>${item.score[index]} / 20점<progress value="${item.score[index]}" max="20" aria-label="${label}"></progress></td></tr>`).join("")}</tbody></table>`}
      <p class="work-muted">업체 역량 등급 예시 · 개별 입찰 제안 점수와 별도 표시</p>`)}
      ${panel(`<h2>업체 요약</h2><p>${esc(item.summary)}</p>`)}
    </div>`;
  }
  select.addEventListener("change", render);
  render();
}

const bidExamples = {
  "용인 이커머스 물류센터 운영 위탁": {
    evidence: "예시 평가표 2쪽 · 풀필먼트 운영 실적, 교대 운영 체계, 성수기 인력 계획",
    guidance: "유사 현장 규모와 운영 기간을 명시하고, 교대조별 인원과 성수기 대체 인력을 제시하세요.",
    checklist: ["최근 유사 현장 운영 실적", "교대조별 인원과 역할", "성수기 증원 계획", "현장 안전관리 절차"],
  },
  "아산 생산공장 조립·포장 도급 운영": {
    evidence: "예시 평가표 3쪽 · 제조업 도급, 현장 책임자, 품질·산업안전",
    guidance: "공정별 책임자를 표시하고, 품질 이탈과 산업안전 사고 시 대응 순서를 제시하세요.",
    checklist: ["제조 도급 실적", "현장 책임자 배치표", "품질 검수 계획", "산업안전 교육 계획"],
  },
};

function criteria() {
  if (!hasPro()) return gate("원청 평가 기준 분석", "예시 발주의 중요 평가 항목과 제안 준비 방향을 살펴봅니다.");
  output.innerHTML = `<h1>원청 평가 기준 분석</h1><p class="work-muted">PRO 체험 · 예시 평가표를 바탕으로 만든 결과입니다.</p>
    <form id="criteria" class="work-panel work-stack"><label>분석할 공고
      <select name="bid">${Object.keys(bidExamples).map(item => `<option>${esc(item)}</option>`).join("")}</select></label>
    <div>${button("평가 기준 및 준비 항목 보기")}</div></form><div id="criteria-result"></div>`;
  const match = params.get("bid");
  if (match && Object.hasOwn(bidExamples, match)) document.querySelector("#criteria select").value = match;
  function show(name) {
    const item = bidExamples[name];
    const key = `rifit-checklist-${name}`;
    const checked = new Set(JSON.parse(localStorage.getItem(key) || "[]"));
    const profile = window.rifitMarketingProfile?.();
    document.querySelector("#criteria-result").innerHTML = panel(`<h2>평가에서 중요하게 본 항목</h2>
      <p>${esc(item.evidence)}</p><p>${esc(item.guidance)}</p>
      ${profile ? `<p><strong>등록한 운영 사례</strong> · ${esc(profile.example)}</p>` : ""}
      <div class="work-scroll"><table class="metric-table" id="checklist"><thead><tr><th>원청 요구사항</th><th>우리 회사 준비 상태</th><th>다음에 준비할 자료</th></tr></thead>
        <tbody>${item.checklist.map((task, index) => `<tr><th scope="row">${esc(task)}</th>
          <td><label><input type="checkbox" data-task="${index}" ${checked.has(index) ? "checked" : ""}>
          <span>${checked.has(index) ? "준비 확인" : index === 0 ? "증빙 보완 필요" : "담당자 확인 필요"}</span></label></td>
          <td>${esc(task)} 근거 자료 확인</td></tr>`).join("")}</tbody></table></div>
      <p><a href="${href("?tab=support")}">제안서·발표 준비 지원 보기</a></p>`);
    document.querySelector("#checklist").addEventListener("change", event => {
      const control = event.target.closest("[data-task]");
      if (!control) return;
      const index = Number(control.dataset.task);
      if (control.checked) checked.add(index);
      else checked.delete(index);
      localStorage.setItem(key, JSON.stringify([...checked]));
      control.nextElementSibling.textContent = control.checked ? "준비 확인" : index === 0 ? "증빙 보완 필요" : "담당자 확인 필요";
    });
  }
  form("criteria", data => show(data.bid));
  show(document.querySelector("#criteria select").value);
}

function support(kind) {
  const buyerSide = kind === "review";
  const title = buyerSide ? "원청 입찰 심사·현장 지원" : "운영업체 입찰 준비 지원";
  const steps = buyerSide ? ["평가 기준 수립", "서류·발표 심사", "현장실사", "선정 보고"] :
    ["참가 자격 확인", "제안서 피드백", "발표 리허설", "현장 대응 준비"];
  output.innerHTML = `<h1>${title}</h1><p class="work-muted">별도 신청 서비스 · 이 화면은 신청과 진행 단계를 체험합니다.</p>
    ${panel(`<h2>지원 범위</h2><ol>${steps.map(step => `<li>${step}</li>`).join("")}</ol>`)}
    <form id="service-request" class="work-panel work-stack">
      <h2>지원 신청 체험</h2><label>지원이 필요한 단계
        <select name="stage">${steps.map(step => `<option>${step}</option>`).join("")}</select></label>
      <div>${button("예시 지원 신청")}</div>
    </form><div id="service-status"></div>`;
  form("service-request", data => {
    document.querySelector("#service-status").innerHTML = panel(`<h2>예시 신청 완료</h2>
      <p>${esc(data.stage)} · 접수 → 담당자 검토 → ${buyerSide ? "심사·현장 일정 조율" : "입찰 준비 일정 조율"} → 완료</p>
      <p class="work-muted">이 신청은 시뮬레이션이며 실제로 접수되지 않습니다.</p>`);
  });
}

const marketing = window.rifitMarketing?.({output, esc, panel, form, href, button, message, role: activeRole});
const screens = {showcase: marketing?.showcase, marketing: marketing?.manage, create: createScreen, mine, inbox, exchange, plans, reports, criteria,
  review: () => support("review"), support: () => support("support")};
document.querySelectorAll(".work-tabs a").forEach(anchor => {
  const url = new URL(anchor.href);
  const search = integrated ? new URL(url.hash.slice(1), "https://rifit.invalid").searchParams : url.searchParams;
  if ((search.get("tab") || "exchange") === tab) anchor.setAttribute("aria-current", "page");
});
Promise.resolve((screens[tab] || createScreen)()).catch(error => message(error.message));
})();
