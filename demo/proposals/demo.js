"use strict";

const output = document.querySelector("#workspace");
const feedback = document.querySelector("#feedback");
const params = new URLSearchParams(location.search);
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
const link = (id, key) => `?tab=exchange&id=${encodeURIComponent(id)}#${key}`;
const records = () => JSON.parse(localStorage.getItem(storeKey) || "[]");
const companyLines = value => value.split("\n").map(name => name.trim()).filter(Boolean);

const api = demoApi;

function form(id, handler) {
  const node = document.getElementById(id);
  node.addEventListener("submit", async event => {
    event.preventDefault();
    const control = event.submitter;
    if (control) control.disabled = true;
    message("");
    try {
      await handler(Object.fromEntries(new FormData(node)), node);
    } catch (error) {
      message(error.message);
    } finally {
      if (control) control.disabled = false;
    }
  });
}

function showLinks(invitations) {
  document.querySelector("#links").innerHTML = invitations.map(item =>
    `<a href="${esc(link(item.id, item.key))}">${esc(item.name)} · 업체 화면 열기</a>`
  ).join("");
}

async function createScreen() {
  output.innerHTML = `<h1>제안서 요청하기</h1><p class="work-muted">업무 요청서 한 건을 여러 업체에 보내고, 받은 제안서를 한 곳에서 비교합니다.</p>
    <form id="create" class="work-panel work-stack">
      ${input("요청 제목", "title", 'required maxlength="150"')}
      ${area("업무 범위 및 운영 조건", "scope", 'required maxlength="5000"')}
      <div class="work-grid">
        ${input("지역", "region")}${input("예상 인원", "headcount")}
        ${input("운영 시작 희망일", "start", 'type="date"')}${input("예산 범위 · 선택", "budget")}
        ${input("제안 마감 · 한국시간", "deadline", 'type="datetime-local" required')}
      </div>
      <fieldset><legend>평가 기준과 배점</legend>
        ${area("한 줄에 기준 | 배점 | 필수 여부를 입력하세요. 총 100점입니다.", "rubric", 'required')}
      </fieldset>
      <fieldset><legend>초대할 운영업체</legend>
        <div id="catalog" class="work-grid"></div>
        ${area("직접 추가할 업체명 · 한 줄에 하나", "companies")}
      </fieldset>
      <div>${button("요청 생성 및 초대 링크 받기")}</div>
    </form><div id="created"></div>`;
  document.querySelector("[name=rubric]").value = "운영 인력 계획 | 35 | 필수\n유사 운영 실적 | 30\n비용과 별도 조건 | 35";
  document.querySelector("[name=companies]").value = params.get("company") || "";
  if (params.get("copy")) {
    const previous = records()[Number(params.get("copy"))]?.template;
    if (previous) {
      const node = document.querySelector("#create");
      for (const name of ["title", "scope", "region", "headcount", "start", "budget", "rubric"]) {
        node.elements.namedItem(name).value = previous[name] || "";
      }
    }
  }
  form("create", async (data, node) => {
    const companies = [...companyLines(data.companies), ...new FormData(node).getAll("catalog")];
    const criteria = companyLines(data.rubric).map(line => {
      const [name, points, required] = line.split("|").map(value => value.trim());
      return {name, points: Number(points), required: required === "필수"};
    });
    const result = await api("create", {...data, companies: [...new Set(companies)], criteria});
    const ownerLink = link(result.id, result.key);
    const saved = records();
    const {title, scope, region, headcount, start, budget, rubric, sealed} = data;
    saved.unshift({title, link: ownerLink, template: {title, scope, region, headcount, start, budget, rubric, sealed}});
    localStorage.setItem(storeKey, JSON.stringify(saved));
    document.querySelector("#created").innerHTML = panel(`<h2>제안 요청이 생성되었습니다</h2>
      <p>아래 링크를 같은 브라우저에서 열면 업체 역할로 참여하거나 제안할 수 있습니다.</p>
      <div class="work-stack" id="links"></div><p><a href="${esc(ownerLink)}">내 요청 관리 열기</a></p>`);
    showLinks(result.invitations);
    node.hidden = true;
    message("요청을 저장했습니다.");
  });
  try {
    const catalog = {companies: demoCompanies.map(name => ({name}))};
    document.querySelector("#catalog").innerHTML = catalog.companies.map(company =>
      `<label><input type="checkbox" name="catalog" value="${esc(company.name)}"> ${esc(company.name)} · 예시</label>`
    ).join("");
  } catch {
    message("업체 목록을 불러오지 못했습니다. 업체명을 직접 입력할 수 있습니다.");
  }
}

