(() => {
"use strict";

const demoStateKey = "rifit-example-exchange-v1";
const demoOwner = "example-owner";
const demoCompanies = ["한빛 운영", "다온 물류", "새길 파트너스"];
const newId = () => crypto.randomUUID();
const sampleDeadline = (days = 7) => new Date(Date.now() + days * 86400000).toISOString();
const pastDeadline = request => Date.parse(request.details.deadline) <= Date.now();
const closed = request => request.closed || pastDeadline(request);
const scoreFixtures = {"example-supplier-0": [33, 24, 32], "example-supplier-1": [35, 25, 27]};

function scoresFor(item) {
  return item.submitted && !item.submittedAt ? scoreFixtures[item.id] || null : null;
}

function requestStatus(item) {
  return item.selected ? "선정 완료" : closed(item) ? "심사 중" : "접수 중";
}

function examples() {
  const proposals = [
    {staff: "현장 관리자 포함 18명", hours: "평일 08:00~20:00", start: "계약 후 3주",
      monthly: "3,450만 원", initialCost: "0", extras: "초기 교육비 포함", alternative: "성수기 4명 추가 투입 가능", requirements: ["충족"]},
    {staff: "현장 관리자 포함 20명", hours: "평일 08:00~22:00", start: "계약 후 4주",
      monthly: "3,720만 원", initialCost: "200", extras: "초기 시스템 연동비 200만 원", alternative: "주말 운영 별도 협의", requirements: ["조건부 충족"]},
  ];
  return {
    id: demoOwner, details: {title: "수도권 물류센터 운영 위탁", region: "경기 이천",
      scope: "입고 검수, 재고 관리, 피킹과 출고를 담당할 운영 파트너를 선정합니다.",
      headcount: "18명 이상", start: "계약 후 4주 이내", budget: "월 4,000만 원 이내",
      deadline: sampleDeadline(), months: "12", criteria: [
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
  const extra = [
    ["example-night", "야간 출고 인력 운영", 2, false],
    ["example-returns", "반품 검수 현장 운영", -1, true],
  ];
  for (const [id, title, days, complete] of extra) {
    if (saved.some(row => row.id === id)) continue;
    const example = examples();
    example.id = id;
    example.details = {...example.details, title, deadline: sampleDeadline(days)};
    example.invitations = example.invitations.map((row, index) => ({...row, id: `${id}-${index}`}));
    if (!complete) {
      example.invitations[1].submitted = false;
      example.invitations[1].proposal = null;
    } else {
      example.closed = true;
      example.selected = example.invitations[0].id;
      const supplier = example.invitations[2];
      supplier.proposal = {...example.invitations[0].proposal};
      supplier.submitted = true;
      supplier.participation = "참여 예정";
      supplier.submittedAt = sampleDeadline(-2);
    }
    saved.push(example);
  }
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
  if (action === "owner-list" && data.role !== "supplier") {
    return state.map(item => ({
      id: item.id, title: item.details.title, deadline: item.details.deadline, status: requestStatus(item),
      invited: item.invitations.length,
      participating: item.invitations.filter(row => row.participation === "참여 예정" || row.submitted).length,
      submitted: item.invitations.filter(row => row.submitted).length,
    })).sort((a, b) => a.deadline.localeCompare(b.deadline));
  }
  if (action === "create") {
    if (data.role === "supplier") throw new Error("원청기업만 제안을 요청할 수 있습니다.");
    if (data.companies.length < 2) throw new Error("예시로 두 곳 이상을 초대해 주세요.");
    if (data.companies.some(name => !name.trim() || name.length > 100)) throw new Error("업체명을 100자 이내로 입력해 주세요.");
    if (data.criteria.some(item => !item.name || !Number.isInteger(item.points) || item.points < 1) ||
        data.criteria.reduce((sum, item) => sum + item.points, 0) !== 100) {
      throw new Error("평가 기준과 배점 합계 100점을 확인해 주세요.");
    }
    const details = Object.fromEntries(["title", "scope", "region", "headcount", "start", "budget", "months", "criteria"]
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
  if (action === "inbox" && !owner) {
    return state.flatMap(item => item.invitations.filter(invite => invite.name === member.name).map(invite => ({
      id: invite.id, name: invite.name, title: item.details.title, deadline: item.details.deadline,
      closed: closed(item), submitted: invite.submitted, draft: Boolean(invite.draft), participation: invite.participation,
    }))).sort((a, b) => a.deadline.localeCompare(b.deadline));
  }
  if (action === "view") {
    const result = structuredClone(found);
    result.owner = owner;
    result.closed = closed(found);
    result.visible = true;
    if (!owner) {
      result.invitations = result.invitations.filter(row => row.id === data.id);
      result.invitations[0].review = null;
      result.selected = null;
      result.events = (result.events || []).filter(event => !event.invitation || event.invitation === member.id);
    }
    // The mock stores comparable fields only. The comparison UI can still open score forms.
    if (owner) result.invitations.forEach(row => {
      delete row.draft;
      if (row.submitted) row.filename = "예시 제안";
      row.aiScores = data.pro ? scoresFor(row) : null;
    });
    return result;
  }
  if (action === "evaluate" && owner && target?.submitted) {
    const proposal = target.proposal;
    const scores = scoresFor(target);
    const detail = scores ? found.details.criteria.map((criterion, index) =>
      `${criterion.name} · ${scores[index]}/${criterion.points}점`
    ).join("\n") : "직접 입력한 제안은 예비 점수 없이 입력한 항목만 보여줍니다.";
    return {analysis: `AI 요약·예비 평가 예시${scores ? ` · ${scores.reduce((sum, points) => sum + points, 0)}점` : ""}\n${detail}\n\n투입 인원 ${proposal.staff} · 운영 시간 ${proposal.hours}\n월 운영비 ${proposal.monthly}\n확인 사항: ${proposal.extras || "별도 조건을 확인하세요."}`};
  }
  if (action === "review" && owner && target?.submitted) {
    if (!Array.isArray(data.scores) || data.scores.length !== found.details.criteria.length ||
        data.scores.some((value, index) => !Number.isInteger(value) || value < 0 || value > found.details.criteria[index].points)) {
      throw new Error("각 평가 항목의 배점 범위에서 점수를 입력해 주세요.");
    }
    target.review = {scores: data.scores, reason: data.reason, field: data.field, total: data.scores.reduce((sum, score) => sum + score, 0)};
  } else if (action === "select" && owner && target?.submitted && !found.selected) {
    found.selected = target.id;
    found.closed = true;
    found.invitations.forEach(item => { delete item.revision; });
  } else if (action === "close" && owner && !closed(found)) {
    found.closed = true;
  } else if (action === "invite" && owner && !closed(found)) {
    const existingNames = new Set(found.invitations.map(row => row.name));
    if (!data.companies.length || data.companies.some(name => !name.trim() || existingNames.has(name))) {
      throw new Error("아직 초대하지 않은 업체명을 입력해 주세요.");
    }
    const added = demoInvites([...new Set(data.companies)]);
    found.invitations.push(...added);
    save();
    return {invitations: projectInvites(added)};
  } else if (action === "reschedule" && owner && !closed(found)) {
    const date = new Date(data.deadline + "+09:00");
    if (Number.isNaN(date.getTime()) || date <= new Date()) throw new Error("미래 날짜를 선택해 주세요.");
    found.details.deadline = date.toISOString();
    (found.events ||= []).push({text: "제안 마감 변경", date: new Date().toISOString()});
    found.messages.push({role: "마감 변경", text: data.deadline.replace("T", " ") + " (한국시간)"});
  } else if (action === "message" && !closed(found)) {
    const date = new Date().toISOString();
    found.messages.push({role: owner ? "원청 공유" : "업체 질문", text: data.message, date});
    (found.events ||= []).push({text: owner ? "공통 안내 등록" : "공통 질문 등록", date});
  } else if (action === "participation" && member && !closed(found)) {
    member.participation = data.participation;
  } else if (action === "revision-request" && owner && target?.submitted && !found.selected) {
    target.revision = String(data.reason || "").trim();
    if (!target.revision) throw new Error("보완 요청 내용을 입력해 주세요.");
    (found.events ||= []).push({text: `${target.name}에 제안 보완 요청`, date: new Date().toISOString(), invitation: target.id});
  } else if ((action === "submit" || action === "save-draft") && member && (!closed(found) || member.revision)) {
    const proposal = Object.fromEntries(
      ["staff", "hours", "start", "monthly", "initialCost", "extras", "alternative", "experience", "requirements"]
        .map(name => [name, data[name]])
    );
    if (action === "save-draft") {
      member.draft = proposal;
    } else {
      if (["staff", "hours", "start", "monthly"].some(name => !proposal[name]?.trim())) {
        throw new Error("인원, 운영 시간, 시작일, 월 운영비를 입력해 주세요.");
      }
      const updated = member.submitted;
      if (updated) (member.previous ||= []).push({proposal: member.proposal, date: member.submittedAt});
      member.proposal = proposal;
      member.submitted = true;
      member.submittedAt = new Date().toISOString();
      member.participation = "참여 예정";
      member.review = null;
      delete member.revision;
      delete member.draft;
      (found.events ||= []).push({text: `${member.name} ${updated ? "수정 제안 제출" : "제안 제출"}`, date: member.submittedAt, invitation: member.id});
    }
  } else {
    throw new Error("공개 체험판에서 제공하지 않는 동작입니다.");
  }
  save();
  return {ok: true};
}

window.rifitProposalDemo = {demoApi, demoCompanies, demoOwner};
})();
