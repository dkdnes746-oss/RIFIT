"use strict";

const {createHash, randomUUID} = require("node:crypto");

const MAX_PDF_BYTES = 4 * 1024 * 1024;
const MAX_FILES = 4;
const LIST_LIMIT = 60;
const DEFAULT_RUBRIC = [
  {id: "staff", label: "운영 인력 계획", weight: 40},
  {id: "experience", label: "유사 운영 실적", weight: 35},
  {id: "cost", label: "비용과 별도 조건", weight: 25},
];

function error(status, message) {
  return Object.assign(new Error(message), {status});
}

function record(value, label) {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw error(400, `${label} 형식이 올바르지 않습니다.`);
  }
  return value;
}

function text(value, label, max, required = false) {
  if (value == null && !required) return "";
  if (typeof value !== "string" || value.trim().length > max || (required && !value.trim())) {
    throw error(400, `${label}은 최대 ${max}자로 입력해 주세요.`);
  }
  return value.trim();
}

function id(value, label = "항목") {
  if (typeof value !== "string" || !/^[\p{L}\p{N}_-]{1,128}$/u.test(value) ||
      ["__proto__", "constructor", "prototype"].includes(value)) {
    throw error(400, `${label} 식별자가 올바르지 않습니다.`);
  }
  return value;
}

function list(value, label, cap) {
  if (!Array.isArray(value) || value.length > cap) {
    throw error(400, `${label}은 최대 ${cap}개까지 입력할 수 있습니다.`);
  }
  return value;
}

function choice(value, label, values) {
  if (!values.includes(value)) throw error(400, `${label}을 선택해 주세요.`);
  return value;
}

function dateInFuture(value) {
  const match = typeof value === "string" &&
    /^(\d{4}-\d{2}-\d{2})T\d{2}:\d{2}(?::\d{2}(?:\.\d{1,3})?)?(?:Z|[+-]\d{2}:\d{2})$/.exec(value);
  if (!match) {
    throw error(400, "마감일과 시간대를 지정해 주세요.");
  }
  const calendar = new Date(`${match[1]}T00:00:00Z`);
  if (!Number.isFinite(calendar.getTime()) || calendar.toISOString().slice(0, 10) !== match[1]) {
    throw error(400, "올바른 마감일을 선택해 주세요.");
  }
  const time = Date.parse(value);
  if (!Number.isFinite(time) || time <= Date.now()) {
    throw error(400, "마감일은 현재 이후여야 합니다.");
  }
  return new Date(time).toISOString();
}

function expectVersion(value, expected) {
  if (!Number.isSafeInteger(value) || value < 0) throw error(400, "현재 버전이 필요합니다.");
  if (value !== expected) throw error(409, "다른 변경이 저장되었습니다. 새로고침 후 다시 시도해 주세요.");
}

function needRole(ctx, role) {
  if (ctx.role !== role) throw error(403, "이 작업을 사용할 수 있는 기업 역할이 아닙니다.");
}

function ownRfp(ctx, rfp) {
  return ctx.role === "buyer" && rfp.buyerId === ctx.orgId;
}

function statusOf(rfp) {
  return rfp.status === "open" && Date.parse(rfp.due) <= Date.now() ? "review" : rfp.status;
}

function canReadRfp(ctx, rfp) {
  if (ownRfp(ctx, rfp)) return true;
  return ctx.role === "operator" && rfp.status !== "draft" &&
    ((rfp.invited || []).includes(ctx.orgId) ||
      (rfp.visibility === "public" && statusOf(rfp) === "open"));
}

function canSubmitRfp(ctx, rfp) {
  return ctx.role === "operator" && canReadRfp(ctx, rfp) && statusOf(rfp) === "open";
}

function readable(ctx, rfp, ownProposal) {
  if (!canReadRfp(ctx, rfp) && !(ctx.role === "operator" && rfp.status !== "draft" && ownProposal)) {
    throw error(404, "열람할 수 있는 입찰 공고를 찾을 수 없습니다.");
  }
}

function rubricOf(value) {
  const criteria = list(value, "평가 항목", 20).map((item, index) => {
    const row = record(item, "평가 항목");
    const key = id(row.id ?? DEFAULT_RUBRIC[index]?.id ?? `criterion-${index + 1}`, "평가 항목");
    const fixed = DEFAULT_RUBRIC.find((entry) => entry.id === key);
    const weight = row.weight ?? row.points;
    if (!Number.isInteger(weight) || weight < 1 || weight > 100) {
      throw error(400, "평가 배점은 1점에서 100점 사이의 정수여야 합니다.");
    }
    return {
      id: key,
      label: fixed?.label ?? text(row.label ?? row.name, "평가 항목명", 120, true),
      weight,
    };
  });
  if (new Set(criteria.map((row) => row.id)).size !== criteria.length ||
      DEFAULT_RUBRIC.some((fixed) => !criteria.some((row) => row.id === fixed.id)) ||
      criteria.reduce((sum, row) => sum + row.weight, 0) !== 100) {
    throw error(400, "기본 평가 항목 세 개를 포함하고 배점 합계를 100점으로 입력해 주세요.");
  }
  return criteria;
}

