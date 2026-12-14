"use strict";

function createPilot({ main, icon, escape, options, sampleBadge }, catalog, params) {
  const key = "rifit-pilot-v1";
  const roles = { buyer: "원청기업", supplier: "하청기업" };
  const roleRoutes = { buyer: "/companies", supplier: "/bids" };
  const features = {
    alerts: { title: "입찰 알림", role: "supplier", description: "관심 분야와 지역에 맞는 공고가 등록되었을 때 받을 알림을 체험합니다." },
    bids: { title: "AI 맞춤 입찰추천", role: "supplier", description: "관심 분야와 지역을 기준으로 신청할 만한 샘플 공고와 추천 이유를 살펴봅니다." },
    companies: { title: "AI 맞춤 업체추천", role: "buyer", description: "필요한 분야와 운영 지역을 기준으로 샘플 운영사와 추천 이유를 살펴봅니다." },
    rating: { title: "운영사 등급", role: "buyer", description: "구독한 원청기업은 운영사 상세에서 예시 등급과 기준을 확인할 수 있습니다." },
    summary: { title: "제안서 AI 요약", role: "buyer", description: "샘플 제안서의 업무 범위, 인력 운영 계획, 견적을 요약한 예시를 확인합니다." },
  };
  const freshState = () => ({
    role: "", subscribed: { buyer: false, supplier: false }, favorites: [], bidChecklists: {},
    posts: [], comments: {}, proposals: [], alerts: null,
    account: null, signedIn: false, receipts: [], muted: false,
  });

  function readState() {
    try {
      return { ...freshState(), ...JSON.parse(localStorage.getItem(key) || "{}") };
    } catch {
      return { ...freshState() };
    }
  }

  const state = readState();
  function store() {
    try {
      localStorage.setItem(key, JSON.stringify(state));
      return true;
    } catch {
      return false;
    }
  }

  function setRole(role) {
    if (!Object.hasOwn(roles, role)) return;
    state.role = role;
    store();
    document.querySelector("#current-role").textContent = roles[role];
  }

  setRole(params.get("role") || state.role);

  const allowed = (feature) => state.role === features[feature].role && Boolean(state.subscribed[state.role]);
  const premiumHref = (feature, item) => `/premium?${new URLSearchParams({ feature, ...(item ? { item } : {}) })}`;
  const premiumLink = (feature, item, label = features[feature].title) =>
    `<a class="button outline premium-link" href="${premiumHref(feature, item)}">${escape(label)} <span class="pro-label" aria-label="유료">PRO</span></a>`;

  const bidById = (id) => catalog.bids.find((bid) => bid.id === id);
  const companyById = (id) => catalog.companies.find((company) => company.id === id);
  const localDate = (value) => new Intl.DateTimeFormat("ko-KR", {
    timeZone: "Asia/Seoul", dateStyle: "medium", timeStyle: "short",
  }).format(new Date(value));
  const makeId = () => Array.from(crypto.getRandomValues(new Uint8Array(10)), (part) => part.toString(16).padStart(2, "0")).join("");
  const free = '<span class="badge free-label">무료</span>';
  const empty = (message) => `<p class="empty-line">${escape(message)}</p>`;
  const header = (title, description, badge = "") => `<div class="section-heading feature-heading">
    <div class="section-title"><h1>${escape(title)}</h1>${badge}</div><p>${escape(description)}</p>
  </div>`;
  const roleNote = (role) => `<div class="panel state-panel"><h2>${roles[role]}에서 이용할 수 있어요</h2>
    <p>기업 유형을 변경하면 이 기능을 체험할 수 있습니다.</p>
    <button type="button" class="button primary" id="switch-feature-role">${roles[role]}으로 전환 ${icon("arrow", 17)}</button>
  </div>`;

  function remember(message, target) {
    target.textContent = store() ? message : "브라우저 저장 공간을 사용할 수 없어 새로고침하면 기록이 사라집니다.";
  }

  const isBookmarked = (id) => state.favorites.includes(id);

  function bookmark(id, compact = false) {
    const saved = isBookmarked(id);
    return `<button type="button" class="${compact ? "favorite-button" : "button outline favorite-action"}" data-favorite="${escape(id)}" aria-pressed="${saved}" aria-label="${saved ? "공고 찜 해제" : "공고 찜하기"}" title="${saved ? "공고 찜 해제" : "공고 찜하기"}">
      ${icon("bookmark", 19)}${compact ? "" : `<span data-favorite-label>${saved ? "찜 해제" : "찜하기"}</span>`}</button>`;
  }

  function useBookmarks(onChange = () => {}) {
    main.onclick = (event) => {
      const button = event.target.closest("[data-favorite]");
      if (!button) return;
      const id = button.dataset.favorite;
      if (!bidById(id)) return;
      const saved = !isBookmarked(id);
      state.favorites = saved ? [...state.favorites, id] : state.favorites.filter((value) => value !== id);
      for (const control of main.querySelectorAll("[data-favorite]")) {
        if (control.dataset.favorite !== id) continue;
        control.setAttribute("aria-pressed", String(saved));
        control.setAttribute("aria-label", saved ? "공고 찜 해제" : "공고 찜하기");
        control.title = control.getAttribute("aria-label");
        const label = control.querySelector("[data-favorite-label]");
        if (label) label.textContent = saved ? "찜 해제" : "찜하기";
      }
      remember(saved ? "마이페이지에 공고를 찜했습니다." : "공고 찜을 해제했습니다.", main.querySelector("#feature-status"));
      onChange(button);
    };
  }

  function bidChecklist(bid) {
    const checked = new Set(state.bidChecklists[bid.id]);
    const total = bid.eligibility.length;
    const count = bid.eligibility.filter((item) => checked.has(item)).length;
    return `<section class="panel bid-checklist" id="bid-checklist" aria-labelledby="bid-checklist-title">
      <div class="summary-top"><h2 id="bid-checklist-title">참가 자격 체크리스트</h2><span id="checklist-count">${count}/${total} 확인</span></div>
      <p>조건을 검토한 항목에 체크하세요. 체크 내용은 이 브라우저에 저장됩니다.</p>
      <ul>${bid.eligibility.map((item, index) => `<li><label><input type="checkbox" value="${index}"${checked.has(item) ? " checked" : ""}><span>${escape(item)}</span></label></li>`).join("")}</ul>
      <p class="checklist-status" role="status"></p>
    </section>`;
  }

  function useBidChecklist(bid) {
    const checklist = main.querySelector("#bid-checklist");
    checklist.addEventListener("change", () => {
      const checked = [...checklist.querySelectorAll("input:checked")].map((input) => bid.eligibility[input.value]);
      state.bidChecklists[bid.id] = checked;
      const progress = `${checked.length}/${bid.eligibility.length} 확인`;
      checklist.querySelector("#checklist-count").textContent = progress;
      remember(`${progress} · 이 브라우저에 저장했습니다.`, checklist.querySelector("[role=status]"));
    });
  }

  const status = '<p class="feature-status" id="feature-status" role="status"></p>';

  function resources() {
    const forms = params.get("tab") === "forms";
    const documents = [
      { title: "입찰 참여 체크리스트", body: "RIFIT 입찰 참여 체크리스트\n[ ] 공고와 참가 자격 확인\n[ ] 제출 기한 및 서류 목록 확인\n[ ] 운영 인력과 일정 확인\n[ ] 견적과 첨부 서류 검토\n" },
      { title: "BPO 제안서 기본 양식", body: "RIFIT BPO 제안서 기본 양식\n\n1. 제안 기업 및 담당 부서\n2. 과업 이해 및 업무 범위\n3. 운영 인력과 교대 계획\n4. 안전 및 품질 관리\n5. 운영 일정과 견적\n6. 유사 사업 운영 실적\n" },
    ];
    const articles = [
      ["운영 이슈", "성수기 물류 인력, 입찰 전에 확인할 항목", "추가 교대 가능 여부와 현장 관리자 배치를 과업 범위에 명시합니다. 지원 인력이 투입되는 시점과 안전교육 책임도 사전에 맞춰두면 운영 계획을 비교하기 쉽습니다."],
      ["정책 읽기", "도급과 파견을 검토할 때 확인할 자료", "계약 형태에 따라 확인해야 할 기준이 달라질 수 있습니다. 입찰 조건을 정하기 전 관련 법령 원문과 관계기관의 최신 안내를 확인해 보세요."],
    ];
    main.innerHTML = `<section class="shell feature-page">
      ${header("아웃소싱 자료실", "입찰에 참고할 이슈·정책 콘텐츠와 실무 양식을 확인하세요.")}
      <nav class="subnav" aria-label="자료실 분류">
        <a href="/resources" ${forms ? "" : 'aria-current="page"'}>이슈·정책</a>
        <a href="/resources?tab=forms" ${forms ? 'aria-current="page"' : ""}>양식</a>
      </nav>
      <div class="feature-stack">
        ${forms ? documents.map(({ title, body }) => `<article class="panel resource-panel">
          <div><h2>${escape(title)}</h2><p>TXT · 수정해서 사용할 수 있는 기본 양식</p></div>
          <a class="button outline" download="${escape(title)}.txt" href="data:text/plain;charset=utf-8,${encodeURIComponent("\ufeff" + body)}">다운로드 ${icon("download", 17)}</a>
        </article>`).join("") : articles.map(([tag, title, content]) => `<article class="panel resource-article">
          <div class="tag-line"><span class="badge category logistics">${tag}</span>${sampleBadge}</div>
          <h2>${title}</h2><p>${content}</p>
        </article>`).join("")}
      </div>
    </section>`;
  }

  const examplePosts = [
    { id: "ops", title: "물류센터 인수인계는 어느 범위까지 잡으시나요?", body: "신규 현장을 준비 중입니다. 재고 인수인계와 안전교육 문서 중 어떤 항목을 먼저 확인하는지 궁금합니다.", author: "운영사 예시" },
    { id: "rfp", title: "제안요청서에 현장 방문 일정을 넣는 편인가요?", body: "공통 질의응답을 준비하고 있습니다. 현장 방문을 선택으로 두는지 필수로 두는지 경험을 나누고 싶습니다.", author: "발주사 예시" },
  ];

  function community(focusId) {
    const posts = [...state.posts].reverse().concat(examplePosts);
    main.innerHTML = `<section class="shell feature-page">
      ${header("커뮤니티", "입찰과 아웃소싱 업무에 대해 질문하고 의견을 나눠보세요.", free)}
      <p class="local-note">체험 글과 댓글은 현재 브라우저에만 저장됩니다.</p>
      <form class="panel feature-form" id="post-form">
        <h2>새 글 작성</h2>
        <label for="post-title">제목</label>
        <input id="post-title" name="title" maxlength="80" required>
        <label for="post-body">내용</label>
        <textarea id="post-body" name="body" maxlength="1000" rows="3" required></textarea>
        <button class="button primary" type="submit">게시글 등록 ${icon("arrow", 17)}</button>
      </form>
      ${status}
      <div class="feature-stack">
        ${posts.map((post) => `<article class="panel discussion" id="post-${escape(post.id)}" tabindex="-1">
          <span class="badge category logistics">${escape(post.author)}</span>
          <h2>${escape(post.title)}</h2><p>${escape(post.body)}</p>
          <details ${post.id === focusId ? "open" : ""}>
            <summary>댓글 ${(state.comments[post.id] || []).length}개</summary>
            <div class="reply-list">${(state.comments[post.id] || []).map((reply) => `<p>${escape(reply)}</p>`).join("")}</div>
            <form data-reply="${escape(post.id)}" class="reply-form">
              <label class="sr-only" for="reply-${escape(post.id)}">댓글 내용</label>
              <input id="reply-${escape(post.id)}" name="comment" maxlength="350" placeholder="댓글을 입력하세요" required>
              <button class="button outline" type="submit">댓글 등록</button>
            </form>
          </details>
        </article>`).join("")}
      </div>
    </section>`;
    main.querySelector("#post-form").addEventListener("submit", (event) => {
      event.preventDefault();
      const form = event.currentTarget;
      const title = validatedText(form.elements.title);
      const body = validatedText(form.elements.body);
      if (!title || !body) return;
      const id = makeId();
      state.posts.push({ id, title, body, author: roles[state.role] || "내 체험 글" });
      community(id);
      remember("글을 등록했습니다.", main.querySelector("#feature-status"));
    });
    for (const form of main.querySelectorAll("[data-reply]")) {
      form.addEventListener("submit", (event) => {
        event.preventDefault();
        const reply = validatedText(form.elements.comment);
        if (!reply) return;
        const id = form.dataset.reply;
        (state.comments[id] ||= []).push(reply);
        community(id);
        remember("댓글을 등록했습니다.", main.querySelector("#feature-status"));
      });
    }
    if (focusId) document.getElementById(`post-${focusId}`)?.focus();
  }

  function validatedText(input) {
    const value = input.value.trim();
    if (!value) {
      input.setCustomValidity("내용을 입력해 주세요.");
      input.reportValidity();
      input.addEventListener("input", () => input.setCustomValidity(""), { once: true });
    }
    return value;
  }

  function proposals() {
    const bid = bidById(params.get("bid"));
    const offering = catalog.bids.filter((entry) => entry.deadlineOffset >= 0);
    const selected = offering.some((item) => item.id === bid?.id) ? bid.id : "";
    const submit = state.role === "supplier";
    main.innerHTML = `<section class="shell feature-page">
      ${header("제안서", "하청기업은 제출을 체험하고, 원청기업은 샘플 제안서를 검토할 수 있습니다.")}
      <div class="feature-stack">
        ${submit ? `<form class="panel feature-form" id="proposal-form">
          <div class="section-title"><h2>제안서 제출</h2>${free}</div>
          <p>실제 문서 대신 체험용 파일을 선택해 주세요. 파일명과 제출 시각만 현재 브라우저에 남습니다.</p>
          <label for="proposal-bid">입찰공고</label>
          <select name="bid" id="proposal-bid" required>
            <option value="">공고를 선택해 주세요</option>
            ${offering.map((item) => `<option value="${item.id}" ${item.id === selected ? "selected" : ""}>${escape(item.title)}</option>`).join("")}
          </select>
          <label for="proposal-file">제안서 파일</label>
          <input type="file" name="file" id="proposal-file" accept=".pdf,.docx,.txt" required>
          <p class="feature-status" id="feature-status" role="status"></p>
          <div class="page-actions"><button class="button primary" type="submit">제출 기록 남기기 ${icon("arrow", 17)}</button>
          <a class="button outline" href="/my#submission-history">제출 내역 보기</a></div>
        </form>` : ""}
        ${state.role === "buyer" ? `<article class="panel resource-panel">
          <div><div class="tag-line">${sampleBadge}</div><h2>용인 물류센터 운영 제안서</h2><p>로지스브릿지 · 이커머스 풀필먼트 운영 예시</p></div>
          ${premiumLink("summary")}
        </article>` : ""}
        ${!state.role ? `<div class="panel state-panel"><h2>이용할 기업 유형을 선택해 주세요</h2>
          <div class="page-actions"><button class="button outline" type="button" data-proposal-role="buyer">원청기업</button>
          <button class="button primary" type="button" data-proposal-role="supplier">하청기업</button></div></div>` : ""}
      </div>
    </section>`;
    for (const button of main.querySelectorAll("[data-proposal-role]")) {
      button.addEventListener("click", () => {
        setRole(button.dataset.proposalRole);
        proposals();
        main.querySelector("h1").setAttribute("tabindex", "-1");
        main.querySelector("h1").focus();
      });
    }
    main.querySelector("#proposal-form")?.addEventListener("submit", (event) => {
      event.preventDefault();
      const form = event.currentTarget;
      const file = form.elements.file.files[0];
      if (!file || !/\.(pdf|docx|txt)$/i.test(file.name) || !offering.some((item) => item.id === form.elements.bid.value)) {
        main.querySelector("#feature-status").textContent = "접수 중인 공고와 PDF, DOCX 또는 TXT 형식의 파일을 선택해 주세요.";
        return;
      }
      const record = { bid: form.elements.bid.value, filename: file.name, at: Date.now() };
      state.proposals.push(record);
      form.reset();
      remember("체험용 제출 내역을 저장했습니다.", main.querySelector("#feature-status"));
    });
  }

  function companyRating(company) {
    const grades = { logisbridge: "A", onworks: "B+", tableline: "A", crewlink: "B" };
    return `<section class="panel">
      <div class="section-title"><h2>운영사 등급</h2><span class="pro-label">PRO</span></div>
      ${allowed("rating")
        ? `<p><strong class="rating-grade">${grades[company.id] || "미공개"}</strong> · 샘플 등급</p><p>예시 평가 항목: 운영 규모, 유사 프로젝트 경험, 제출 자료 수준</p>`
        : `<p>원청기업 구독에서 샘플 등급을 확인할 수 있습니다.</p><div class="page-actions">${premiumLink("rating", company.id, "등급 확인하기")}</div>`}
    </section>`;
  }

  function preferenceForm(action) {
    return `<form class="panel feature-form" id="preference-form">
      <div class="field-grid">
        <label for="preference-category">관심 분야<select id="preference-category" name="category">${options(catalog.categories, "전체 분야")}</select></label>
        <label for="preference-region">관심 지역<select id="preference-region" name="region">${options(catalog.regions, "전체 지역")}</select></label>
      </div>
      <button type="submit" class="button primary">${action} ${icon("arrow", 17)}</button>
    </form>
    ${status}<div class="feature-stack" id="preference-results" aria-live="polite"></div>`;
  }

  function matchingResults(feature, preferences) {
    const isCompany = feature === "companies";
    const items = catalog[isCompany ? "companies" : "bids"].filter((item) =>
      (!preferences.category || item.category === preferences.category) &&
      (!preferences.region || (isCompany ? item.regions.includes(preferences.region) : item.region === preferences.region)) &&
      (isCompany || item.deadlineOffset >= 0)
    );
    if (!items.length) return empty("조건에 맞는 샘플이 없습니다. 분야나 지역을 바꿔보세요.");
    return items.map((item) => {
      const reason = [
        preferences.category && `${preferences.category} 분야 일치`,
        preferences.region && `${preferences.region} 운영 지역 일치`,
      ].filter(Boolean).join(" · ") || (isCompany ? `${item.category} 전문 운영사` : "현재 접수 중인 샘플 공고");
      return `<article class="panel resource-panel">
        <div><h2>${escape(item.name || item.title)}</h2><p>${escape(reason)}</p></div>
        <a class="button outline" href="/${isCompany ? "companies" : "bids"}/${item.id}">상세 보기 ${icon("arrow", 17)}</a>
      </article>`;
    }).join("");
  }

  function premium() {
    const feature = Object.hasOwn(features, params.get("feature")) ? params.get("feature") : state.role === "buyer" ? "companies" : "bids";
    const plan = features[feature];
    const company = feature === "rating" ? companyById(params.get("item")) : null;
    let body;
    if (state.role !== plan.role) {
      body = roleNote(plan.role);
    } else if (!allowed(feature)) {
      body = `<div class="panel state-panel">
        <h2>${roles[plan.role]} 데모 구독</h2><p>데모 구독을 시작하면 해당 기업 유형의 유료 기능 예시를 모두 열어볼 수 있습니다. 실제 결제는 진행되지 않습니다.</p>
        <a class="button primary" id="activate-plan" href="/billing?${new URLSearchParams({ feature, ...(company ? { item: company.id } : {}) })}">데모 구독 시작 ${icon("arrow", 17)}</a>
      </div>`;
    } else if (feature === "rating") {
      body = company ? companyRating(company) : '<div class="panel state-panel"><h2>BPO 운영사 상세에서 확인하세요</h2><a class="button primary" href="/companies">BPO 운영사 탐색</a></div>';
    } else if (feature === "summary") {
      body = `<article class="panel resource-article"><div class="tag-line">${sampleBadge}</div>
        <h2>용인 물류센터 운영 제안서 · AI 요약 예시</h2>
        <dl class="key-values">
          <div><dt>업무 범위</dt><dd>입고·검수, 재고 관리, 피킹·포장 및 출고</dd></div>
          <div><dt>인력 운영 계획</dt><dd>현장 관리자 포함 총 45명, 성수기 교대조 추가 배치</dd></div>
          <div><dt>견적 예시</dt><dd>월 정액 운영비와 성수기 추가 인력비 별도 산정</dd></div>
        </dl></article>`;
    } else {
      body = preferenceForm(feature === "alerts" ? "알림 조건 저장" : "추천 예시 보기");
    }

    main.innerHTML = `<section class="shell feature-page">
      ${header(plan.title, plan.description, '<span class="pro-label">PRO</span>')}
      ${allowed(feature) ? '<p class="local-note">데모 구독 활성 · 화면의 AI·알림 결과는 예시입니다.</p>' : ""}
      ${body}
    </section>`;

    main.querySelector("#switch-feature-role")?.addEventListener("click", () => {
      setRole(plan.role);
      premium();
      const next = main.querySelector("#activate-plan") || main.querySelector("h1");
      next.setAttribute("tabindex", "-1");
      next.focus();
    });
    const form = main.querySelector("#preference-form");
    if (!form) return;
    if (feature === "alerts" && state.alerts) {
      form.elements.category.value = state.alerts.category;
      form.elements.region.value = state.alerts.region;
    }
    const matching = main.querySelector("#preference-results");
    if (feature === "alerts" && state.alerts) matching.innerHTML = matchingResults("alerts", state.alerts);
    form.addEventListener("submit", (event) => {
      event.preventDefault();
      const preferences = Object.fromEntries(new FormData(form));
      const target = main.querySelector("#feature-status");
      if (feature === "alerts") {
        state.alerts = preferences;
        remember("알림 체험 조건을 저장했습니다. 아래는 매칭 예시입니다.", target);
      } else {
        target.textContent = "선택한 조건에 맞는 추천 예시입니다.";
      }
      matching.innerHTML = matchingResults(feature, preferences);
    });
  }

  function profile() {
    const role = state.role;
    const active = role && state.subscribed[role];
    main.innerHTML = `<section class="shell feature-page profile-page">
      ${header("마이페이지", "찜한 공고, 제출 기록과 데모 구독을 확인하세요.")}
      <nav class="subnav" aria-label="계정과 알림">
        <a href="/settings">내 정보 · 설정</a><a href="/billing">구독 · 결제 내역</a><a href="/notices">알림 · 고객센터</a>
      </nav>
      <div class="feature-stack">
        <section class="panel resource-panel">
          <div><h2>데모 구독 상태</h2><p>${role ? `${roles[role]} · ${active ? "구독 중" : "구독하지 않음"}` : "기업 유형을 선택하면 역할별 구독을 확인할 수 있습니다."}</p></div>
          ${active ? '<button type="button" class="button outline" id="stop-plan">데모 구독 종료</button>' : premiumLink(role === "buyer" ? "companies" : "bids", "", "데모 구독 보기")}
        </section>
        <section class="panel"><h2>찜한 입찰공고</h2><div id="saved-bids" class="profile-list"></div></section>
        <section class="panel" id="submission-history"><h2>제안서 제출 기록</h2>
          ${role === "supplier" && state.proposals.length ? `<ul class="profile-list">${[...state.proposals].reverse().map(({ bid, filename, at }) => `<li><div><strong>${escape(bidById(bid)?.title || "공고")}</strong><p>${escape(filename)} · ${localDate(at)}</p></div></li>`).join("")}</ul>`
            : empty(role === "supplier" ? "아직 체험용 제출 기록이 없습니다." : "하청기업으로 전환하면 제출 기록을 확인할 수 있습니다.")}
        </section>
        <section class="panel"><h2>입찰 알림 설정</h2>
          <p>${allowed("alerts") && state.alerts ? `${escape(state.alerts.category || "전체 분야")} · ${escape(state.alerts.region || "전체 지역")}` : "하청기업 데모 구독에서 조건을 설정할 수 있습니다."}</p>
          ${allowed("alerts") && state.alerts ? `<div class="feature-stack profile-alerts"><h3>알림 예시</h3>${matchingResults("alerts", state.alerts)}</div>` : ""}
          <div class="page-actions">${premiumLink("alerts", "", "알림 설정 보기")}</div>
        </section>
      </div>
      ${status}
    </section>`;
    function savedBids() {
      const bids = state.favorites.map(bidById).filter(Boolean);
      main.querySelector("#saved-bids").innerHTML = bids.length ? bids.map((bid) => `<div class="saved-row">
        <a href="/bids/${bid.id}">${escape(bid.title)} ${icon("arrow", 17)}</a>${bookmark(bid.id)}
      </div>`).join("") : empty("아직 찜한 공고가 없습니다.");
    }
    useBookmarks(() => {
      savedBids();
      const list = main.querySelector("#saved-bids");
      list.setAttribute("tabindex", "-1");
      list.focus();
    });
    savedBids();
    main.querySelector("#stop-plan")?.addEventListener("click", () => {
      state.subscribed[role] = false;
      store();
      profile();
      main.querySelector(".premium-link")?.focus();
      main.querySelector("#feature-status").textContent = "현재 역할의 데모 구독을 종료했습니다.";
    });
  }

  const providers = { kakao: "카카오", naver: "네이버", google: "Google", apple: "Apple" };
  const account = () => state.signedIn ? state.account : null;

  function informationPage(title, description, body) {
    main.innerHTML = `<section class="shell feature-page">${header(title, description)}${body}</section>`;
  }

  function welcome() {
    const steps = [
      ["BPO 업무의 시작, RIFIT", "민간 입찰공고와 BPO 운영업체 정보를 한곳에서 살펴보세요."],
      ["기업에 맞는 경로로 시작하세요", "원청기업은 운영업체를 찾고, 하청기업은 입찰공고와 제안서 제출을 체험할 수 있습니다."],
      ["관심 공고를 모아보세요", "찜한 입찰은 마이페이지에서 확인하고, 역할별 데모 구독으로 추천과 알림도 체험할 수 있습니다."],
    ];
    function step(index) {
      const [title, description] = steps[index];
      informationPage("RIFIT 시작 안내", `${index + 1} / ${steps.length}`, `<article class="panel state-panel">
        <h2 tabindex="-1">${title}</h2><p>${description}</p>
        <div class="page-actions">
          ${index ? '<button type="button" class="button outline" id="previous-step">이전</button>' : ""}
          ${index < steps.length - 1 ? '<button type="button" class="button primary" id="next-step">다음</button>' : '<a class="button primary" href="/">기업 유형 선택하기</a>'}
          <a class="button outline" href="/">홈으로</a>
        </div></article>`);
      main.querySelector("#previous-step")?.addEventListener("click", () => step(index - 1));
      main.querySelector("#next-step")?.addEventListener("click", () => step(index + 1));
      main.querySelector("h2").focus();
    }
    step(0);
  }

  function login() {
    informationPage("로그인", "소셜 로그인 화면을 체험합니다. 실제 소셜 계정에 연결하지 않습니다.", `<div class="panel state-panel">
      <div class="page-actions provider-actions">${Object.entries(providers).map(([id, name]) =>
        `<a class="button outline" href="/terms?provider=${id}">${name}로 시작하기</a>`
      ).join("")}</div><div class="page-actions">
        <a class="button outline" href="/recover">비밀번호 찾기</a><a class="button outline" href="/welcome">서비스 둘러보기</a>
      </div></div>`);
  }

  function terms() {
    const provider = params.get("provider");
    if (!Object.hasOwn(providers, provider)) { login(); return; }
    informationPage("가입 약관 동의", `${providers[provider]} 로그인 체험 · RIFIT에서 사용할 기업 유형과 동의 항목을 확인하세요.`, `
      <form class="panel feature-form" id="terms-form">
        <label for="signup-role">기업 유형</label><select id="signup-role" name="role" required>
          <option value="">선택해 주세요</option><option value="buyer">원청기업 · 발주사</option><option value="supplier">하청기업 · 운영사</option>
        </select>
        <details><summary>서비스 이용약관 예시</summary><p>가상 공고·운영사·제안서로 기능을 체험합니다. 체험 화면의 공고는 실제 모집을 의미하지 않습니다.</p></details>
        <label class="check-control"><input type="checkbox" name="terms" required> 서비스 이용약관 동의 (필수)</label>
        <details><summary>개인정보 안내 예시</summary><p>체험에 필요한 기업 유형, 선택한 제공자 이름, 동의 상태를 현재 브라우저에 저장합니다.</p></details>
        <label class="check-control"><input type="checkbox" name="privacy" required> 개인정보 수집·이용 안내 동의 (필수)</label>
        <label class="check-control"><input type="checkbox" name="marketing"> 서비스 소식 수신 동의 (선택)</label>
        <button class="button primary" type="submit">체험 계정 시작하기 ${icon("arrow", 17)}</button>
      </form>`);
    const form = main.querySelector("#terms-form");
    form.elements.role.value = state.role;
    form.onsubmit = (event) => {
      event.preventDefault();
      const role = form.elements.role.value;
      setRole(role);
      state.account = { provider, marketing: form.elements.marketing.checked };
      state.signedIn = true;
      store();
      main.innerHTML = `<section class="shell feature-page">${header("가입 체험을 완료했습니다", "선택한 기업 유형의 기능을 바로 둘러보세요.")}
        <a class="button primary" href="${roleRoutes[role]}">${roles[role]} 기능 살펴보기 ${icon("arrow", 17)}</a>
      </section>`;
    };
  }

  function recover() {
    informationPage("비밀번호 찾기", "이메일 기반 계정의 재설정 화면을 체험합니다. 안내 메일은 발송되지 않습니다.", `<form class="panel feature-form" id="recover-form">
      <label for="recover-email">체험용 이메일</label><input id="recover-email" type="email" placeholder="demo@example.com" required>
      <button class="button primary" type="submit">재설정 요청 체험</button>${status}
      <a href="/login" class="back-link">로그인으로 돌아가기</a></form>`);
    main.querySelector("#recover-form").onsubmit = (event) => {
      event.preventDefault();
      event.currentTarget.reset();
      main.querySelector("#feature-status").textContent = "재설정 요청을 체험했습니다. 입력한 이메일은 저장되지 않습니다.";
    };
  }

  function settings() {
    const current = account();
    informationPage("내 정보와 설정", "현재 브라우저에 있는 체험 계정과 알림 설정을 관리합니다.", `<div class="feature-stack">
      <section class="panel"><h2>내 정보</h2><p>${current ? `${roles[state.role]} · ${providers[current.provider]} 체험 계정` : "현재 로그인한 체험 계정이 없습니다."}</p>
      <div class="page-actions">${current ? '<button class="button outline" type="button" id="sign-out">로그아웃</button>' : '<a class="button primary" href="/login">로그인 · 가입</a>'}</div></section>
      <section class="panel"><h2>알림 설정</h2><p>${state.muted ? "체험 알림 꺼짐" : "체험 알림 켜짐"}</p>
      <div class="page-actions"><button class="button outline" type="button" id="mute-notices">${state.muted ? "알림 켜기" : "알림 끄기"}</button>
      <a class="button outline" href="/notices">알림 목록</a></div></section>
      ${current ? `<section class="panel"><h2>회원 탈퇴</h2><p>체험 계정과 이 브라우저에 저장된 찜·구독·작성 기록을 모두 삭제합니다.</p>
        <details class="page-actions"><summary>탈퇴 확인</summary><button class="button outline" type="button" id="remove-account">체험 기록 삭제 및 탈퇴</button></details></section>` : ""}
      ${status}</div>`);
    main.querySelector("#mute-notices").onclick = () => {
      state.muted = !state.muted;
      store();
      settings();
      main.querySelector("#mute-notices").focus();
    };
    main.querySelector("#sign-out")?.addEventListener("click", () => {
      state.signedIn = false;
      store();
      settings();
      main.querySelector("#feature-status").textContent = "로그아웃했습니다.";
    });
    main.querySelector("#remove-account")?.addEventListener("click", () => {
      Object.assign(state, freshState());
      store();
      document.querySelector("#current-role").textContent = "기업 선택";
      settings();
      main.querySelector("#feature-status").textContent = "체험 계정과 기록을 삭제했습니다.";
    });
  }

  function billing(stage = "select") {
    const from = Object.hasOwn(features, params.get("feature")) ? params.get("feature") : "";
    const role = from ? features[from].role : state.role;
    const ticket = params.get("item");
    const history = (state.receipts || []).filter((entry) => entry.role === state.role);
    let body;
    if (!role || role !== state.role) {
      body = '<div class="panel state-panel"><h2>기업 유형을 선택해 주세요</h2><div class="page-actions"><a class="button outline" href="/companies?role=buyer">원청기업</a><a class="button outline" href="/bids?role=supplier">하청기업</a></div></div>';
    } else if (stage === "done") {
      body = `<div class="panel state-panel"><h2>데모 결제를 완료했습니다</h2><p>실제 청구 없이 ${roles[role]} 데모 구독이 활성화되었습니다.</p><div class="page-actions">
        <a class="button primary" href="${from ? premiumHref(from, ticket) : "/my"}">${from ? "유료 기능 체험하기" : "마이페이지"}</a>
        <a class="button outline" href="/billing">결제 내역</a></div></div>`;
    } else if (stage === "pay") {
      body = `<div class="panel state-panel"><h2>결제 확인</h2><p>${roles[role]} PRO 데모 · 결제 체험 금액 0원</p>
        <button type="button" class="button primary" id="complete-payment">데모 결제 완료하기</button></div>`;
    } else {
      body = `<div class="feature-stack"><section class="panel state-panel"><h2>상품 선택</h2>
        <p>${roles[role]} PRO 데모 · 샘플 기능 제공</p>
        ${state.subscribed[role] ? "<p>현재 데모 구독 중입니다.</p>" : '<button type="button" class="button primary" id="choose-plan">PRO 데모 선택</button>'}</section>
        <section class="panel"><h2>결제 내역</h2>${history.length ? `<ul>${history.map((entry) => `<li>${roles[entry.role]} PRO 데모 · 0원 · ${localDate(entry.at)}</li>`).join("")}</ul>` : empty("결제 체험 내역이 없습니다.")}</section></div>`;
    }
    informationPage("구독과 결제", "상품 선택부터 결제 확인과 내역까지 체험합니다.", body);
    main.querySelector("#choose-plan")?.addEventListener("click", () => billing("pay"));
    main.querySelector("#complete-payment")?.addEventListener("click", () => {
      if (!state.subscribed[role]) {
        state.subscribed[role] = true;
        state.receipts.push({ role, at: Date.now() });
        store();
      }
      billing("done");
    });
  }

  function notices() {
    informationPage("알림과 고객센터", "알림, 공지와 문의하기를 한곳에서 확인하세요.", `<div class="feature-stack">
      <section class="panel"><h2>푸시 알림 목록</h2><p>${state.muted ? "설정에서 알림 체험이 꺼져 있습니다." : "샘플 수신 목록을 확인하세요. 기기 푸시는 발송되지 않습니다."}</p>
        ${state.muted ? empty("표시할 알림이 없습니다.") : `<ul><li>RIFIT 체험판에 오신 것을 환영합니다.</li>${allowed("alerts") && state.alerts ? "<li>관심 분야와 지역에 맞는 입찰 예시가 있습니다.</li>" : ""}</ul>`}
        <div class="page-actions"><a class="button outline" href="/settings">알림 설정</a></div>
      </section>
      <section class="panel"><h2>공지</h2><p>샘플 공고에서 찜과 제안서 제출을 체험할 수 있습니다.</p></section>
      <form class="panel feature-form" id="support-form"><h2>문의하기</h2>
        <label for="support-message">문의 내용</label><textarea id="support-message" maxlength="600" required></textarea>
        <button class="button primary" type="submit">문의 제출 체험</button>${status}
      </form></div>`);
    main.querySelector("#support-form").onsubmit = (event) => {
      event.preventDefault();
      if (!validatedText(main.querySelector("#support-message"))) return;
      event.currentTarget.reset();
      main.querySelector("#feature-status").textContent = "문의 제출을 체험했습니다. 문의 내용은 서버로 전송되지 않습니다.";
    };
  }

  return { bookmark, isBookmarked, useBookmarks, bidChecklist, useBidChecklist, companyRating, premiumLink, resources, community, proposals,
    premium, profile, status, welcome, login, terms, recover, settings, billing, notices };
}
