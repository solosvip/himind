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

  // —— 撤销：每次改动记下怎么改回去。⌘Z 撤最近一步；提示条上的「撤销」撤的是它说的那一步（undoer 在改完时抓住这一步），
  //    两条路走的是同一份记录：撤过的就从记录里拿掉，不会一个撤了、另一个又撤一遍
  const undoStack = [];
  // 说是哪条（提示条、撤销记录用）：一条就是标题（没有标题用正文第一句）的前 12 个字，加书名号；几条就是「 N 条」（前面带空格，接在「已把」「标星」后面）
  const nameOf = ids => { if (ids.length > 1) return ` ${ids.length} 条`; const it = item(ids[0]) || {}, s = (it.title || (it.text || '').split('\n')[0]).trim(); return `「${s.length > 12 ? s.slice(0, 12) + '…' : s}」`; };
  const remember = (label, ids, field) => { const before = ids.map(id => [id, JSON.parse(JSON.stringify(item(id)[field]))]); undoStack.push({ label: label + nameOf(ids), ids, undo: () => { before.forEach(([id, v]) => { if (item(id)) item(id)[field] = v; }); changed(ids.map(i => i), true); if (field === 'cats') emit('cats'); } }); };
  // 撤销完要接着做的事（比如把撤回来的那条重新打开）在取提示条撤销时挂上：⌘Z 撤这一步也会做
  function undo(u) { const i = u ? undoStack.lastIndexOf(u) : undoStack.length - 1; if (i < 0) return null; const [e] = undoStack.splice(i, 1); e.undo(); if (e.after) e.after(); return e; }
  const undoer = after => { const u = undoStack[undoStack.length - 1]; if (u && after) u.after = after; return () => undo(u); };
  // 几步算一步：比如「新建分类并放进去」，⌘Z 一下、提示条撤销一下都是连分类一起拿掉
  function batch(label, fn) { const n = undoStack.length, r = fn(), parts = undoStack.splice(n); if (parts.length) undoStack.push({ label, ids: parts.flatMap(p => p.ids || []), undo: () => parts.reverse().forEach(p => p.undo()) }); return r; }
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
  function addCat(name) {
    const c = { id: 'c' + Date.now().toString(36), name }; C.categories.push(c);
    undoStack.push({ label: `新建分类「${name}」`, undo: () => { const i = C.categories.indexOf(c); if (i >= 0) C.categories.splice(i, 1); emit('cats'); } });
    emit('cats'); return c;
  }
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
  // 删除分类：里面的收藏不删，只是不再在这个分类里；撤销时分类回到原来的位置，原来在里面的回到里面
  function deleteCat(cid) {
    const at = C.categories.findIndex(c => c.id === cid), [c] = C.categories.splice(at, 1), had = C.items.filter(i => i.cats.includes(cid)).map(i => i.id);
    C.items.forEach(i => { i.cats = i.cats.filter(x => x !== cid); });
    undoStack.push({ label: `删除分类「${c.name}」`, undo: () => { C.categories.splice(at, 0, c); had.forEach(id => { const it = item(id); if (it && !it.cats.includes(cid)) it.cats.push(cid); }); emit('cats'); emit('items', had); } });
    emit('cats'); emit('items', []);
  }
  // 进知识库：条目放进知识库，收藏记下进了哪条，勾选的相关条目两边互相写上。能撤销：条目拿掉，收藏回到没入库（原来入库不进撤销记录，⌘Z 会跳过它去撤更早的一步）
  function addEntry(e, id) {
    const linked = e.related.map(entry).filter(r => r && !r.related.includes(e.id));
    K.entries.unshift(e); linked.forEach(r => r.related.push(e.id)); item(id).kb = e.id;   // 放最前面：同一天入库的，刚入的排在最上面
    undoStack.push({ label: '进知识库' + nameOf([id]), ids: [id], undo: () => { K.entries.splice(K.entries.indexOf(e), 1); linked.forEach(r => r.related.splice(r.related.indexOf(e.id), 1)); if (item(id)) item(id).kb = null; changed([id]); emit('kb'); } });
    changed([id]); emit('kb');
  }
  function pinAuthor(src, key, v) { const a = AUTH[src] && AUTH[src][key]; if (!a) return; a.pinned = v; authorCache = {}; emit('authors'); }
  function deleteReplies(id, rids) { const it = item(id); it.replies = it.replies.filter(r => { if (rids.includes(r.id)) { C.deleted.push(id + '/' + r.id); return false; } return true; }); emit('items', [id]); }
  // 彻底删除（只在废纸篓里有）：从资料里拿掉，撤销不了；以前那些改动的撤销记录里碰到它就跳过。知识库条目留着，只是回不到原文了
  function purge(ids) { const gone = new Set(ids); for (let i = C.items.length - 1; i >= 0; i--) if (gone.has(C.items[i].id)) C.items.splice(i, 1); ids.forEach(id => byId.delete(id)); sorted = {}; changed(ids, true); }
  function addItems(list) { list.forEach(it => { C.items.push(it); byId.set(it.id, it); }); sorted = {}; authorCache = {}; emit('arrive', list.map(i => i.id)); }
  function copyPath(ids) {
    const text = ids.map(id => item(id).path).join('\n');
    navigator.clipboard && navigator.clipboard.writeText(text).catch(() => {});
    return text;
  }

  // —— 选中：单选、⌘ 点选加减、⇧ 连选；cursor 是键盘移动的位置
  const sel = { ids: new Set(), anchor: null, cursor: null, base: null };
  function select(id, mode = 'single', order = []) {
    // ⇧ 点是从上一次点的那条（anchor）连到这一条，加在 base 上——base 是那时已经选着的（⌘ 点过的不丢，和访达一样）
    if (mode === 'toggle') { sel.ids.has(id) ? sel.ids.delete(id) : sel.ids.add(id); sel.anchor = id; sel.base = new Set(sel.ids); }
    else if (mode === 'range' && sel.anchor && order.length) {
      const a = order.indexOf(sel.anchor), b = order.indexOf(id);
      if (a < 0 || b < 0) { sel.ids = new Set([id]); sel.anchor = id; sel.base = new Set(sel.ids); }
      else { const [lo, hi] = a < b ? [a, b] : [b, a]; sel.ids = new Set([...(sel.base || []), ...order.slice(lo, hi + 1)]); }
    } else { sel.ids = new Set(id ? [id] : []); sel.anchor = id; sel.base = new Set(sel.ids); }
    sel.cursor = id;
    emit('sel');
  }
  // 重新抓取失败的那几条（原型里是假的：先算在整理，1.6 秒后算成功）
  function retry(ids, done) { ids.forEach(id => { item(id).proc = 'running'; }); changed(ids); setTimeout(() => { ids.forEach(id => { item(id).proc = 'done'; }); changed(ids); if (done) done(); }, 1600); }
  const clearSel = () => { sel.ids.clear(); sel.anchor = null; sel.cursor = null; sel.base = null; emit('sel'); };
  const selected = () => [...sel.ids];

  window.S = { C, K, SOURCES, SRC, source, collected, on, emit, item, entry, bySource, fileNamed, authorInfo, authorsOf, query, matches, catCount, trashCount, unreadCount, liveCount,
    undo, undoer, batch, nameOf, addEntry, setRead, toggleStar, setTrash, purge, setCat, addCat, renameCat, deleteCat, moveCat, moveDir, moveEntries, pinAuthor, deleteReplies, addItems, copyPath, retry,
    sel, select, clearSel, selected };
})();
