"use strict";

const output = document.querySelector("#workspace");
const feedback = document.querySelector("#feedback");
const params = new URLSearchParams(location.search);
const tab = params.get("tab") || "create";
const storeKey = "rifit-work-requests";
const esc = value => String(value ?? "").replace(/[&<>"']/g, char => (
  {"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"}[char]
));
const input = (label, name, options = "") => `<label>${label}<input name="${name}" ${options}></label>`;
const area = (label, name, options = "") => `<label>${label}<textarea name="${name}" ${options}></textarea></label>`;
const button = label => `<button class="button primary" type="submit">${label}</button>`;
const message = text => { feedback.textContent = text; };
const panel = contents => `<div class="work-panel">${contents}</div>`;
const link = (id, key) => `${location.origin}/work?tab=exchange&id=${encodeURIComponent(id)}#${key}`;
const records = () => JSON.parse(localStorage.getItem(storeKey) || "[]");
const companyLines = value => value.split("\n").map(name => name.trim()).filter(Boolean);

async function api(action, data = {}, key = "") {
  const response = await fetch(`/api/work/${action}`, {
    method: "POST", headers: {"Content-Type": "application/json", Authorization: `Bearer ${key}`},
    body: JSON.stringify(data)
  });
  const result = await response.json();
  if (!response.ok) throw new Error(result.error || "요청을 처리할 수 없습니다.");
  return result;
}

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

async function pdf(file) {
  if (!file?.size || file.size > 5 * 1024 * 1024) throw new Error("5MB 이하의 PDF를 선택해 주세요.");
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve({filename: file.name, file: reader.result.split(",")[1]});
    reader.onerror = () => reject(new Error("파일을 읽을 수 없습니다."));
    reader.readAsDataURL(file);
  });
}

function showLinks(invitations) {
  document.querySelector("#links").innerHTML = invitations.map(item =>
    input(`${esc(item.name)} · 전달용 초대 링크`, "link", `readonly value="${esc(link(item.id, item.key))}"`)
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
      ${input("요청서 첨부 PDF · 선택", "attachment", 'type="file" accept=".pdf"')}
      <label><input type="checkbox" name="restricted"> 첨부는 승인한 업체에만 공개</label>
      <label><input type="checkbox" name="sealed"> 마감 후 제안서 일괄 공개</label>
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
      node.elements.namedItem("sealed").checked = !!previous.sealed;
    }
  }
  form("create", async (data, node) => {
    const companies = [...companyLines(data.companies), ...new FormData(node).getAll("catalog")];
    const criteria = companyLines(data.rubric).map(line => {
      const [name, points, required] = line.split("|").map(value => value.trim());
      return {name, points: Number(points), required: required === "필수"};
    });
    const attachment = data.attachment.size ? await pdf(data.attachment) : {};
    const result = await api("create", {...data, ...attachment, companies: [...new Set(companies)], criteria,
      restricted: !!data.restricted, sealed: !!data.sealed});
    const ownerLink = link(result.id, result.key);
    const saved = records();
    const {title, scope, region, headcount, start, budget, rubric, sealed} = data;
    saved.unshift({title, link: ownerLink, template: {title, scope, region, headcount, start, budget, rubric, sealed}});
    localStorage.setItem(storeKey, JSON.stringify(saved));
    document.querySelector("#created").innerHTML = panel(`<h2>제안 요청이 생성되었습니다</h2>
      <p>업체별 초대 링크를 해당 담당자에게 직접 전달하세요. 요청 관리 링크는 원청 내부에서만 공유하세요.</p>
      <div class="work-stack" id="links"></div><p><a href="${esc(ownerLink)}">내 요청 관리 열기</a></p>`);
    showLinks(result.invitations);
    node.hidden = true;
    message("요청을 저장했습니다.");
  });
  try {
    const catalog = await (await fetch("/catalog.json")).json();
    document.querySelector("#catalog").innerHTML = catalog.companies.map(company =>
      `<label><input type="checkbox" name="catalog" value="${esc(company.name)}"> ${esc(company.name)} · 예시</label>`
    ).join("");
  } catch {
    message("업체 목록을 불러오지 못했습니다. 업체명을 직접 입력할 수 있습니다.");
  }
}

