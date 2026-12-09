'use strict';

const {createHash} = require('node:crypto');
const PAGE_SIZE = 15;

function fail(status, message) {
  throw Object.assign(new Error(message), {status});
}

function field(value, name, max) {
  if (typeof value !== 'string' || !value.trim() || value.trim().length > max) {
    fail(400, `${name}은 1~${max}자로 입력해 주세요.`);
  }
  return value.trim();
}

function id(value) {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    fail(400, '게시물 식별자가 올바르지 않습니다.');
  }
  return value;
}

async function page(collection, cursor) {
  let query = collection;
  if (cursor) {
    const previous = await collection.doc(id(cursor)).get();
    if (!previous.exists) fail(400, '목록을 다시 불러와 주세요.');
    query = query.where('orderKey', '<', previous.get('orderKey'));
  }
  const result = await query.orderBy('orderKey', 'desc').limit(PAGE_SIZE + 1).get();
  const entries = result.docs.slice(0, PAGE_SIZE);
  return {
    items: entries.map(doc => {
      const {orderKey, ...details} = doc.data();
      return {id: doc.id, ...details};
    }),
    nextCursor: result.size > PAGE_SIZE ? entries.at(-1).id : null,
  };
}

function recordRef(collection, ctx, requestId) {
  const key = createHash('sha256').update(JSON.stringify([ctx.orgId, ctx.uid, id(requestId)])).digest('hex');
  return collection.doc(key);
}

async function writeOnce(ctx, ref, fields, post) {
  return ctx.db.runTransaction(async transaction => {
    const previous = await transaction.get(ref);
    if (previous.exists) {
      for (const key of ['title', 'body']) {
        if (previous.get(key) !== fields[key]) fail(409, '이미 등록된 요청입니다. 내용을 확인해 주세요.');
      }
      return {id: previous.id};
    }
    if (post) {
      const parent = await transaction.get(post);
      if (!parent.exists) fail(404, '게시글을 찾을 수 없습니다.');
      transaction.update(post, {replyCount: (parent.get('replyCount') || 0) + 1});
    }
    const createdAt = new Date().toISOString();
    transaction.create(ref, {...fields, createdAt, orderKey: createdAt + '/' + ref.id});
    return {id: ref.id};
  });
}

async function execute(ctx, action, input = {}) {
  if (!ctx.orgId || !ctx.uid || !['buyer', 'operator'].includes(ctx.role)) {
    fail(403, '승인된 기업 계정으로 이용해 주세요.');
  }
  if (!input || typeof input !== 'object' || Array.isArray(input)) fail(400, '요청 형식을 확인해 주세요.');
  const posts = ctx.db.collection('communityBoards').doc(ctx.role).collection('posts');
  const tickets = ctx.db.collection('organizations').doc(ctx.orgId).collection('supportTickets');
  switch (action) {
  case 'resources.listPosts':
    return page(posts, input.after);
  case 'resources.createPost':
    return writeOnce(ctx, recordRef(posts, ctx, input.requestId), {
      title: field(input.title, '제목', 80), body: field(input.body, '내용', 1000),
      author: ctx.org.name, replyCount: 0,
    });
  case 'resources.listReplies': {
    const post = posts.doc(id(input.postId));
    if (!(await post.get()).exists) fail(404, '게시글을 찾을 수 없습니다.');
    return page(post.collection('replies'), input.after);
  }
  case 'resources.reply': {
    const post = posts.doc(id(input.postId));
    return writeOnce(ctx, recordRef(post.collection('replies'), ctx, input.requestId), {
      author: ctx.org.name, body: field(input.body, '댓글', 350),
    }, post);
  }
  case 'resources.myTickets':
    return page(tickets, input.after);
  case 'resources.createTicket':
    return writeOnce(ctx, recordRef(tickets, ctx, input.requestId), {
      body: field(input.body, '문의 내용', 600), status: 'received',
    });
  default:
    fail(404, '요청한 자료실 기능을 찾을 수 없습니다.');
  }
}

module.exports = {execute};
