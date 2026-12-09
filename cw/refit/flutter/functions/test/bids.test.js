"use strict";

const assert = require("node:assert/strict");
const {test} = require("node:test");
const {execute, snapshot} = require("../bids");

function workspace() {
  const stored = new Map();
  const objects = new Map();
  let nextId = 0;

  function document(path) {
    const id = path.split("/").at(-1);
    const value = () => ({
      id, exists: stored.has(path),
      data: () => structuredClone(stored.get(path)),
    });
    return {
      id, path, get: async () => value(),
      set: async (item) => stored.set(path, structuredClone(item)),
      delete: async () => stored.delete(path),
      collection: (name) => collection(`${path}/${name}`),
    };
  }

  function collection(path, group = false, filters = [], max = Infinity, sort = null) {
    const query = (conditions, limit, order) => collection(path, group, conditions, limit, order);
    return {
      doc: (key = `generated-${++nextId}`) => document(`${path}/${key}`),
      where: (...condition) => query([...filters, condition], max, sort),
      limit: (count) => query(filters, count, sort),
      orderBy: (field, direction = "asc") => query(filters, max, [field, direction]),
      get: async () => {
        const matches = [...stored.entries()].filter(([key, item]) => {
          const parts = key.split("/");
          const origin = group ? parts.at(-2) === path : parts.slice(0, -1).join("/") === path;
          return origin && filters.every(([field, op, target]) =>
            op === "array-contains" ? item[field]?.includes(target) : item[field] === target);
        });
        if (sort) matches.sort((a, b) => String(a[1][sort[0]]).localeCompare(String(b[1][sort[0]])) *
          (sort[1] === "desc" ? -1 : 1));
        return {docs: await Promise.all(matches.slice(0, max).map(([key]) => document(key).get()))};
      },
    };
  }

  const db = {
    collection,
    collectionGroup: (name) => collection(name, true),
    getAll: (...refs) => Promise.all(refs.map((ref) => ref.get())),
    runTransaction: async (handler) => {
      const queued = [];
      const tx = {
        get: (ref) => {
          assert.equal(queued.length, 0, "Firestore reads precede transaction writes");
          return ref.get();
        },
        set: (ref, item) => queued.push(() => ref.set(item)),
        create: (ref, item) => {
          assert(!stored.has(ref.path), "an immutable document cannot be overwritten");
          queued.push(() => ref.set(item));
        },
        update: (ref, changes) => queued.push(() =>
          ref.set({...stored.get(ref.path), ...changes})),
      };
      const result = await handler(tx);
      for (const write of queued) await write();
      return result;
    },
  };
  const bucket = {
    file: (path) => ({
      save: async (bytes) => objects.set(path, bytes),
      download: async () => [objects.get(path)],
      delete: async () => objects.delete(path),
    }),
  };
  const context = (orgId, role, workPro = false) => ({
    db, bucket, orgId, role, workPro, uid: `user-${orgId}`, org: {name: orgId},
  });
  for (const name of ["operator", "rival", "private-operator"]) {
    stored.set(`organizations/${name}`, {name, role: "operator", status: "approved"});
  }
  stored.set("organizations/pending", {name: "pending", role: "operator", status: "review"});
  return {context, stored, objects};
}

const future = () => new Date(Date.now() + 86400000).toISOString();

function status(code) {
  return (failure) => failure.status === code;
}

const bid = (overrides = {}) => ({
  title: "조직 업무 운영 입찰",
  description: "제안서와 비용 산출 근거를 제출합니다.",
  category: "고객지원",
  due: future(),
  ...overrides,
});

const pdf = Buffer.from("%PDF-1.5\n1 0 obj\n<<>>\nendobj\n%%EOF\n").toString("base64");