function mine() {
  output.innerHTML = `<h1>내 요청</h1><p>이 브라우저에서 생성한 요청의 관리 링크입니다.</p>` +
    panel(records().map((item, index) => `<p><a href="${esc(item.link)}">${esc(item.title)}</a> ${item.template ? `· <a href="/work?copy=${index}">요청서 복제</a>` : ""}</p>`).join("") || "<p>저장된 요청이 없습니다.</p>");
}

function supportScreen(kind) {
  const title = {review: "원청 입찰 심사·현장 지원", support: "운영업체 입찰 준비 지원", register: "운영업체 등록"}[kind];
  output.innerHTML = `<h1>${title}</h1>
    <p>${kind === "review" ? "평가기준 설계부터 서류·발표 심사, 현장실사와 결과 보고까지 지원합니다." : "참가 자격 확인, 제안서 검토, 발표와 현장실사 대응을 지원합니다."}</p>
    <form class="work-panel work-stack" id="support">
      <div class="work-grid">${input("회사명", "company", "required")}${input("업무 이메일", "email", 'type="email" required')}</div>
      ${area("입찰 일정과 필요한 지원", "details", 'required maxlength="3000"')}
      <label><input type="checkbox" required> 접수와 회신을 위한 연락처 이용에 동의합니다.</label>
      <div>${button("지원 신청")}</div>
    </form>${kind !== "support" ? "" : panel(`<h2>AI 입찰 기준 분석</h2>
      <p>공개 공고나 분석 승인을 받은 평가표 PDF에서 평가 기준, 자격, 제출 목록과 일정을 정리합니다.</p>
      <form id="assist" class="work-stack">
        ${input("분석 이용권", "key", 'type="password" required')}${input("입찰 자료", "pdf", 'type="file" accept=".pdf" required')}
        <label><input type="checkbox" name="consent" required> 분석이 허용된 자료이며, AI 분석을 위해 자료가 전송되는 데 동의합니다.</label>
        <div>${button("기준 분석")}</div>
      </form><div class="work-text" id="assist-result"></div>`)}`;
  form("support", async (data, node) => {
    const result = await api("support", {...data, type: title});
    message(`지원 신청이 접수되었습니다. 접수번호 ${result.id}`);
    node.reset();
  });
  if (kind === "support") form("assist", async data => {
    document.querySelector("#assist-result").textContent = "분석 중입니다.";
    try {
      const result = await api("bid-assist", {...await pdf(data.pdf), consent: !!data.consent}, data.key);
      document.querySelector("#assist-result").textContent = result.analysis;
    } catch (error) {
      document.querySelector("#assist-result").textContent = "";
      throw error;
    }
  });
}

function reportsScreen() {
  output.innerHTML = `<h1>운영업체 리포트</h1><p>매출 비중과 주력 분야, RIFIT 평가 등급, 업체 요약을 확인합니다.</p>
    <form id="reports" class="work-panel work-stack">${input("유료 리포트 이용권", "key", 'type="password" required')}
      <div>${button("리포트 열기")}</div></form><div id="report-results"></div>`;
  form("reports", async data => {
    const items = await api("reports", {}, data.key);
    document.querySelector("#report-results").innerHTML = items.map(item => panel(
      `<h2>${esc(item.name)}</h2><p>${esc(item.year)}년 · ${item.verified ? "RIFIT 확인" : "업체 제출"} · ${esc(item.source)}</p>
       <p>주력 분야 ${esc(item.primary || "자료 불완전")} · RIFIT 등급 ${esc(item.grade)}${item.score === null ? "" : ` (${item.score}점)`}</p>
       <ul>${item.breakdown.map(part => `<li>${esc(part.name)} ${part.percent}%</li>`).join("")}</ul>
       <p class="work-text">${esc(item.summary)}</p><p class="work-muted">갱신일 ${esc(item.updated)}</p>`
    )).join("") || panel("등록된 리포트가 없습니다.");
  });
}

