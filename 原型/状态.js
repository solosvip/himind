/* PROTOTYPE — 状态：数据查询、改动（都能 ⌘Z 撤销）、选中、事件。
   一条内容的状态拆成互不干扰的几件事：read 读过、starred 标星、trashed 在废纸篓、kb 进了知识库的哪一条、cats 放在哪些分类、proc 处理进度 */
(function () {
  const C = window.HMC, K = window.HMK;
  const byId = new Map(C.items.map(i => [i.id, i]));
  K.entries.forEach(e => { if (e.source) { const it = byId.get(e.source.item); if (it) it.kb = e.id; } });

  const subs = {};
  const on = (topic, fn) => { (subs[topic] = subs[topic] || []).push(fn); return () => { subs[topic] = subs[topic].filter(f => f !== fn); }; };
  const emit = (topic, data) => (subs[topic] || []).slice().forEach(f => f(data));

  // 来源都在 来源.js 那一份名单里：SRC 名字 → 编号，AUTH 编号 → 作者表；source() 用名字或编号都能查到那一行
  const SOURCES = window.SOURCES;
  const SRC = Object.fromEntries(SOURCES.map(s => [s.n, s.id]));
  const AUTH = Object.fromEntries(SOURCES.filter(s => s.authors).map(s => [s.id, s.authors]));
  const source = x => SOURCES.find(s => s.id === x || s.n === x) || null;
  const item = id => byId.get(id);
  const entry = id => K.entries.find(e => e.id === id);
  let sorted = {};
  const bySource = src => sorted[src] || (sorted[src] = C.items.filter(i => i.source === src).sort((a, b) => b.saved.localeCompare(a.saved)));
  // 按文件名找收过的文件（MD 里的双链用）：不管大小写、带不带 .md、前面带不带文件夹；在废纸篓里的也认得出来，没删的优先
  const fileNamed = name => { const k = name.split('/').pop().trim().toLowerCase(), hits = C.items.filter(it => it.source === 'file' && (it.title.toLowerCase() === k || it.file.toLowerCase() === k)); return hits.find(it => !it.trashed) || hits[0] || null; };

  function authorInfo(it) {
    const s = source(it.source);
    if (!s.authorTitle) return { key: null, name: it.ext || s.word, ic: s.ic };   // 自己拖进来的视频、文件没有作者：头像的位置放图标，名字写文件类型（PDF、MOV）
    const m = AUTH[it.source];
    if (m && m[it.author]) return { key: it.author, ...m[it.author] };
    return { key: it.author, name: it.site || it.author, tone: 3 };
  }
  let authorCache = {};
  function authorsOf(src) {
    if (authorCache[src]) return authorCache[src];
    if (!(source(src) || {}).authorTitle) return (authorCache[src] = []);   // 自己拖进来的视频、文件没有作者
    const map = new Map();
    bySource(src).forEach(it => {
      if (it.trashed) return;
      const k = it.author;
      let r = map.get(k);
      if (!r) { r = { ...authorInfo(it), count: 0, last: it.saved }; map.set(k, r); }
      r.count++; if (it.saved > r.last) r.last = it.saved;
    });
    return (authorCache[src] = [...map.values()]);
  }

  // 列表查询：scope = 全部 / 分类 / 作者 / 废纸篓；filter = 全部 / 未读 / 星标 / 已入库；
  // 搜索的条件可以叠：q 关键词、cat 分类、author 作者、since / until 收藏时间（'2026-10-13' 这样的日子，含头不含尾）
  const lower = s => (s || '').toLowerCase();
  function matches(it, q) {
    const a = authorInfo(it);
    return lower(it.text || '').includes(q) || lower(it.title).includes(q) || lower(it.summary).includes(q) || lower(a.name).includes(q) || lower(a.handle).includes(q);
  }
  function query(src, { scope = 'all', id = null, filter = '全部', q = '', cat = null, author = null, since = null, until = null } = {}) {
    let list = bySource(src);
    list = scope === 'trash' ? list.filter(i => i.trashed) : list.filter(i => !i.trashed);
    if (scope === 'cat') list = list.filter(i => i.cats.includes(id));
    if (scope === 'author') list = list.filter(i => i.author === id);
    if (cat) list = list.filter(i => i.cats.includes(cat));
    if (author) list = list.filter(i => i.author === author);
    if (since) list = list.filter(i => i.saved >= since);
    if (until) list = list.filter(i => i.saved < until);
    const k = lower(q).trim();
    if (k) list = list.filter(i => matches(i, k));
    if (filter === '未读') list = list.filter(i => !i.read);
    if (filter === '星标') list = list.filter(i => i.starred);
    if (filter === '已入库') list = list.filter(i => i.kb);
    return list;
  }
  const catCount = (src, cid) => bySource(src).filter(i => !i.trashed && i.cats.includes(cid)).length;
  const trashCount = src => bySource(src).filter(i => i.trashed).length;
  const unreadCount = src => bySource(src).filter(i => !i.trashed && !i.read).length;
  const liveCount = src => bySource(src).filter(i => !i.trashed).length;
  const collected = src => bySource(src).length > 0;   // 收过东西没有（在废纸篓里的也算）：侧栏只列收过的来源

  // —— 撤销：每次改动记下怎么改回去
  const undoStack = [];
  const remember = (label, ids, field) => { const before = ids.map(id => [id, JSON.parse(JSON.stringify(item(id)[field]))]); undoStack.push({ label, undo: () => { before.forEach(([id, v]) => { item(id)[field] = v; }); changed(ids.map(i => i), true); if (field === 'cats') emit('cats'); } }); };
  function undo() { const u = undoStack.pop(); if (!u) return null; u.undo(); return u.label; }
  const changed = (ids, structural) => { if (structural) { authorCache = {}; } emit('items', ids); };

  // —— 改动（都接受多条）
  function setRead(ids, v, quiet) { const t = ids.filter(id => item(id).read !== v); if (!t.length) return; if (!quiet) remember(v ? '标为已读' : '标为未读', t, 'read'); t.forEach(id => { item(id).read = v; }); changed(t); }
  function toggleStar(ids) { const v = !ids.every(id => item(id).starred); remember(v ? '标星' : '取消标星', ids, 'starred'); ids.forEach(id => { item(id).starred = v; }); changed(ids); return v; }
  function setTrash(ids, v) { remember(v ? '移到废纸篓' : '从废纸篓放回', ids, 'trashed'); ids.forEach(id => { item(id).trashed = v; }); changed(ids, true); }
  function setCat(ids, cid, v) {
    if (v == null) v = !ids.every(id => item(id).cats.includes(cid));
    remember(v ? '放进分类' : '移出分类', ids, 'cats');
    ids.forEach(id => { const it = item(id); it.cats = v ? [...new Set([...it.cats, cid])] : it.cats.filter(c => c !== cid); });
    changed(ids); emit('cats');
    return v;
  }
  function addCat(name) { const c = { id: 'c' + Date.now().toString(36), name }; C.categories.push(c); emit('cats'); return c; }
  function renameCat(cid, name) { C.categories.find(c => c.id === cid).name = name; emit('cats'); }
  // 拖动排序：收藏的分类各来源共用一个顺序，知识库的分类单独一个顺序
  const reorder = (arr, from, to) => { const [x] = arr.splice(from, 1); arr.splice(to, 0, x); };
  function moveCat(from, to) { reorder(C.categories, from, to); emit('cats'); }
  function moveDir(from, to) { reorder(K.dirs, from, to); emit('kb'); }
  // 知识库条目挪到另一个分类：一个条目只在一个分类里，所以是「挪过去」，不是「加上」（收藏的分类是加上）
  function moveEntries(ids, dir) {
    const before = ids.map(id => [id, entry(id).dir]);
    undoStack.push({ label: `挪到「${dir}」`, undo: () => { before.forEach(([id, d]) => { entry(id).dir = d; }); emit('kb'); } });
    ids.forEach(id => { entry(id).dir = dir; }); emit('kb');
  }
  function deleteCat(cid) { C.categories.splice(C.categories.findIndex(c => c.id === cid), 1); C.items.forEach(i => { i.cats = i.cats.filter(c => c !== cid); }); emit('cats'); emit('items', []); }
  function pinAuthor(src, key, v) { const a = AUTH[src] && AUTH[src][key]; if (!a) return; a.pinned = v; authorCache = {}; emit('authors'); }
  function deleteReplies(id, rids) { const it = item(id); it.replies = it.replies.filter(r => { if (rids.includes(r.id)) { C.deleted.push(id + '/' + r.id); return false; } return true; }); emit('items', [id]); }
  function addItems(list) { list.forEach(it => { C.items.push(it); byId.set(it.id, it); }); sorted = {}; authorCache = {}; emit('arrive', list.map(i => i.id)); }
  function copyPath(ids) {
    const text = ids.map(id => item(id).path).join('\n');
    navigator.clipboard && navigator.clipboard.writeText(text).catch(() => {});
    return text;
  }

  // —— 选中：单选、⌘ 点选加减、⇧ 连选；cursor 是键盘移动的位置
  const sel = { ids: new Set(), anchor: null, cursor: null };
  function select(id, mode = 'single', order = []) {
    if (mode === 'toggle') { sel.ids.has(id) ? sel.ids.delete(id) : sel.ids.add(id); sel.anchor = id; }
    else if (mode === 'range' && sel.anchor && order.length) {
      const a = order.indexOf(sel.anchor), b = order.indexOf(id);
      if (a < 0 || b < 0) { sel.ids = new Set([id]); sel.anchor = id; }
      else { const [lo, hi] = a < b ? [a, b] : [b, a]; sel.ids = new Set(order.slice(lo, hi + 1)); }
    } else { sel.ids = new Set(id ? [id] : []); sel.anchor = id; }
    sel.cursor = id;
    emit('sel');
  }
  const clearSel = () => { sel.ids.clear(); sel.anchor = null; sel.cursor = null; emit('sel'); };
  const selected = () => [...sel.ids];

  window.S = { C, K, SOURCES, SRC, source, collected, on, emit, item, entry, bySource, fileNamed, authorInfo, authorsOf, query, matches, catCount, trashCount, unreadCount, liveCount,
    undo, setRead, toggleStar, setTrash, setCat, addCat, renameCat, deleteCat, moveCat, moveDir, moveEntries, pinAuthor, deleteReplies, addItems, copyPath,
    sel, select, clearSel, selected };
})();
