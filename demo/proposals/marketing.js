(() => {
"use strict";

const key = "rifit-marketing-profile-v1";
const statsKey = "rifit-marketing-stats-v1";
const sponsored = [
  {name: "한빛 운영", field: "물류센터", region: "경기", headline: "수도권 풀필먼트 운영", example: "성수기 출고 인력 증원을 포함한 물류센터 운영"},
  {name: "다온 물류", field: "물류센터", region: "인천", headline: "입출고·재고 관리 전문", example: "저녁 교대조를 포함한 물류센터 운영"},
];
const draftSeed = {
  name: "새길 파트너스", field: "인력파견", region: "서울", headline: "수도권 운영 인력 지원",
  example: "고객 응대 직군의 교육·교대 운영", status: "공개", active: false, image: "",
};

function stored(name, fallback) {
  try { return JSON.parse(localStorage.getItem(name)) || fallback; }
  catch { return fallback; }
}

function profile() {
  return stored(key, draftSeed);
}

function increment(name, action) {
  const stats = stored(statsKey, {});
  const counts = Object.hasOwn(stats, name) ? stats[name] : {};
  counts[action] = (counts[action] || 0) + 1;
  Object.defineProperty(stats, name, {value: counts, enumerable: true, configurable: true});
  localStorage.setItem(statsKey, JSON.stringify(stats));
}

function marketing({output, esc, panel, form, href, button, message, role}) {
  function card(item, ad, details = false) {
    const dest = href(`?tab=showcase&company=${encodeURIComponent(item.name)}`);
    const image = /^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$/.test(item.image || "")
      ? `<img class="marketing-image" src="${esc(item.image)}" alt="">` : "";
    return `<article class="work-panel market-card">
      ${image}
      <p class="market-label">${ad ? "광고 · 홍보 구독" : esc(item.field)} · ${esc(item.region)}</p>
      ${details ? "" : `<h3>${esc(item.name)}</h3>`}<p class="market-focus">${esc(item.headline)}</p>
      <p>${esc(item.example)}</p>
      ${details ? "" : `<a href="${esc(dest)}" data-market-detail="${esc(item.name)}">업체 소개 보기</a>`}
    </article>`;
  }

  function showcase() {
    const active = profile();
    const catalog = JSON.parse(document.querySelector("#embedded-catalog")?.textContent || '{"companies":[]}');
    const listings = [...sponsored, ...catalog.companies.map(item => ({
      name: item.name, field: item.category, region: item.regions.join(" · "), regions: item.regions,
      headline: item.jobs[0], example: item.cases[0], id: item.id,
    }))];
    const published = active.status === "공개" ? active : active.published;
    if (published) listings.push(published);
    const unique = [...new Map(listings.map(item => [item.name, item])).values()];
    const selected = new URLSearchParams(location.hash.split("?")[1] || "").get("company");
    const detail = unique.find(item => item.name === selected);
    const favorites = window.rifitCompanyFavorites;
    if (detail) {
      output.innerHTML = `<a href="${href("?tab=showcase")}">← 홍보관 목록</a><h1>${esc(detail.name)}</h1>
        ${card(detail, false, true)}
        <div class="work-actions">${role === "buyer"
          ? `<button type="button" id="marketing-star" class="button outline"></button>
             <a id="marketing-candidate" class="button primary" href="${esc(href(`?tab=create&company=${encodeURIComponent(detail.name)}`))}">제안 요청 후보에 추가</a>`
          : role === "supplier" ? "" : `<a class="button primary" href="${href("?tab=showcase&role=buyer")}&amp;company=${encodeURIComponent(detail.name)}">원청 모드에서 후보 추가</a>`}
        </div>`;
      const star = document.querySelector("#marketing-star");
      if (star) {
        function update() {
          const saved = favorites.read().includes(detail.name);
          star.textContent = saved ? "찜 해제" : "업체 찜하기";
          star.setAttribute("aria-pressed", String(saved));
        }
        update();
        star.onclick = () => {
          if (favorites.toggle(detail.name)) increment(detail.name, "favorite");
          update();
        };
      }
      document.querySelector("#marketing-candidate")?.addEventListener("click", () => increment(detail.name, "candidate"));
      return;
    }
    const options = field => [...new Set(unique.flatMap(item => field === "region" ? item.regions || [item.region] : [item.field]))]
      .sort().map(name => `<option>${esc(name)}</option>`).join("");
    output.innerHTML = `<h1>운영업체 홍보관</h1><p class="work-muted">업종과 지역에 맞는 운영업체의 주력 분야와 사례를 찾아보세요.</p>
      <form class="work-panel work-grid" id="marketing-filters">
        <label>업종<select name="field"><option value="">전체 업종</option>${options("field")}</select></label>
        <label>지역<select name="region"><option value="">전체 지역</option>${options("region")}</select></label>
      </form><div id="marketing-results"></div>`;
    const filters = document.querySelector("#marketing-filters");
    const seen = new Set();
    function render() {
      const data = Object.fromEntries(new FormData(filters));
      const filtered = unique.filter(item => (!data.field || item.field === data.field) && (!data.region || (item.regions || [item.region]).includes(data.region)));
      const paidNames = new Set(sponsored.map(item => item.name));
      if (active.active && published) paidNames.add(published.name);
      const adPool = filtered.filter(item => paidNames.has(item.name));
      const offset = Math.floor((Date.now() + 9 * 3600000) / 86400000) % (adPool.length || 1);
      const ads = [...adPool.slice(offset), ...adPool.slice(0, offset)].slice(0, 3);
      ads.forEach(item => {
        if (!seen.has(item.name)) increment(item.name, "impression");
        seen.add(item.name);
      });
      const normal = filtered.filter(item => !ads.includes(item));
      document.querySelector("#marketing-results").innerHTML = `${ads.length
        ? `<h2>추천 운영업체 · 광고</h2><div class="work-grid">${ads.map(item => card(item, true)).join("")}</div>` : ""}
        <h2 class="work-section-title">일반 운영업체</h2><div class="work-grid">${normal.map(item => card(item, false)).join("")}</div>
        ${!normal.length ? "<p>이 조건에서 추가로 표시할 일반 업체가 없습니다.</p>" : ""}`;
      document.querySelectorAll("[data-market-detail]").forEach(link => {
        link.addEventListener("click", () => increment(link.dataset.marketDetail, "detail"));
      });
    }
    filters.addEventListener("change", render);
    render();
  }

  function manage() {
    const item = profile();
    const stats = stored(statsKey, {});
    const counts = Object.hasOwn(stats, item.name) ? stats[item.name] : {};
    const metrics = [
      ["노출", 126, "impression"], ["상세 클릭", 24, "detail"], ["찜", 8, "favorite"], ["제안 후보 추가", 3, "candidate"],
    ];
    output.innerHTML = `<h1>내 업체 홍보</h1><p class="work-muted">소개 등록과 홍보 구독을 체험합니다. 입력 내용은 이 브라우저에만 남습니다.</p>
      ${panel(`<h2>홍보 구독</h2><p>${item.active ? "홍보 구독 체험 중" : "무료 소개 등록"} · ${esc(item.status)}</p>
      <p>기존 하청 PRO와 별도입니다. 공개된 업체는 구독 중 홍보관의 광고 영역에 표시됩니다.</p>
      <div class="work-actions"><button id="toggle-promo" class="button primary" type="button">${item.active ? "홍보 구독 체험 종료" : "홍보 구독 체험 시작"}</button>
      <a href="${href("?tab=showcase")}">홍보관 확인</a></div>`)}
      ${panel(`<h2>홍보 성과</h2><p class="work-muted">예시 수치와 이 브라우저의 체험 기록</p>
      <table class="metric-table"><thead><tr><th>항목</th><th>건수</th></tr></thead><tbody>
      ${metrics.map(([label, baseline, field]) => `<tr><th scope="row">${label}</th><td>${baseline + (counts[field] || 0)}</td></tr>`).join("")}
      </tbody></table>`)}
      <form id="marketing-profile" class="work-panel work-stack"><h2>업체 소개 등록</h2>
        <div class="work-grid">${[["name", "업체명"], ["field", "업종"], ["region", "지역"], ["headline", "주력 분야·한 줄 소개"]].map(([key, label]) =>
          `<label>${label}<input name="${key}" required maxlength="80" value="${esc(item[key])}"></label>`).join("")}</div>
        <label>대표 운영 사례<textarea name="example" required maxlength="240">${esc(item.example)}</textarea></label>
        <label>공개 이미지 · 선택<input name="image" type="file" accept="image/png,image/jpeg,image/webp"></label>
        <div class="work-actions"><button class="button outline" type="button" id="preview-promo">미리보기</button>${button("검토 요청")}</div>
      </form><div id="promo-preview"></div>
      ${item.status === "검토 대기" ? panel('<p>체험에서 관리자 검토 단계를 확인할 수 있습니다.</p><button class="button outline" id="approve-promo" type="button">검토 완료 체험</button>') : ""}`;
    const save = (next, notice) => {
      localStorage.setItem(key, JSON.stringify(next));
      manage();
      message(notice);
    };
    document.querySelector("#toggle-promo").onclick = () => save({...item, active: !item.active},
      item.active ? "홍보 구독 체험을 종료했습니다." : "홍보 구독 체험을 시작했습니다.");
    document.querySelector("#approve-promo")?.addEventListener("click", () =>
      save({...item, status: "공개", published: null}, "검토 완료 예시입니다. 업체 소개가 홍보관에 표시됩니다."));
    async function values(formData) {
      const data = Object.fromEntries(["name", "field", "region", "headline", "example"].map(key => [key, formData.get(key).trim()]));
      if (Object.values(data).some(value => !value)) throw new Error("업체 소개 항목을 모두 입력해 주세요.");
      const image = formData.get("image");
      if (!image.size) return {...data, image: item.image};
      if (!["image/png", "image/jpeg", "image/webp"].includes(image.type) || image.size > 512000) {
        throw new Error("500KB 이하의 PNG, JPEG, WebP 이미지를 선택해 주세요.");
      }
      const url = await new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(reader.result);
        reader.onerror = () => reject(new Error("이미지를 읽을 수 없습니다."));
        reader.readAsDataURL(image);
      });
      return {...data, image: url};
    }
    document.querySelector("#preview-promo").onclick = async () => {
      const node = document.querySelector("#marketing-profile");
      if (node.reportValidity()) {
        try { document.querySelector("#promo-preview").innerHTML = card(await values(new FormData(node)), false); }
        catch (error) { message(error.message); }
      }
    };
    form("marketing-profile", async (_, node) => {
      const next = await values(new FormData(node));
      if (sponsored.some(company => company.name === next.name) ||
          JSON.parse(document.querySelector("#embedded-catalog")?.textContent || '{"companies":[]}').companies.some(company => company.name === next.name)) {
        throw new Error("이미 등록된 예시 업체명입니다. 다른 이름을 입력해 주세요.");
      }
      const published = item.status === "공개" ? {...item, published: null} : item.published;
      save({...item, ...next, published, status: "검토 대기"}, "검토 요청을 저장했습니다.");
    });
  }

  return {showcase, manage};
}

window.rifitMarketing = marketing;
window.rifitMarketingProfile = profile;
})();