test("private tender lifecycle preserves approved invitations and submission revisions", async () => {
  const {context, objects} = workspace();
  const buyer = context("buyer", "buyer", true);
  const supplier = context("private-operator", "operator");
  const outsider = context("rival", "operator");
  const requirement = {id: "plan", label: "운영계획서", required: true, kind: "pdf"};
  const {id, rfp} = await execute(buyer, "bids.create", bid({
    visibility: "invite", invited: [supplier.orgId], requirements: [requirement],
  }));
  assert.equal(rfp.version, 1);
  assert.equal(rfp.invitedCount, 1);
  assert.equal(rfp.submittedCount, 0);
  assert.deepEqual(rfp.rubric.map(({id}) => id), ["staff", "experience", "cost"]);
  await assert.rejects(execute(supplier, "bids.detail", {rfpId: id}), status(404));
  await execute(buyer, "bids.publish", {rfpId: id, version: 1});
  await assert.rejects(execute(buyer, "bids.update", {rfpId: id, version: 2}), status(409));
  await assert.rejects(execute(outsider, "bids.detail", {rfpId: id}), status(404));
  await assert.rejects(execute(outsider, "bids.submit", {rfpId: id}), status(404));
  await assert.rejects(execute(outsider, "bids.question", {rfpId: id, text: "설명"}), status(404));
  const attachment = {name: "계획.pdf", base64: pdf, requirementId: "plan"};
  const submitted = await execute(supplier, "bids.submit", {rfpId: id, version: 0,
    price: 7000, files: [attachment]});
  assert.equal(submitted.proposal.revision, 1);
  assert.equal(objects.size, 1);
  const fileId = submitted.proposal.files[0].id;
  assert.equal(Object.hasOwn(submitted.proposal.files[0], "path"), false);
  await assert.rejects(execute(outsider, "bids.download", {rfpId: id, operatorId: supplier.orgId, fileId}), status(404));
  assert.equal((await execute(buyer, "bids.download", {rfpId: id, operatorId: supplier.orgId, fileId})).base64, pdf);
  const opened = await execute(buyer, "bids.detail", {rfpId: id});
  assert.equal(opened.rfp.submittedCount, 1);
  assert.equal(opened.proposals.length, 1);

  await execute(buyer, "bids.stage", {rfpId: id, version: 2, status: "review"});
  await assert.rejects(execute(supplier, "bids.submit", {rfpId: id, version: 1}), status(409));
  const requested = await execute(buyer, "bids.requestRevision", {rfpId: id,
    operatorId: supplier.orgId, version: 1, text: "비용을 재검토해 주세요.", due: future()});
  assert.equal(requested.proposal.revisionRequest.text, "비용을 재검토해 주세요.");
  const revised = await execute(supplier, "bids.submit", {rfpId: id, version: 2, price: 6000});
  assert.equal(revised.proposal.revision, 2);
  assert.equal(revised.proposal.files[0].id, fileId);
  const versions = await execute(supplier, "bids.revisions", {rfpId: id});
  assert.deepEqual(versions.revisions.map(({price}) => price), [6000, 7000]);
  assert.equal((await snapshot(buyer)).rfps[0].submittedCount, 1);
  await execute(buyer, "bids.review", {rfpId: id, operatorId: supplier.orgId, version: 3,
    scores: {staff: 35, experience: 30, cost: 20}, notes: "=1+1"});
  assert.match((await execute(buyer, "bids.export", {rfpId: id})).csv, /"'=1\+1"/);
  await execute(buyer, "bids.select", {rfpId: id, operatorId: supplier.orgId, version: 3});
  const closed = await execute(supplier, "bids.detail", {rfpId: id});
  assert.equal(closed.rfp.status, "closed");
  assert.equal(closed.proposals[0].selected, true);
  assert.equal(Object.hasOwn(closed.proposals[0], "assessment"), false);
});

