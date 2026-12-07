(() => {
"use strict";

const demoStateKey = "rifit-example-exchange-v1";
const demoOwner = "example-owner";
const demoCompanies = ["한빛 운영", "다온 물류", "새길 파트너스"];
const newId = () => crypto.randomUUID();
const sampleDeadline = () => new Date(Date.now() + 7 * 24 * 60 * 60 * 1000).toISOString();

function examples() {
  const proposals = [
    {staff: "현장 관리자 포함 18명", hours: "평일 08:00~20:00", start: "계약 후 3주",
      monthly: "3,450만 원", extras: "초기 교육비 포함", alternative: "성수기 4명 추가 투입 가능", requirements: ["충족"]},
    {staff: "현장 관리자 포함 20명", hours: "평일 08:00~22:00", start: "계약 후 4주",
      monthly: "3,720만 원", extras: "초기 시스템 연동비 200만 원", alternative: "주말 운영 별도 협의", requirements: ["충족"]},
  ];
  return {
    id: demoOwner, details: {title: "수도권 물류센터 운영 위탁", region: "경기 이천",
      scope: "입고 검수, 재고 관리, 피킹과 출고를 담당할 운영 파트너를 선정합니다.",
      headcount: "18명 이상", start: "계약 후 4주 이내", budget: "월 4,000만 원 이내",
      deadline: sampleDeadline(), criteria: [
        {name: "18명 이상 투입 계획", points: 35, required: true},
        {name: "유사 운영 실적", points: 30, required: false},
        {name: "가격과 추가 비용", points: 35, required: false},
      ]}, invitations: demoCompanies.map((name, index) => ({
        id: `example-supplier-${index}`, name, participation: index < 2 ? "참여 예정" : "회신 대기",
        proposal: proposals[index] ?? null, filename: null, versions: [],
        review: null, submitted: index < 2,
      })), messages: [{role: "원청 공유", text: "성수기 추가 인력 계획은 공통 비교 항목에 적어주세요."}],
      selected: null, closed: false,
  };
}

function readDemo() {
  const saved = JSON.parse(localStorage.getItem(demoStateKey) || "[]");
  if (!saved.some(row => row.id === demoOwner)) saved.push(examples());
  return saved;
}

function demoInvites(companies) {
  return companies.map(name => ({id: newId(), name, participation: "회신 대기", filename: null, versions: [],
    proposal: null, review: null, submitted: false}));
}

function projectInvites(invitations) {
  return invitations.map(({id, name}) => ({id, name, key: "demo"}));
}

async function demoApi(action, data = {}) {
  const state = readDemo();
  const save = () => localStorage.setItem(demoStateKey, JSON.stringify(state));
  if (action === "create") {
    if (data.role === "supplier") throw new Error("원청기업만 제안을 요청할 수 있습니다.");
    if (data.companies.length < 2) throw new Error("예시로 두 곳 이상을 초대해 주세요.");
    if (data.companies.some(name => !name.trim() || name.length > 100)) throw new Error("업체명을 100자 이내로 입력해 주세요.");
    if (data.criteria.some(item => !item.name || !Number.isInteger(item.points) || item.points < 1) ||
        data.criteria.reduce((sum, item) => sum + item.points, 0) !== 100) {
      throw new Error("평가 기준과 배점 합계 100점을 확인해 주세요.");
    }
    const details = Object.fromEntries(["title", "scope", "region", "headcount", "start", "budget", "criteria"]
      .map(name => [name, data[name]]));
    details.deadline = new Date(data.deadline + "+09:00").toISOString();
    if (Date.parse(details.deadline) <= Date.now()) throw new Error("미래 날짜를 선택해 주세요.");
    const request = {id: newId(), details, invitations: demoInvites(data.companies), messages: [], selected: null, closed: false};
    state.push(request);
    save();
    return {id: request.id, key: "demo", invitations: projectInvites(request.invitations)};
  }

  const found = state.find(item => item.id === data.id || item.invitations.some(row => row.id === data.id));
  if (!found) throw new Error("이 브라우저에서 만든 체험 요청을 찾을 수 없습니다.");
  const owner = found.id === data.id;
  const expectedRole = owner ? "buyer" : "supplier";
  if (data.role && data.role !== expectedRole) {
    throw new Error(owner ? "원청기업만 요청 관리와 업체별 제안 비교를 할 수 있습니다." : "하청기업 화면에서 받은 요청을 열어주세요.");
  }
  const member = found.invitations.find(row => row.id === data.id);
  const target = found.invitations.find(row => row.id === data.invitation);
  if (action === "view") {
    const result = structuredClone(found);
    result.owner = owner;
    result.visible = true;
    if (!owner) {
      result.invitations = result.invitations.filter(row => row.id === data.id);
      result.invitations[0].review = null;
      result.selected = null;
    }
    // The mock stores comparable fields only. The comparison UI can still open score forms.
    if (owner) result.invitations.forEach(row => { if (row.submitted) row.filename = "예시 제안"; });
    return result;
  }
  if (action === "evaluate" && owner && target?.submitted) {
    const proposal = target.proposal;
    const sampleScores = {"example-supplier-0": [33, 24, 32], "example-supplier-1": [35, 25, 27]};
    const scores = sampleScores[target.id];
    const detail = scores ? found.details.criteria.map((criterion, index) =>
      `${criterion.name} · ${scores[index]}/${criterion.points}점`
    ).join("\n") : "직접 입력한 제안은 예비 점수 없이 입력한 항목만 보여줍니다.";
    return {analysis: `AI 요약·예비 평가 예시${scores ? ` · ${scores.reduce((sum, points) => sum + points, 0)}점` : ""}\n${detail}\n\n투입 인원 ${proposal.staff} · 운영 시간 ${proposal.hours}\n월 운영비 ${proposal.monthly}\n확인 사항: ${proposal.extras || "별도 조건을 확인하세요."}`};
  }
  if (action === "review" && owner && target?.submitted) {
    target.review = {scores: data.scores, reason: data.reason, total: data.scores.reduce((sum, score) => sum + score, 0)};
  } else if (action === "select" && owner && target?.submitted && found.selected === null) {
    found.selected = target.id;
    found.closed = true;
  } else if (action === "close" && owner && !found.closed) {
    found.selected = "";
    found.closed = true;
  } else if (action === "invite" && owner && !found.closed) {
    const existingNames = new Set(found.invitations.map(row => row.name));
    if (!data.companies.length || data.companies.some(name => !name.trim() || existingNames.has(name))) {
      throw new Error("아직 초대하지 않은 업체명을 입력해 주세요.");
    }
    const added = demoInvites([...new Set(data.companies)]);
    found.invitations.push(...added);
    save();
    return {invitations: projectInvites(added)};
  } else if (action === "reschedule" && owner && !found.closed) {
    found.details.deadline = new Date(data.deadline + "+09:00").toISOString();
    found.messages.push({role: "마감 변경", text: data.deadline.replace("T", " ") + " (한국시간)"});
  } else if (action === "message" && !found.closed) {
    found.messages.push({role: owner ? "원청 공유" : "업체 질문", text: data.message});
  } else if (action === "participation" && member && !found.closed) {
    member.participation = data.participation;
  } else if (action === "submit" && member && !found.closed) {
    member.proposal = Object.fromEntries(
      ["staff", "hours", "start", "monthly", "extras", "alternative", "requirements"].map(name => [name, data[name]])
    );
    member.submitted = true;
    member.participation = "참여 예정";
  } else {
    throw new Error("공개 체험판에서 제공하지 않는 동작입니다.");
  }
  save();
  return {ok: true};
}

window.rifitProposalDemo = {demoApi, demoCompanies, demoOwner};
})();