function requirementsOf(value) {
  const requirements = list(value, "요구 서류", 30).map((item, index) => {
    const row = typeof item === "string" ? {label: item} : record(item, "요구 서류");
    return {
      id: id(row.id ?? `requirement-${index + 1}`, "요구 서류"),
      label: text(row.label ?? row.name, "요구 서류명", 120, true),
      required: row.required !== false,
      kind: choice(row.kind ?? "text", "증빙 형태", ["text", "pdf"]),
    };
  });
  if (new Set(requirements.map((row) => row.id)).size !== requirements.length) {
    throw error(400, "중복된 요구 서류가 있습니다.");
  }
  return requirements;
}

function rfpInput(input, previous = {}) {
  const choose = (key, fallback) => input[key] ?? previous[key] ?? fallback;
  return {
    title: text(choose("title"), "입찰명", 140, true),
    description: text(choose("description"), "업무 설명", 10000, true),
    category: text(choose("category"), "업무 분야", 80, true),
    region: text(choose("region"), "운영 지역", 80),
    sector: choice(choose("sector", "private"), "입찰 유형", ["public", "private"]),
    visibility: choice(choose("visibility", "public"), "공고 공개 범위", ["public", "invite"]),
    due: dateInFuture(choose("due")),
    rubric: rubricOf(choose("rubric", DEFAULT_RUBRIC)),
    requirements: requirementsOf(choose("requirements", [])),
  };
}

async function eligibleInvites(ctx, value) {
  const ids = [...new Set(list(value, "초대 업체", 30).map((item) => id(item, "업체")))];
  if (ids.includes(ctx.orgId)) throw error(400, "자사에는 초대할 수 없습니다.");
  if (!ids.length) return ids;
  const organizations = await ctx.db.getAll(...ids.map((orgId) => ctx.db.collection("organizations").doc(orgId)));
  if (organizations.some((snapshot) => {
    const organization = snapshot.data();
    return organization?.role !== "operator" || organization?.status !== "approved";
  })) {
    throw error(400, "승인된 운영기업만 초대할 수 있습니다.");
  }
  return ids;
}

async function lookupOperator(ctx, input) {
  needRole(ctx, "buyer");
  const operatorId = id(input.operatorId, "업체");
  const snapshot = await ctx.db.collection("organizations").doc(operatorId).get();
  const company = snapshot.data();
  if (company?.role !== "operator" || company?.status !== "approved") {
    throw error(404, "승인된 운영기업을 찾을 수 없습니다.");
  }
  return {operatorId, name: company.name};
}

function openRecord(snapshot) {
  if (!snapshot.exists) throw error(404, "입찰 공고를 찾을 수 없습니다.");
  return snapshot.data();
}

function docData(doc) {
  return {...doc.data(), id: doc.id};
}

function fileInfo(files = []) {
  return files.map(({id, name, size, requirementId}) => ({id, name, size, requirementId: requirementId ?? null}));
}

function rfpView(ctx, rfpId, item) {
  return {
    id: rfpId,
    buyerId: item.buyerId,
    buyerName: item.buyerName,
    title: item.title,
    description: item.description,
    category: item.category,
    region: item.region ?? "",
    sector: item.sector,
    visibility: item.visibility,
    status: item.status,
    effectiveStatus: statusOf(item),
    due: item.due,
    invited: ownRfp(ctx, item) ? (item.invited ?? []) :
      (item.invited ?? []).filter((operatorId) => operatorId === ctx.orgId),
    ...(ownRfp(ctx, item) ? {invitedCount: item.invited?.length ?? 0, submittedCount: item.submittedCount ?? 0} : {}),
    rubric: item.rubric ?? [],
    rubricVersion: item.rubricVersion ?? 1,
    requirements: item.requirements ?? [],
    files: fileInfo(item.files),
    version: item.version,
    updatedAt: item.updatedAt,
    publishedAt: item.publishedAt ?? null,
    selectedOperatorId: ownRfp(ctx, item) ? (item.selectedOperatorId ?? null) : null,
  };
}