test("public workspace preserves operator privacy across drafts, questions and watchlists", async () => {
  const {context, stored} = workspace();
  const buyer = context("buyer", "buyer");
  const first = context("operator", "operator");
  const second = context("rival", "operator");
  const {id} = await execute(buyer, "bids.create", bid({sector: "public", invited: [first.orgId]}));
  await execute(buyer, "bids.publish", {rfpId: id, version: 1});
  await execute(first, "bids.favorite", {rfpId: id, enabled: true});
  await execute(first, "bids.draft", {rfpId: id, price: 9000});
  const message = await execute(first, "bids.question", {rfpId: id, text: "현장 방문이 가능한가요?"});
  const confidential = await execute(first, "bids.question", {rfpId: id, text: "비공개 질문", visibility: "private"});
  await assert.rejects(execute(buyer, "bids.answer", {rfpId: id, questionId: confidential.id,
    text: "안내", visibility: "public"}), status(400));
  let detail = await execute(second, "bids.detail", {rfpId: id});
  assert.deepEqual(detail.proposals, []);
  assert.deepEqual(detail.rfp.invited, []);
  assert.deepEqual(detail.questions, []);
  await execute(buyer, "bids.answer", {rfpId: id, questionId: message.id, text: "방문 가능합니다."});
  detail = await execute(second, "bids.detail", {rfpId: id});
  assert.deepEqual(detail.questions.map(({answer}) => answer), ["방문 가능합니다."]);
  assert.equal(Object.hasOwn(detail.questions[0], "operatorId"), false);
  assert.deepEqual((await execute(buyer, "bids.detail", {rfpId: id})).proposals, []);
  const listed = await snapshot(first);
  assert.deepEqual(listed.tenderFavorites, [id]);
  assert.equal(listed.bidFolder[0].status, "draft");
  assert.equal(listed.bidAlerts[0].sector, "public");
  await assert.rejects(execute(first, "bids.saveAlerts", {privateEnabled: true}), status(403));
  await assert.rejects(execute(buyer, "bids.export", {rfpId: id}), status(403));
  stored.get(`rfps/${id}`).due = new Date(Date.now() - 100).toISOString();
  await assert.rejects(execute(first, "bids.submit", {rfpId: id, version: 1}), status(409));
  assert.equal((await execute(buyer, "bids.detail", {rfpId: id})).rfp.effectiveStatus, "review");
});

test("invalid access, stale versions, malformed files and missing evidence leave no partial writes", async () => {
  const {context, objects} = workspace();
  const buyer = context("buyer", "buyer");
  const supplier = context("operator", "operator");
  const foreignBuyer = context("foreign", "buyer");
  const requirement = {id: "req", label: "증빙 제출", required: true, kind: "pdf"};
  await assert.rejects(execute(buyer, "bids.create", bid({due: "2099-02-31T15:00:00Z"})), status(400));
  await assert.rejects(execute(buyer, "bids.create", bid({invited: ["pending"]})), status(400));
  const {id} = await execute(buyer, "bids.create", bid({requirements: [requirement]}));
  await execute(buyer, "bids.publish", {rfpId: id, version: 1});
  await assert.rejects(execute(buyer, "bids.stage", {rfpId: id, version: 1, status: "review"}), status(409));
  await assert.rejects(execute(foreignBuyer, "bids.detail", {rfpId: id}), status(404));
  await assert.rejects(execute(supplier, "bids.submit", {rfpId: id,
    files: [{name: "bad.pdf", base64: Buffer.from("not PDF").toString("base64"), requirementId: "req"}]}), status(400));
  await assert.rejects(execute(supplier, "bids.submit", {rfpId: id,
    files: [{name: "evidence.pdf", base64: pdf}]}), status(400));
  assert.equal(objects.size, 0);
  assert.equal((await snapshot(buyer)).rfps[0].submittedCount, 0);
  assert.equal((await snapshot(supplier)).bidFolder.length, 0);
});

test("AI detail and report are limited to the owning subscribed buyer", async () => {
  const {context, stored} = workspace();
  const buyer = context("buyer", "buyer", true);
  const subscriber = context("other-buyer", "buyer", true);
  const supplier = context("operator", "operator", true);
  const {id} = await execute(buyer, "bids.create", bid());
  await execute(buyer, "bids.publish", {rfpId: id, version: 1});
  await execute(supplier, "bids.submit", {rfpId: id, price: 3000});
  stored.get(`rfps/${id}/proposals/operator`).aiEvaluation = {total: 90, summary: "근거 있는 평가"};
  assert.equal((await execute(buyer, "bids.detail", {rfpId: id})).proposals[0].aiEvaluation.total, 90);
  await assert.rejects(execute(subscriber, "bids.export", {rfpId: id}), status(404));
  const result = await execute(supplier, "bids.detail", {rfpId: id});
  assert.equal(Object.hasOwn(result.proposals[0], "aiEvaluation"), false);
  buyer.workPro = false;
  assert.equal(Object.hasOwn((await execute(buyer, "bids.detail", {rfpId: id})).proposals[0], "aiEvaluation"), false);
});