function download(result) {
  const bytes = Uint8Array.from(atob(result.file), char => char.charCodeAt(0));
  const url = URL.createObjectURL(new Blob([bytes], {type: "application/pdf"}));
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = result.filename;
  anchor.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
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
        ${input("제안서 PDF · 최대 5MB", "pdf", 'type="file" accept=".pdf" required')}<div>${button(item.submitted ? "수정 제안서 제출" : "제안서 제출")}</div>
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
        <button class="button outline" data-action="download" data-id="${item.id}">원본 다운로드</button>
        ${item.versions.map(version => `<button class="button outline" data-action="download" data-version="${version}" data-id="${item.id}">이전 제안서 v${version}</button>`).join("")}
        ${result.selected !== null ? "" : `<button class="button outline" data-action="select" data-id="${item.id}">우선 협의 업체 선정</button>`}
      </div>
      <form id="ai-${item.id}" class="work-stack">
        <label><input type="checkbox" name="consent" required> 제안서가 AI 분석을 위해 전송되는 데 동의합니다.</label>
        <div>${button("AI 요약 및 예비 평가")}</div>
      </form><div class="work-text" id="analysis-${item.id}"></div>
      <form id="review-${item.id}" class="work-stack">
        <div class="work-grid">${result.details.criteria.map((criterion, index) => input(`${esc(criterion.name)} · ${criterion.points}점`, "score", `type="number" min="0" max="${criterion.points}" value="${item.review?.scores[index] ?? ""}" required`)).join("")}</div>
        <label>심사 근거<textarea name="reason" required>${esc(item.review?.reason)}</textarea></label>
        <div>${button("확정 점수 저장")}</div>
      </form>`)).join("");
}

async function exchange() {
  const id = params.get("id");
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
        ...data, ...await pdf(data.pdf), requirements: new FormData(node).getAll("requirement")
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
      if (control.dataset.action === "download") download(await request("download", {invitation: control.dataset.id, version: control.dataset.version ? Number(control.dataset.version) : null}));
      if (control.dataset.action === "brief-download") download(await request("brief-download"));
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

function adminScreen() {
  output.innerHTML = `<h1>RIFIT 운영 관리</h1>
    <form id="admin-load" class="work-panel work-stack">
      ${input("관리자 키", "key", 'type="password" required')}<div>${button("신청 목록 열기")}</div>
    </form>
    <div id="admin-items"></div>
    <form id="admin-report" class="work-panel work-stack">
      <h2>업체 리포트 등록</h2>
      <div class="work-grid">${input("업체명", "name", "required")}${input("기준 연도", "year", "required")}
        ${input("전체 매출 · 원", "total", 'type="number" min="1" required')}${input("자료 출처", "source", "required")}</div>
      ${area("분야별 매출 · 한 줄에 분야 | 금액(원)", "revenue", "required")}
      ${area("업체 요약", "summary", "required")}
      ${input("평가 점수 · 실적, 인력, 다현장, 품질·안전, 증빙 순으로 각 0~20점을 쉼표로 구분", "review")}
      <label><input type="checkbox" name="verified"> 자료를 검수했습니다.</label>
      <div>${button("리포트 저장")}</div>
    </form>`;
  const key = () => document.querySelector("#admin-load [name=key]").value;
  const list = document.querySelector("#admin-items");
  function render(items) {
    list.innerHTML = items.map(item => panel(`<h2>${esc(item.type)} · ${esc(item.company)}</h2>
      <p>${esc(item.email)} · ${esc(item.id)}</p><p class="work-text">${esc(item.details)}</p>
      <form id="status-${item.id}" class="work-actions"><label>처리 상태
        <select name="status">${["접수", "검토 중", "현장 일정 확정", "완료"].map(status => `<option ${item.status === status ? "selected" : ""}>${status}</option>`).join("")}</select>
      </label>${button("상태 저장")}</form>`)).join("") || panel("접수된 신청이 없습니다.");
    items.forEach(item => form(`status-${item.id}`, async data => {
      render(await api("admin-support", {...data, id: item.id}, key()));
      message("상태를 저장했습니다.");
    }));
  }
  form("admin-load", async () => render(await api("admin-list", {}, key())));
  form("admin-report", async data => {
    const revenue = companyLines(data.revenue).map(line => {
      const [name, amount] = line.split("|").map(value => value.trim());
      return {name, amount: Number(amount)};
    });
    const review = data.review.trim() ? data.review.split(",").map(Number) : [];
    await api("admin-report", {...data, total: Number(data.total), revenue, review, verified: !!data.verified}, key());
    message("리포트를 저장했습니다.");
  });
}

const screens = {create: createScreen, mine, exchange, reports: reportsScreen, review: () => supportScreen("review"), support: () => supportScreen("support"), register: () => supportScreen("register"), admin: adminScreen};
document.querySelectorAll(".work-tabs a").forEach(anchor => {
  if ((new URL(anchor.href).searchParams.get("tab") || "create") === tab) anchor.setAttribute("aria-current", "page");
});
Promise.resolve((screens[tab] || createScreen)()).catch(error => message(error.message));