function mine() {
  output.innerHTML = `<h1>내 요청</h1><p>이 브라우저에서 생성한 요청의 관리 링크입니다.</p>` +
    panel(records().map((item, index) => `<p><a href="${esc(item.link)}">${esc(item.title)}</a> ${item.template ? `· <a href="?tab=create&copy=${index}">요청서 복제</a>` : ""}</p>`).join("") || "<p>저장된 요청이 없습니다.</p>");
}

const labels = {staff: "투입 인원", hours: "운영 시간", start: "시작 가능일", monthly: "월 운영비", extras: "초기비·별도 비용", alternative: "대안"};

function supplier(result, required) {
  const item = result.invitations[0];
  return panel(`<h2>${esc(item.name)}의 응답</h2><p>${esc(item.participation || "미응답")} · ${item.submitted ? "제안서 제출 완료" : "제안서 미제출"}</p>
    ${item.filename ? '<button class="button outline" data-action="download">내 제안서 다운로드</button>' : ""}
    ${result.closed ? "<p>제출이 마감되었습니다.</p>" : `
      <form id="participation" class="work-stack"><label>참여 의사<select name="participation"><option>참여 예정</option><option>참여 어려움</option></select></label><div>${button("참여 회신")}</div></form>
      <hr><form id="submit" class="work-stack">
        <div class="work-grid">${Object.entries(labels).map(([key, label]) => input(label, key, `${["extras", "alternative"].includes(key) ? "" : "required"} value="${esc(item.proposal?.[key])}"`)).join("")}</div>
        ${required.map((criterion, index) => `<label>${esc(criterion.name)}<select name="requirement">${["충족", "조건부 충족", "미충족"].map(answer => `<option ${answer === item.proposal?.requirements[index] ? "selected" : ""}>${answer}</option>`).join("")}</select></label>`).join("")}
        <div>${button(item.submitted ? "수정 제안서 제출" : "제안서 제출")}</div>
      </form>`}`);
}

function buyer(result, required) {
  const rows = result.invitations.map(item => `<tr><th scope="row">${esc(item.name)}</th>
    <td>${esc(item.participation || "미응답")} · ${item.submitted ? "제출" : "미제출"}</td>
    ${Object.keys(labels).map(key => `<td>${esc(item.proposal?.[key] || "—")}</td>`).join("")}
    <td>${item.proposal ? item.proposal.requirements.map((answer, index) => `<div>${esc(required[index].name)} · ${esc(answer)}</div>`).join("") || "—" : "—"}</td>
    <td>${item.review ? `${item.review.total}점` : "—"}${result.selected === item.id ? " · 우선 협의" : ""}</td></tr>`).join("");
  return panel(`<h2>업체 비교</h2>${result.visible ? "" : "<p>마감 후 제안 내용이 공개됩니다.</p>"}
    ${result.closed ? "<p>제안 접수가 종료되었습니다.</p>" : `<form id="reschedule" class="work-actions">
      ${input("마감 변경 · 한국시간", "deadline", 'type="datetime-local" required')}
      ${button("마감 변경 공유")}
      <button class="button outline" type="button" data-action="close">요청 종료</button>
    </form>`}
    <div class="work-scroll"><table><thead><tr><th>업체</th><th>응답</th>${Object.values(labels).map(label => `<th>${label}</th>`).join("")}<th>필수 요건</th><th>확정 점수</th></tr></thead><tbody>${rows}</tbody></table></div>
    ${result.closed ? "" : `<form id="invite" class="work-stack">${area("추가 초대 업체명 · 한 줄에 하나", "companies", "required")}<div>${button("초대 링크 생성")}</div></form><div id="links" class="work-stack"></div>`}`) +
    result.invitations.filter(item => item.filename).map(item => panel(`
      <h2>${esc(item.name)} 제안서</h2><div class="work-actions">
        ${item.versions.map(version => `<button class="button outline" data-action="download" data-version="${version}" data-id="${item.id}">이전 제안서 v${version}</button>`).join("")}
        ${result.selected !== null ? "" : `<button class="button outline" data-action="select" data-id="${item.id}">우선 협의 업체 선정</button>`}
      </div>
      <form id="ai-${item.id}" class="work-stack">
        <input type="hidden" name="consent" value="demo">
        <div>${button("예시 분석 결과 보기")}</div>
      </form><div class="work-text" id="analysis-${item.id}"></div>
      <form id="review-${item.id}" class="work-stack">
        <div class="work-grid">${result.details.criteria.map((criterion, index) => input(`${esc(criterion.name)} · ${criterion.points}점`, "score", `type="number" min="0" max="${criterion.points}" value="${item.review?.scores[index] ?? ""}" required`)).join("")}</div>
        <label>심사 근거<textarea name="reason" required>${esc(item.review?.reason)}</textarea></label>
        <div>${button("확정 점수 저장")}</div>
      </form>`)).join("");
}