function proposalView(ctx, item, owner) {
  const output = {
    operatorId: item.operatorId,
    operatorName: item.operatorName,
    status: item.status,
    version: item.version,
    revision: item.revision ?? 0,
    submittedAt: item.submittedAt ?? null,
    updatedAt: item.updatedAt,
    answers: item.answers ?? {},
    notes: item.notes ?? "",
    price: item.price ?? null,
    files: fileInfo(item.files),
    revisionRequest: item.revisionRequest ?? null,
  };
  if (owner) {
    output.assessment = item.assessment ?? null;
    if (ctx.workPro) output.aiEvaluation = item.aiEvaluation ?? null;
  } else if (item.draft) {
    output.draft = item.draft;
  }
  return output;
}

function rfpRef(ctx, rfpId) {
  return ctx.db.collection("rfps").doc(id(rfpId, "입찰"));
}

function proposalRef(ref, operatorId) {
  return ref.collection("proposals").doc(id(operatorId, "업체"));
}

function history(tx, ref, fields) {
  tx.set(ref.collection("history").doc(), {at: new Date().toISOString(), ...fields});
}

function csvCell(value) {
  let entry = String(value ?? "");
  if (/^\s*[=+\-@]/.test(entry) || /^[\t\r\n]/.test(entry)) entry = "'" + entry;
  return '"' + entry.replace(/"/g, '""') + '"';
}

function proposalInput(rfp, input) {
  const raw = record(input.answers ?? {}, "요구 서류 답변");
  const answers = Object.fromEntries((rfp.requirements ?? []).map(({id}) =>
    [id, text(Object.hasOwn(raw, id) ? raw[id] : "", "요구 서류 답변", 1600)]));
  const price = input.price == null || input.price === "" ? null : input.price;
  if (price !== null && (!Number.isSafeInteger(price) || price < 0)) {
    throw error(400, "제안 금액은 0 이상의 원 단위 정수여야 합니다.");
  }
  return {answers, price, notes: text(input.notes, "제안 메모", 10000)};
}

function pdfUpload(item, requirements) {
  const fields = record(item, "PDF");
  const name = text(fields.name, "파일명", 160, true);
  if (!/\.pdf$/i.test(name) || /[\/\\\u0000-\u001f\u007f]/.test(name) ||
      typeof fields.base64 !== "string" || fields.base64.length > Math.ceil(MAX_PDF_BYTES / 3) * 4 ||
      !/^[A-Za-z0-9+/]+={0,2}$/.test(fields.base64)) {
    throw error(400, "4MB 이하의 PDF만 첨부할 수 있습니다.");
  }
  const bytes = Buffer.from(fields.base64, "base64");
  if (!bytes.length || bytes.length > MAX_PDF_BYTES ||
      bytes.toString("base64").replace(/=+$/, "") !== fields.base64.replace(/=+$/, "") ||
      bytes.subarray(0, 5).toString() !== "%PDF-" ||
      !/%%EOF[\u0000\t\r\n\f ]*$/.test(bytes.subarray(-1024).toString("latin1"))) {
    throw error(400, "PDF 형식이 올바르지 않습니다.");
  }
  const requirementId = fields.requirementId == null ? null : id(fields.requirementId, "요구 서류");
  if (requirementId && !requirements.some((entry) => entry.id === requirementId)) {
    throw error(400, "파일에 연결된 요구 서류가 없습니다.");
  }
  return {name, bytes, requirementId};
}

async function uploadFiles(ctx, value, prefix, requirements) {
  const items = list(value ?? [], "PDF 첨부", MAX_FILES).map((item) => pdfUpload(item, requirements));
  const saved = [];
  try {
    for (const {name, bytes, requirementId} of items) {
      if (!ctx.bucket) throw error(503, "파일 저장소를 사용할 수 없습니다.");
      const fileId = randomUUID();
      const path = `${prefix}/${fileId}.pdf`;
      saved.push({id: fileId, name, path, size: bytes.length, requirementId,
        sha256: createHash("sha256").update(bytes).digest("hex")});
      await ctx.bucket.file(path).save(bytes, {resumable: false, validation: "crc32c",
        metadata: {contentType: "application/pdf", cacheControl: "private,no-store"}});
    }
    return saved;
  } catch (failure) {
    await discardUploads(ctx, saved);
    throw failure;
  }
}

async function discardUploads(ctx, files) {
  await Promise.allSettled(files.map(({path}) => ctx.bucket.file(path).delete({ignoreNotFound: true})));
}

async function discardRejectedUploads(ctx, files, failure) {
  // A transport failure does not establish that a Firestore commit failed.
  if (failure.status >= 400 && failure.status < 500) await discardUploads(ctx, files);
}

function chooseFiles(input, previous = [], newFiles) {
  if (input.retainFileIds === undefined) {
    return newFiles.length ? newFiles : previous;
  }
  const retained = new Set(list(input.retainFileIds, "유지할 파일", MAX_FILES).map((key) => id(key, "파일")));
  const files = previous.filter((file) => retained.has(file.id));
  if (files.length !== retained.size || files.length + newFiles.length > MAX_FILES) {
    throw error(400, "첨부파일을 다시 선택해 주세요.");
  }
  return [...files, ...newFiles];
}

function checkSubmission(rfp, proposal, files) {
  for (const requirement of rfp.requirements ?? []) {
    const satisfied = requirement.kind === "pdf" ? files.some((file) => file.requirementId === requirement.id) :
      Boolean(proposal.answers[requirement.id]);
    if (requirement.required && !satisfied) {
      throw error(400, `필수 요구사항을 충족해 주세요. ${requirement.label}`);
    }
  }
}

async function create(ctx, input) {
  needRole(ctx, "buyer");
  const fields = rfpInput(input);
  const invited = await eligibleInvites(ctx, input.invited ?? []);
  const ref = ctx.db.collection("rfps").doc();
  const files = await uploadFiles(ctx, input.files, `rfps/${ref.id}/briefs`, []);
  const now = new Date().toISOString();
  const item = {...fields, invited, files, buyerId: ctx.orgId, buyerName: ctx.org.name,
    status: "draft", version: 1, rubricVersion: 1, submittedCount: 0, createdAt: now, updatedAt: now};
  try {
    await ctx.db.runTransaction(async (tx) => {
      tx.create(ref, item);
      history(tx, ref, {type: "created", summary: "입찰 초안 생성", version: item.version});
    });
  } catch (failure) {
    await discardRejectedUploads(ctx, files, failure);
    throw failure;
  }
  return {id: ref.id, rfp: rfpView(ctx, ref.id, item)};
}

async function buyerChange(ctx, action, input) {
  needRole(ctx, "buyer");
  const ref = rfpRef(ctx, input.rfpId);
  const pendingInvites = input.invited ?? input.operatorIds;
  const invited = pendingInvites === undefined ? null : await eligibleInvites(ctx, pendingInvites);
  let uploaded = [];
  if (action === "update" && input.files !== undefined) {
    const current = openRecord(await ref.get());
    if (!ownRfp(ctx, current)) throw error(404, "관리할 수 있는 입찰 공고가 없습니다.");
    if (current.status !== "draft") throw error(409, "공고 게시 이후에는 입찰 조건을 변경할 수 없습니다.");
    expectVersion(input.version, current.version);
    uploaded = await uploadFiles(ctx, input.files, `rfps/${ref.id}/briefs`, []);
  }
  try {
    return await ctx.db.runTransaction(async (tx) => {
      const item = openRecord(await tx.get(ref));
      if (!ownRfp(ctx, item)) throw error(404, "관리할 수 있는 입찰 공고가 없습니다.");
      expectVersion(input.version, item.version);
      const now = new Date().toISOString();
      let fields;
      let summary;
      if (action === "update") {
        if (item.status !== "draft") throw error(409, "공고 게시 이후에는 입찰 조건을 변경할 수 없습니다.");
        fields = {...rfpInput(input, item), invited: invited ?? item.invited,
          files: chooseFiles(input, item.files, uploaded), rubricVersion: item.rubricVersion + 1};
        summary = "입찰 초안 수정";
      } else if (action === "publish") {
        if (item.status !== "draft") throw error(409, "초안 상태에서만 게시할 수 있습니다.");
        dateInFuture(item.due);
        if (item.visibility === "invite" && !item.invited?.length) {
          throw error(400, "지명 입찰은 초대 업체를 먼저 지정해 주세요.");
        }
        fields = {status: "open", publishedAt: now};
        summary = "입찰 공고 게시";
      } else if (action === "invite") {
        if (!["draft", "open"].includes(statusOf(item))) throw error(409, "접수가 끝난 입찰입니다.");
        const expanded = [...new Set([...(item.invited ?? []), ...(invited ?? [])])];
        if (expanded.length > 30) throw error(400, "최대 30개 업체를 초대할 수 있습니다.");
        fields = {invited: expanded};
        summary = "운영업체 초대 목록 업데이트";
      } else if (action === "extend") {
        if (item.status !== "open") throw error(409, "접수 상태에서만 마감일을 연장할 수 있습니다.");
        const due = dateInFuture(input.due);
        if (due <= item.due) throw error(400, "기존 마감일보다 늦은 일시를 선택해 주세요.");
        fields = {due};
        summary = "입찰 마감 연장";
      } else if (action === "select") {
        if (statusOf(item) !== "review") throw error(409, "심사 단계에서만 업체를 선정할 수 있습니다.");
        const operatorId = id(input.operatorId, "업체");
        const proposal = await tx.get(proposalRef(ref, operatorId));
        if (proposal.data()?.status !== "submitted") throw error(400, "제출한 운영업체를 선택해 주세요.");
        fields = {status: "closed", selectedOperatorId: operatorId, closedAt: now};
        summary = "우선 협의 업체 선정";
      } else {
        if (!(item.status === "open" && input.status === "review") &&
            !(statusOf(item) === "review" && input.status === "closed")) {
          throw error(409, "현재 상태에서 변경할 수 없는 단계입니다.");
        }
        fields = {status: input.status, ...(input.status === "closed" ? {closedAt: now} : {})};
        summary = input.status === "review" ? "접수 종료, 심사 시작" : "입찰 종료";
      }
      const updates = {...fields, updatedAt: now, version: item.version + 1};
      tx.update(ref, updates);
      history(tx, ref, {type: action, summary, version: updates.version});
      return {rfp: rfpView(ctx, ref.id, {...item, ...updates})};
    });
  } catch (failure) {
    await discardRejectedUploads(ctx, uploaded, failure);
    throw failure;
  }
}

function revisionOpen(rfp, proposal) {
  return rfp.status !== "closed" && proposal?.revisionRequest &&
    Date.parse(proposal.revisionRequest.due) > Date.now();
}

async function submit(ctx, action, input) {
  needRole(ctx, "operator");
  const ref = rfpRef(ctx, input.rfpId);
  const document = proposalRef(ref, ctx.orgId);
  let uploaded = [];
  if (action === "submit") {
    const rfp = openRecord(await ref.get());
    const previous = (await document.get()).data();
    readable(ctx, rfp, previous);
    if (!canSubmitRfp(ctx, rfp) && !revisionOpen(rfp, previous)) throw error(409, "제안 접수가 종료되었습니다.");
    expectVersion(input.version ?? 0, previous?.version ?? 0);
    uploaded = await uploadFiles(ctx, input.files, `rfps/${ref.id}/proposals/${ctx.orgId}`, rfp.requirements ?? []);
  }
  try {
    return await ctx.db.runTransaction(async (tx) => {
      const rfp = openRecord(await tx.get(ref));
      const previous = (await tx.get(document)).data();
      readable(ctx, rfp, previous);
      if (!canSubmitRfp(ctx, rfp) && !revisionOpen(rfp, previous)) throw error(409, "제안 접수가 종료되었습니다.");
      expectVersion(input.version ?? 0, previous?.version ?? 0);
      const proposal = proposalInput(rfp, input);
      const now = new Date().toISOString();
      const version = (previous?.version ?? 0) + 1;
      const common = {rfpId: ref.id, operatorId: ctx.orgId, operatorName: ctx.org.name,
        rfpTitle: rfp.title, version, updatedAt: now};
      let item;
      if (action === "withdraw") {
        if (previous?.status !== "submitted") throw error(409, "철회할 제출본이 없습니다.");
        item = {...previous, ...common, status: "withdrawn", withdrawnAt: now,
          draft: null, assessment: null, aiEvaluation: null, revisionRequest: null};
        history(tx, ref, {type: "withdrawn", operatorId: ctx.orgId, summary: "제안 철회", version});
      } else if (action === "draft") {
        item = {...(previous ?? {}), ...common, status: previous?.status ?? "draft", draft: proposal};
      } else {
        const files = chooseFiles(input, previous?.files, uploaded);
        checkSubmission(rfp, proposal, files);
        const revision = (previous?.revision ?? 0) + 1;
        item = {...common, ...proposal, files, status: "submitted", revision, submittedAt: now};
        tx.create(document.collection("revisions").doc(String(revision)), item);
        if (revision === 1) tx.update(ref, {submittedCount: (rfp.submittedCount ?? 0) + 1});
        history(tx, ref, {type: "submitted", operatorId: ctx.orgId, summary: "제안서 제출", version: revision});
      }
      tx.set(document, item);
      return {proposal: proposalView(ctx, item, false)};
    });
  } catch (failure) {
    await discardRejectedUploads(ctx, uploaded, failure);
    throw failure;
  }
}

async function assessment(ctx, action, input) {
  needRole(ctx, "buyer");
  const ref = rfpRef(ctx, input.rfpId);
  const document = proposalRef(ref, input.operatorId);
  return ctx.db.runTransaction(async (tx) => {
    const rfp = openRecord(await tx.get(ref));
    if (!ownRfp(ctx, rfp)) throw error(404, "관리할 수 있는 입찰 공고가 없습니다.");
    const item = (await tx.get(document)).data();
    if (item?.status !== "submitted" || statusOf(rfp) !== "review") {
      throw error(409, "심사 단계의 제출본에만 적용할 수 있습니다.");
    }
    expectVersion(input.version, item.version);
    const now = new Date().toISOString();
    const updates = {version: item.version + 1, updatedAt: now};
    if (action === "requestRevision") {
      updates.revisionRequest = {
        text: text(input.text, "보완 요청", 2000, true),
        due: dateInFuture(input.due),
        requestedAt: now,
      };
    } else {
      const raw = record(input.scores, "평가 점수");
      let total = 0;
      const scores = Object.fromEntries(rfp.rubric.map(({id, weight}) => {
        const points = Object.hasOwn(raw, id) ? raw[id] : null;
        if (!Number.isFinite(points) || points < 0 || points > weight) {
          throw error(400, "평가 점수는 항목별 배점 범위에서 입력해 주세요.");
        }
        total += points;
        return [id, points];
      }));
      updates.assessment = {scores, total, updatedAt: now, notes: text(input.notes, "평가 메모", 3000),
        reviewerUid: ctx.uid, revision: item.revision, rubricVersion: rfp.rubricVersion};
    }
    tx.update(document, updates);
    history(tx, ref, {type: action, operatorId: item.operatorId,
      buyerOnly: action === "review", summary: action === "review" ? "심사 점수 확정" : "보완 요청 발송",
      version: updates.version});
    return {proposal: proposalView(ctx, {...item, ...updates}, true)};
  });
}

async function conversation(ctx, action, input) {
  const ref = rfpRef(ctx, input.rfpId);
  const question = action === "answer" ?
    ref.collection("questions").doc(id(input.questionId, "질문")) : ref.collection("questions").doc();
  return ctx.db.runTransaction(async (tx) => {
    const rfp = openRecord(await tx.get(ref));
    if (action === "question") {
      needRole(ctx, "operator");
      const ownProposal = (await tx.get(proposalRef(ref, ctx.orgId))).data();
      readable(ctx, rfp, ownProposal);
      if (!canSubmitRfp(ctx, rfp)) throw error(409, "접수 중인 입찰에만 질문할 수 있습니다.");
      const item = {operatorId: ctx.orgId, text: text(input.text, "질문", 3000, true),
        visibility: choice(input.visibility ?? "public", "질문 공개 범위", ["public", "private"]),
        createdAt: new Date().toISOString()};
      tx.create(question, item);
    } else {
      if (!ownRfp(ctx, rfp)) throw error(404, "관리할 수 있는 입찰 공고가 없습니다.");
      if (rfp.status === "closed") throw error(409, "종료한 입찰의 질문에 답변할 수 없습니다.");
      const item = (await tx.get(question)).data();
      if (!item) throw error(404, "질문이 없습니다.");
      const visibility = choice(input.visibility ?? item.visibility, "답변 공개 범위", ["public", "private"]);
      if (item.visibility === "private" && visibility !== "private") {
        throw error(400, "비공개 질문은 공개로 바꿀 수 없습니다.");
      }
      tx.update(question, {answer: text(input.text, "답변", 3000, true), visibility,
        answeredAt: new Date().toISOString()});
    }
    return {id: question.id};
  });
}

async function detail(ctx, input) {
  const ref = rfpRef(ctx, input.rfpId);
  const rfp = openRecord(await ref.get());
  const owner = ownRfp(ctx, rfp);
  let ownProposal;
  if (ctx.role === "operator") ownProposal = (await proposalRef(ref, ctx.orgId).get()).data();
  readable(ctx, rfp, ownProposal);
  const questions = ref.collection("questions");
  const events = ref.collection("history");
  const [publicQuestions, ownQuestions, activity, proposals] = await Promise.all([
    owner ? questions.limit(LIST_LIMIT).get() :
      questions.where("visibility", "==", "public").limit(LIST_LIMIT).get(),
    owner ? null : questions.where("operatorId", "==", ctx.orgId).limit(LIST_LIMIT).get(),
    events.orderBy("at", "desc").limit(LIST_LIMIT).get(),
    owner ? ref.collection("proposals").where("status", "==", "submitted").limit(LIST_LIMIT).get() : null,
  ]);
  const visibleQuestions = [...new Map([...publicQuestions.docs, ...(ownQuestions?.docs ?? [])]
    .map((doc) => [doc.id, docData(doc)])).values()].filter((item) =>
    owner || item.operatorId === ctx.orgId || (item.visibility === "public" && item.answer));
  return {
    rfp: rfpView(ctx, ref.id, rfp),
    proposals: owner ? proposals.docs.map((doc) => proposalView(ctx, doc.data(), true)) :
      ownProposal ? [{...proposalView(ctx, ownProposal, false), selected: rfp.selectedOperatorId === ctx.orgId}] : [],
    questions: visibleQuestions.sort((a, b) => a.createdAt.localeCompare(b.createdAt)).map((item) => ({
      id: item.id, text: item.text, answer: item.answer ?? null, visibility: item.visibility,
      createdAt: item.createdAt, answeredAt: item.answeredAt ?? null, own: item.operatorId === ctx.orgId,
    })),
    history: activity.docs.map(docData).filter((item) =>
      owner || (!item.buyerOnly && (!item.operatorId || item.operatorId === ctx.orgId))).map((item) => ({
      id: item.id, type: item.type, at: item.at, summary: item.summary, version: item.version ?? null,
    })),
  };
}

async function download(ctx, input) {
  const ref = rfpRef(ctx, input.rfpId);
  const item = openRecord(await ref.get());
  const fileId = id(input.fileId, "파일");
  const owner = ownRfp(ctx, item);
  let documents;
  let prefix;
  if (input.operatorId || input.revision != null) {
    const operatorId = id(input.operatorId ?? ctx.orgId, "업체");
    if (!owner && (ctx.role !== "operator" || operatorId !== ctx.orgId)) throw error(404, "파일을 찾을 수 없습니다.");
    const doc = proposalRef(ref, operatorId);
    const latest = (await doc.get()).data();
    if (!latest || (owner && latest.status !== "submitted" && input.revision == null)) {
      throw error(404, "파일을 찾을 수 없습니다.");
    }
    readable(ctx, item, latest);
    if (input.revision != null &&
        (!Number.isSafeInteger(input.revision) || input.revision < 1 || input.revision > latest.revision)) {
      throw error(404, "파일이 포함된 제출본을 찾을 수 없습니다.");
    }
    documents = input.revision == null ? latest.files :
      (await doc.collection("revisions").doc(String(input.revision)).get()).data()?.files;
    prefix = `rfps/${ref.id}/proposals/${operatorId}/`;
  } else {
    const own = ctx.role === "operator" ? (await proposalRef(ref, ctx.orgId).get()).data() : null;
    readable(ctx, item, own);
    documents = item.files;
    prefix = `rfps/${ref.id}/briefs/`;
  }
  const file = (documents ?? []).find((entry) => entry.id === fileId);
  if (!file || file.path !== `${prefix}${file.id}.pdf`) throw error(404, "파일을 찾을 수 없습니다.");
  if (!ctx.bucket) throw error(503, "파일 저장소를 사용할 수 없습니다.");
  const [bytes] = await ctx.bucket.file(file.path).download();
  if (bytes.length > MAX_PDF_BYTES || createHash("sha256").update(bytes).digest("hex") !== file.sha256) {
    throw error(503, "파일을 확인할 수 없습니다.");
  }
  return {name: file.name, base64: bytes.toString("base64")};
}

async function revisionList(ctx, input) {
  const ref = rfpRef(ctx, input.rfpId);
  const rfp = openRecord(await ref.get());
  const owner = ownRfp(ctx, rfp);
  const operatorId = id(input.operatorId ?? ctx.orgId, "업체");
  if (!owner && (ctx.role !== "operator" || ctx.orgId !== operatorId)) throw error(404, "제출본을 찾을 수 없습니다.");
  const document = proposalRef(ref, operatorId);
  const ownProposal = (await document.get()).data();
  readable(ctx, rfp, ownProposal);
  if (!ownProposal) throw error(404, "제출본을 찾을 수 없습니다.");
  const result = await document.collection("revisions").orderBy("revision", "desc").limit(20).get();
  return {revisions: result.docs.map((doc) => proposalView(ctx, doc.data(), owner))};
}

async function report(ctx, input) {
  needRole(ctx, "buyer");
  if (!ctx.workPro) throw error(403, "업무 구독에서 내보낼 수 있습니다.");
  const result = await detail(ctx, input);
  const rows = [
    ["입찰", "운영업체", "제출일", "제안액(원)", "확정 점수", "Gemini 예비 점수", "심사 메모"],
    ...result.proposals.map((item) => [result.rfp.title, item.operatorName, item.submittedAt, item.price,
      item.assessment?.total, item.aiEvaluation?.total, item.assessment?.notes]),
  ];
  return {filename: "RIFIT-입찰비교.csv", csv: "\ufeff" + rows.map((row) => row.map(csvCell).join(",")).join("\r\n")};
}

function orgDoc(ctx) {
  return ctx.db.collection("organizations").doc(ctx.orgId);
}

async function favorite(ctx, input) {
  needRole(ctx, "operator");
  const ref = rfpRef(ctx, input.rfpId);
  const favoriteDoc = orgDoc(ctx).collection("tenderFavorites").doc(ref.id);
  if (input.enabled === false) {
    await favoriteDoc.delete();
    return {enabled: false};
  }
  const item = openRecord(await ref.get());
  const own = (await proposalRef(ref, ctx.orgId).get()).data();
  readable(ctx, item, own);
  await favoriteDoc.set({rfpId: ref.id, createdAt: new Date().toISOString()});
  return {enabled: true};
}

async function saveAlerts(ctx, input) {
  needRole(ctx, "operator");
  const publicEnabled = input.publicEnabled !== false;
  const privateEnabled = input.privateEnabled === true;
  if (privateEnabled && !ctx.workPro) throw error(403, "민간 입찰 알림에는 업무 구독이 필요합니다.");
  const alertSettings = {publicEnabled, privateEnabled, category: text(input.category, "업무 분야", 80)};
  await orgDoc(ctx).collection("bidSettings").doc("alerts").set(alertSettings);
  return {alertSettings};
}

async function snapshot(ctx) {
  const all = ctx.db.collection("rfps");
  if (ctx.role === "buyer") {
    const own = await all.where("buyerId", "==", ctx.orgId).limit(LIST_LIMIT).get();
    return {rfps: own.docs.map((doc) => rfpView(ctx, doc.id, doc.data()))
      .sort((a, b) => b.updatedAt.localeCompare(a.updatedAt))};
  }
  if (ctx.role !== "operator") return {rfps: []};
  const [disclosed, invites, submissions, favorites, settings] = await Promise.all([
    all.where("visibility", "==", "public").where("status", "==", "open").limit(LIST_LIMIT).get(),
    all.where("invited", "array-contains", ctx.orgId).limit(LIST_LIMIT).get(),
    ctx.db.collectionGroup("proposals").where("operatorId", "==", ctx.orgId).limit(LIST_LIMIT).get(),
    orgDoc(ctx).collection("tenderFavorites").limit(LIST_LIMIT).get(),
    orgDoc(ctx).collection("bidSettings").doc("alerts").get(),
  ]);
  const folder = submissions.docs.map((doc) => doc.data());
  const merged = new Map([...disclosed.docs, ...invites.docs].map((doc) => [doc.id, doc]));
  const remaining = [...new Set(folder.map((item) => item.rfpId))].filter((key) => !merged.has(key));
  if (remaining.length) {
    const related = await ctx.db.getAll(...remaining.map((key) => all.doc(key)));
    for (const item of related) if (item.exists) merged.set(item.id, item);
  }
  const ownRfpIds = new Set(folder.map((item) => item.rfpId));
  const rfps = [...merged.values()].filter((doc) =>
    canReadRfp(ctx, doc.data()) || (ownRfpIds.has(doc.id) && doc.data().status !== "draft"))
    .map((doc) => rfpView(ctx, doc.id, doc.data())).sort((a, b) => a.due.localeCompare(b.due));
  const alertSettings = settings.data() ?? {publicEnabled: true, privateEnabled: false, category: ""};
  const bidAlerts = rfps.filter((item) => item.effectiveStatus === "open" &&
    (item.sector === "public" ? alertSettings.publicEnabled : ctx.workPro && alertSettings.privateEnabled) &&
    (!alertSettings.category || item.category.includes(alertSettings.category))).slice(0, 20)
    .map((item) => ({rfpId: item.id, title: item.title, sector: item.sector, due: item.due,
      message: item.sector === "public" ? "공공 입찰 공고" : "민간 입찰 공고"}));
  return {
    rfps,
    bidFolder: folder.map((item) => ({rfpId: item.rfpId, title: item.rfpTitle, status: item.status,
      updatedAt: item.updatedAt, version: item.version, revision: item.revision ?? 0,
      submittedAt: item.submittedAt ?? null})).sort((a, b) => b.updatedAt.localeCompare(a.updatedAt)),
    tenderFavorites: favorites.docs.map((doc) => doc.id),
    bidAlerts,
    bidAlertSettings: {...alertSettings, privateEnabled: ctx.workPro && alertSettings.privateEnabled},
  };
}

async function execute(ctx, action, input) {
  const data = record(input ?? {}, "요청");
  switch (action) {
  case "bids.create": return create(ctx, data);
  case "bids.update":
  case "bids.publish":
  case "bids.invite":
  case "bids.extend":
  case "bids.select":
  case "bids.stage": return buyerChange(ctx, action.slice(5), data);
  case "bids.submit":
  case "bids.draft":
  case "bids.withdraw": return submit(ctx, action.slice(5), data);
  case "bids.review":
  case "bids.requestRevision": return assessment(ctx, action.slice(5), data);
  case "bids.question":
  case "bids.answer": return conversation(ctx, action.slice(5), data);
  case "bids.detail": return detail(ctx, data);
  case "bids.download": return download(ctx, data);
  case "bids.revisions": return revisionList(ctx, data);
  case "bids.lookupOperator": return lookupOperator(ctx, data);
  case "bids.export": return report(ctx, data);
  case "bids.favorite": return favorite(ctx, data);
  case "bids.saveAlerts": return saveAlerts(ctx, data);
  default: throw error(404, "요청한 입찰 기능이 없습니다.");
  }
}

module.exports = {snapshot, execute, canReadRfp, canSubmitRfp, statusOf};