async function exchange() {
  const id = params.get("id") || demoOwner;
  const secret = location.hash.slice(1);
  if (secret) {
    sessionStorage.setItem(`rifit-exchange-${id}`, secret);
    history.replaceState(null, "", location.pathname + location.search);
  }
  const key = sessionStorage.getItem(`rifit-exchange-${id}`) || "";
  const request = (action, data) => api(action, {id, ...data}, key);
  const result = await request("view");
  const details = result.details;
  const required = details.criteria.filter(item => item.required);
  output.innerHTML = `<h1>${esc(details.title)}</h1>
    ${panel(`<h2>요청 내용</h2><p class="work-text">${esc(details.scope)}</p>
      <p>마감 ${esc(new Date(details.deadline).toLocaleString("ko-KR", {timeZone: "Asia/Seoul"}))} (한국시간)</p>
      <p>${[details.region, details.headcount, details.start, details.budget].filter(Boolean).map(esc).join(" · ")}</p>
      <ul>${details.criteria.map(item => `<li>${esc(item.name)} · ${item.points}점${item.required ? " · 필수" : ""}</li>`).join("")}</ul>
      ${result.brief_filename ? `<button class="button outline" data-action="brief-download">${esc(result.brief_filename)} 다운로드</button>` :
        result.brief_restricted ? "<p>제한 자료는 원청 승인 후 열람할 수 있습니다.</p>" : ""}
      ${result.owner && result.brief_restricted ? `<ul>${result.invitations.map(item => `<li>${esc(item.name)}
        <button class="button outline" data-action="brief-grant" data-id="${item.id}" data-grant="${!item.brief_granted}">
        ${item.brief_granted ? "첨부 권한 해제" : "첨부 권한 부여"}</button></li>`).join("")}</ul>` : ""}
      ${result.reminder ? `<p role="status">${esc(result.reminder)}</p>` : ""}`)}
    ${result.owner ? buyer(result, required) : supplier(result, required)}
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
      form("invite", async data => showLinks((await request("invite", {companies: companyLines(data.companies)})).invitations));
      form("reschedule", data => refresh("reschedule", data));
    } else {
      form("participation", data => refresh("participation", data));
      form("submit", async (data, node) => refresh("submit", {
        ...data, requirements: new FormData(node).getAll("requirement")
      }));
    }
  }
  if (result.owner) result.invitations.filter(item => item.filename).forEach(item => {
    form(`ai-${item.id}`, async data => {
      const target = document.getElementById(`analysis-${item.id}`);
      target.textContent = "분석 중입니다.";
      try {
        target.textContent = (await request("evaluate", {invitation: item.id, consent: !!data.consent})).analysis;
      } catch (error) {
        target.textContent = "";
        throw error;
      }
    });
    form(`review-${item.id}`, (data, node) => refresh("review", {
      invitation: item.id, reason: data.reason, scores: new FormData(node).getAll("score").map(Number)
    }));
  });
  output.querySelectorAll("[data-action]").forEach(control => control.addEventListener("click", async () => {
    try {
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

const screens = {create: createScreen, mine, exchange};
document.querySelectorAll(".work-tabs a").forEach(anchor => {
  if ((new URL(anchor.href).searchParams.get("tab") || "create") === tab) anchor.setAttribute("aria-current", "page");
});
Promise.resolve((screens[tab] || createScreen)()).catch(error => message(error.message));
