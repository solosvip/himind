/* PROTOTYPE — MD 排成阅读页（文件.js 用），照 Obsidian 的写法排：
   开头 --- 包起来的属性区不显示；第一行是 # 标题的，标题放到文件头上；文档里最大的一级标题算「一节」（目录第一级），下一级是节里的小标题（第二级），再小的不进目录；
   段落里换一行就是换一行（和 Obsidian 默认一样）；加粗、斜体、删除线、==高亮==、行内代码；[文字](网址) 和直接写的网址点了用浏览器打开，(#某一节) 和 [[#某一节]] 滑到那一节；
   [[双链]] 按文件名找收过的笔记，点了打开那篇，没收过的灰一些；表格（第二行定对齐）、待办（缩进是下一层）、分隔线、代码块（带复制）；
   网上的图直接显示（加载不出来时说一声），笔记文件夹里的图（![[图.png]]、相对路径）写「找不到图片」——拖进来的只有这一个文件；> [!类型] 是提示框，按类型配颜色和图标；%% 注释 %% 不显示。
   还没排的：脚注、数学公式、插件的写法（Dataview 这些）照原样显示，能折叠的提示框一律展开 */
(function () {
  const { h, go, toast } = window.HM;
  const IMG = /\.(png|jpe?g|gif|webp|svg|bmp|avif|heic)$/i;
  const decode = s => { try { return decodeURIComponent(s); } catch (e) { return s; } };
  // 「#某一节」怎么对上小标题：不管大小写和标点，空格当连字符（Obsidian 写原样的标题，别的编辑器写 my-heading 这样的）
  const slug = s => s.trim().toLowerCase().replace(/[^\p{L}\p{N}\s-]/gu, '').replace(/\s+/g, '-');
  let doc = null;   // 正在排的这一篇：heads 是它所有的标题 [{ t, id }]，正文里「#某一节」的链接点了到这里找

  // —— 一行里的写法：每条是 [这种写法长什么样, 排成什么, 只要字的时候（摘要、目录）是什么]；从左往右认，排在前面的先认
  const RULES = [
    [/\\([!-\/:-@\[-`{-~])/y, m => m[1], m => m[1]],   // \* 这样转义的照原样显示
    [/%%[\s\S]*?%%/y, () => null, () => ''],            // Obsidian 的注释不显示
    [/`([^`]+)`/y, m => h('code', {}, m[1]), m => m[1]],
    [/<br\s*\/?>/yi, () => h('br'), () => ' '],
    [/!\[\[([^\[\]]+)\]\]/y, m => embed(m[1]), () => ''],
    [/!\[((?:[^\[\]]|\[[^\[\]]*\])*)\]\(\s*(<[^>]*>|(?:[^()\s]|\([^()\s]*\))*)(?:\s+"[^"]*")?\s*\)/y, m => image(m[1], m[2]), () => ''],
    [/\[\[([^\[\]]+)\]\]/y, m => wiki(m[1]), m => wikiParts(m[1]).label],
    [/\[((?:[^\[\]]|\[[^\[\]]*\])+)\]\(\s*(<[^>]*>|(?:[^()\s]|\([^()\s]*\))*)(?:\s+"[^"]*")?\s*\)/y, m => link(m[2], inline(m[1])), m => plain(m[1])],
    [/<((?:https?|mailto):[^>\s]+)>/y, m => link(m[1], m[1]), m => m[1]],
    // 直接写的网址：到空格、括号、中日韩文字、全角标点为止，末尾的句号逗号不算
    [/https?:\/\/[^\s<>()\[\]{}"'`\u2E80-\u9FFF\uAC00-\uD7AF\uFF00-\uFFEF]*[^\s<>()\[\]{}"'`\u2E80-\u9FFF\uAC00-\uD7AF\uFF00-\uFFEF.,:;!?*_~]/y, m => link(m[0], m[0]), m => m[0]],
    [/\*\*\*(?=[^\s*])([\s\S]*?[^\s*])\*\*\*(?!\*)/y, m => h('b', {}, h('i', {}, inline(m[1]))), m => plain(m[1])],
    [/\*\*(?=[^\s*])([\s\S]*?[^\s*])\*\*(?!\*)/y, m => h('b', {}, inline(m[1])), m => plain(m[1])],
    [/__(?=[^\s_])([\s\S]*?[^\s_])__(?![\p{L}\p{N}_])/yu, m => h('b', {}, inline(m[1])), m => plain(m[1])],
    [/~~(?=[^\s~])([\s\S]*?[^\s~])~~(?!~)/y, m => h('s', {}, inline(m[1])), m => plain(m[1])],
    [/==(?=[^\s=])([\s\S]*?[^\s=])==(?!=)/y, m => h('mark', {}, inline(m[1])), m => plain(m[1])],
    [/\*(?=[^\s*])([\s\S]*?[^\s*])\*(?!\*)/y, m => h('i', {}, inline(m[1])), m => plain(m[1])],
    [/_(?=[^\s_])([\s\S]*?[^\s_])_(?![\p{L}\p{N}_])/yu, m => h('i', {}, inline(m[1])), m => plain(m[1])],
  ];
  const STARTS = '\\%`<![h*_~=';
  function scan(s, text) {
    s = s.replace(/\s\^[\w-]+\s*$/, '');   // 行尾的 ^块编号（Obsidian 引用一段话用的）不显示
    const out = []; let buf = '';
    for (let i = 0; i < s.length;) {
      let m = null, make = null;
      if (STARTS.includes(s[i]) && !(s[i] === '_' && /[\p{L}\p{N}]/u.test(s[i - 1] || ''))) {   // 词中间的 _（file_name 这样的）不算斜体
        for (const r of RULES) { r[0].lastIndex = i; if ((m = r[0].exec(s))) { make = r[text ? 2 : 1]; break; } }
      }
      if (!m) { buf += s[i++]; continue; }
      if (buf) { out.push(buf); buf = ''; }
      const v = make(m); if (v != null && v !== '') out.push(v);
      i += m[0].length;
    }
    if (buf) out.push(buf);
    return out;
  }
  const inline = s => scan(s, false), plain = s => scan(s, true).join('');

  // —— 链接：网址用浏览器打开（原型里弹提示），#某一节 滑过去，别的笔记按文件名找
  const a = (cls, kids, open, url) => h('a', { class: cls, href: url || '#', title: url || null, onclick: e => { e.preventDefault(); open(); } }, kids);
  function link(href, kids) {
    href = href.replace(/^<|>$/g, '').trim();
    if (!href) return kids;
    if (href.startsWith('#')) { const d = doc; return a('md-link', kids, () => jumpIn(d, decode(href.slice(1)))); }
    if (/^[a-z][\w+.-]*:/i.test(href)) return a('md-link', kids, () => openUrl(href), href);
    return note(decode(href.split(/[?#]/)[0]).replace(/\.md$/i, ''), kids);   // 写成相对路径的，指的是笔记文件夹里别的笔记
  }
  function openUrl(url) {
    let host = ''; try { if (/^https?:/i.test(url)) host = new URL(url).host; } catch (e) { /* 写坏了的网址：照原样说 */ }
    toast(host ? `会用浏览器打开 ${host}` : `会用系统打开 ${url}`, { ic: 'external' });
  }
  function jumpIn(d, name) {
    const k = slug(name.split('#').pop()), x = d.heads.find(x => slug(x.t) === k);   // [[#一节#节里的小标题]] 指的是最后那一级
    if (x) HM.toc.jump(x.id); else toast(`这篇里没有「${name}」这一节`, { ic: 'toc' });
  }
  // [[笔记名#某一节|显示成]]：有别名显示别名；没有时写「笔记名 > 某一节」（和 Obsidian 一样）；只写 #某一节 的是这一篇里的一节
  function wikiParts(raw) {
    const [target, ...alias] = raw.split('|'), [name, ...sec] = target.split('#');
    const n = name.trim(), s = sec.join('#').trim(), al = alias.join('|').trim();
    return { name: n, sec: s, label: al || (n && s && !s.startsWith('^') ? `${n} > ${s}` : n || s.replace(/^\^/, '')) };
  }
  function wiki(raw) {
    const w = wikiParts(raw);
    if (!w.name) { const d = doc; return a('md-wiki', w.label, () => jumpIn(d, w.sec)); }
    return note(w.name, w.label);
  }
  // 双链指向哪篇：在收过的文件里按文件名找（状态.js 的 fileNamed）
  function note(name, label) {
    const it = S.fileNamed(name);
    return a('md-wiki' + (it && !it.trashed ? '' : ' gone'), label, () => {
      const now = S.fileNamed(name);   // 点的时候再找一次：排出来以后才拖进来的也打得开
      if (now && !now.trashed) return go(S.source(now.source).n, [], { d: now.id });
      toast(now ? `「${now.title}」在废纸篓里，放回来以后点这里就能打开` : `还没收「${name.split('/').pop()}」这篇笔记，拖进来以后点这里就能打开`, { ic: 'doc' });
    });
  }

  // —— 图片：网上的直接显示；笔记文件夹里的（![[图.png]]、相对路径）拖进来时没跟着来，写「找不到图片」
  const missing = (name, why = '找不到图片') => h('span', { class: 'md-img-gone' }, icon('image', 'md'), `${why}：${name}`);
  function embed(raw) {
    const w = wikiParts(raw), file = w.name.split('/').pop();
    return IMG.test(file) ? missing(file) : note(w.name, w.label);   // ![[别的笔记]]：先当成双链
  }
  function image(alt, src) {
    src = src.replace(/^<|>$/g, '').trim();
    const size = alt.match(/^(.*?)\|(\d+)(?:x\d+)?$/); if (size) alt = size[1];   // ![说明|300](网址)：Obsidian 的定宽写法
    const file = decode(src.split(/[?#]/)[0].split('/').pop());
    if (!/^(https?:)?\/\//i.test(src) && !/^data:image\//i.test(src)) return missing(file);
    return h('img', { class: 'md-img', src, alt, loading: 'lazy', style: { width: size && size[2] + 'px' },
      onerror: e => e.currentTarget.replaceWith(missing(alt || file, '图片加载不出来')) });
  }

  // —— 一块一块认：属性区、注释、代码块、标题、分隔线、表格、引用（提示框）、列表、段落
  const FENCE = /^ {0,3}(`{3,}|~{3,})(.*)$/, HEAD = /^ {0,3}(#{1,6})(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*$/, HR = /^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$/;
  const QUOTE = /^ {0,3}>/, ITEM = /^([ \t]*)([-*+]|\d{1,9}[.)])(?:[ \t]+(.*))?$/, SETEXT = /^ {0,3}(=+|-+)[ \t]*$/;
  const DELIM = /^ {0,3}\|?[ \t]*:?-+:?[ \t]*(?:\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$/;
  const isTable = (L, i) => L[i].includes('|') && i + 1 < L.length && L[i + 1].includes('|') && DELIM.test(L[i + 1]);
  const isItem = l => ITEM.test(l) && !HR.test(l);
  const starts = (L, i) => FENCE.test(L[i]) || HEAD.test(L[i]) || HR.test(L[i]) || QUOTE.test(L[i]) || isItem(L[i]) || isTable(L, i);
  const cells = row => { let s = row.trim(); if (s.startsWith('|')) s = s.slice(1); if (s.endsWith('|') && !s.endsWith('\\|')) s = s.slice(0, -1); return s.split(/(?<!\\)\|/).map(c => c.trim().replace(/\\\|/g, '|')); };
  const width = ws => ws.replace(/\t/g, '    ').length;
  function lines(text) {   // 开头 --- 包起来的属性区（标签、日期这些）不显示
    const L = (text || '').replace(/\r\n?/g, '\n').split('\n'), end = /^---[ \t]*$/.test(L[0]) ? L.findIndex((l, j) => j > 0 && /^(---|\.\.\.)[ \t]*$/.test(l)) : -1;
    return end > 0 ? L.slice(end + 1) : L;
  }
  function parse(L) {
    const out = [];
    for (let i = 0; i < L.length;) {
      const l = L[i], c = l.trim(); let m;
      if (!c) { i++; continue; }
      if (c.startsWith('%%')) {   // Obsidian 的注释：整行的、好几行的都不显示
        const n = c.split('%%').length - 1;
        if (n === 1) { for (i++; i < L.length && !L[i].includes('%%'); i++); i++; continue; }
        if (n === 2 && c.endsWith('%%')) { i++; continue; }
      }
      if ((m = l.match(FENCE)) && !(m[1][0] === '`' && m[2].includes('`'))) {   // ``` 后面写的是语言；同一行里还有 ` 的是行内代码
        const close = new RegExp(`^ {0,3}${m[1][0] === '`' ? '`' : '~'}{${m[1].length},}[ \\t]*$`), body = [];
        for (i++; i < L.length && !close.test(L[i]); i++) body.push(L[i]);
        i++; out.push({ k: 'code', text: body.join('\n') }); continue;
      }
      if ((m = l.match(HEAD))) { out.push({ k: 'h', lv: m[1].length, text: (m[2] || '').trim() }); i++; continue; }
      if (HR.test(l)) { out.push({ k: 'hr' }); i++; continue; }
      if (isTable(L, i)) {   // 第二行定每列怎么对齐：:--- 靠左、:---: 居中、---: 靠右
        const head = cells(l), align = cells(L[i + 1]).map(x => /^:-+:$/.test(x) ? 'center' : /^-+:$/.test(x) ? 'right' : /^:-+$/.test(x) ? 'left' : null), rows = [];
        for (i += 2; i < L.length && L[i].trim() && L[i].includes('|') && !QUOTE.test(L[i]) && !HEAD.test(L[i]); i++) rows.push(cells(L[i]));
        out.push({ k: 'table', head, align, rows }); continue;
      }
      if (QUOTE.test(l)) { const q = []; for (; i < L.length && QUOTE.test(L[i]); i++) q.push(L[i].replace(/^ {0,3}> ?/, '')); out.push({ k: 'quote', lines: q }); continue; }
      if (isItem(l)) {
        const items = [];
        while (i < L.length) {
          const s = L[i], it = s.match(ITEM);
          if (it && !HR.test(s)) { items.push({ ind: width(it[1]), ordered: /\d/.test(it[2]), num: parseInt(it[2], 10), text: [it[3] || ''] }); i++; continue; }
          if (s.trim()) { if (starts(L, i)) break; items[items.length - 1].text.push(s.trim()); i++; continue; }   // 接着上一项写的
          let j = i; while (j < L.length && !L[j].trim()) j++;   // 空行：后面还是这一串（下一项，或者缩进着接着写）就不断开
          if (j < L.length && (isItem(L[j]) || /^[ \t]{2,}\S/.test(L[j]))) { i = j; continue; }
          break;
        }
        out.push({ k: 'list', items }); continue;
      }
      let p = [c];   // 段落：一直到空行或者别的块；下一行是 === 或 --- 的，这一段是标题（和 Obsidian 一样）
      for (i++; i < L.length && L[i].trim(); i++) {
        if ((m = L[i].match(SETEXT))) { out.push({ k: 'h', lv: m[1][0] === '=' ? 1 : 2, text: p.join(' ') }); p = null; i++; break; }
        if (starts(L, i)) break;
        p.push(L[i].trim());
      }
      if (p) out.push({ k: 'p', lines: p });
    }
    return out;
  }

  // —— 排成元素
  // 提示框的类型（Obsidian 的名字和别名）→ [颜色那一类, 图标, 没写标题时的标题]；不认识的类型样子同「笔记」，标题写它自己的名字
  const KINDS = {};
  [['tip', 'doc', '笔记', 'note'], ['tip', 'toc', '摘要', 'abstract summary tldr'], ['tip', 'info', '信息', 'info'], ['tip', 'check', '待办', 'todo'],
    ['tip', 'spark', '提示', 'tip hint'], ['tip', 'spark', '重要', 'important'], ['success', 'check', '完成', 'success check done'],
    ['warning', 'help', '问题', 'question help faq'], ['warning', 'alert', '注意', 'warning caution attention'],
    ['danger', 'close', '失败', 'failure fail missing'], ['danger', 'alert', '危险', 'danger error'], ['danger', 'alert', '缺陷', 'bug'],
    ['example', 'book', '例子', 'example'], ['example', 'quote', '引用', 'quote cite']].forEach(([cls, ic, name, keys]) => keys.split(' ').forEach(k => { KINDS[k] = [cls, ic, name]; }));
  function quote(q) {
    const m = q[0].match(/^\[!([^\]\s]+)\][+-]?[ \t]*(.*)$/);
    if (!m) return h('blockquote', { class: 'en-quote' }, blocks(parse(q)));
    const [cls, ic, name] = KINDS[m[1].toLowerCase()] || ['tip', 'doc', m[1]];
    return h('div', { class: 'en-callout md-callout ' + cls }, h('div', { class: 'en-callout-title' }, icon(ic, 'md'), h('span', {}, m[2] ? inline(m[2]) : name)), blocks(parse(q.slice(1))));
  }
  // 列表按缩进排成几层；同一层里有编号的、没编号的分开排；- [ ] / - [x] 是待办（只看不改：改要改你自己的文件）
  function list(items) {
    const root = { ind: -1, kids: [] }, stack = [root];
    items.forEach(x => { x.kids = []; while (stack[stack.length - 1].ind >= x.ind) stack.pop(); stack[stack.length - 1].kids.push(x); stack.push(x); });
    return group(root.kids);
  }
  const group = xs => xs.reduce((gs, x) => { const g = gs[gs.length - 1]; if (g && g.ordered === x.ordered) g.xs.push(x); else gs.push({ ordered: x.ordered, xs: [x] }); return gs; }, [])
    .map(g => h(g.ordered ? 'ol' : 'ul', { class: 'en-list md-list', start: g.ordered && g.xs[0].num !== 1 ? g.xs[0].num : null }, g.xs.map(item)));
  function item(x) {
    const t = x.text[0].match(/^\[(.)\](?:[ \t]+(.*))?$/), done = !!t && t[1] !== ' ';
    const text = (t ? [t[2] || '', ...x.text.slice(1)] : x.text).map((s, j) => [j ? h('br') : null, inline(s)]);
    if (!t) return h('li', {}, text, group(x.kids));
    return h('li', { class: 'md-task' + (done ? ' done' : '') }, h('span', { class: 'check-box' + (done ? ' on' : ''), role: 'img', 'aria-label': done ? '做完了' : '还没做' }, done ? icon('check', 'sm') : null),
      h('span', { class: 'md-task-t' }, text), group(x.kids));
  }
  const copy = text => { if (navigator.clipboard) navigator.clipboard.writeText(text).catch(() => {}); toast('已复制', { ic: 'copy' }); };
  function block(t) {
    if (t.k === 'p') return t.lines.some(s => s.replace(/%%[\s\S]*?%%/g, '').trim()) ? h('p', {}, t.lines.map((s, j) => [j ? h('br') : null, inline(s)])) : null;
    if (t.k === 'hr') return h('hr');
    if (t.k === 'code') return h('div', { class: 'en-code' }, h('pre', {}, t.text), h('button', { class: 'btn sm', onclick: () => copy(t.text) }, icon('copy', 'md'), '复制'));
    if (t.k === 'quote') return quote(t.lines);
    if (t.k === 'list') return list(t.items);
    return h('div', { class: 'md-table' }, h('table', { class: 'en-table' },
      h('thead', {}, h('tr', {}, t.head.map((c, j) => h('th', { style: { textAlign: t.align[j] } }, inline(c))))),
      h('tbody', {}, t.rows.map(r => h('tr', {}, t.head.map((_, j) => h('td', { style: { textAlign: t.align[j] } }, inline(r[j] || ''))))))));
  }
  const blocks = toks => toks.map(t => t.k !== 'h' ? block(t) : t.text ? h('h4', { class: 'md-h4' }, inline(t.text)) : null);   // 引用、提示框里面的标题不分节、不进目录

  // 整篇：{ title 放到文件头上的标题（没有就是 null）, toc 目录 [{ t, id, lv }], body 正文 }；元素 id 是「sec-」加目录里的 id，目录.js 按它滑过去
  function md(text) {
    const toks = parse(lines(text)), d = doc = { heads: [] };
    let title = null;
    if (toks[0] && toks[0].k === 'h' && toks[0].lv === 1 && toks[0].text) { title = plain(toks.shift().text); d.heads.push({ t: title, id: HM.toc.TITLE }); }
    const top = Math.min(...toks.filter(t => t.k === 'h' && t.text).map(t => t.lv));
    const used = new Set([HM.toc.TITLE]), uniq = id => { let u = id; for (let n = 2; used.has(u); n++) u = `${id} ${n}`; used.add(u); return u; };   // 同名的两节：后一节记成「名字 2」
    const lead = [], secs = [], toc = []; let sec = null, cur = '';
    const add = x => [x].flat(Infinity).filter(Boolean).forEach(el => { if (sec) sec.append(el); else lead.push(el); });
    toks.forEach(t => {
      if (t.k !== 'h') return add(block(t));
      if (!t.text) return;
      const txt = plain(t.text);
      if (t.lv === top) { const id = uniq(txt); cur = txt; sec = h('section', { class: 'en-sec', id: 'sec-' + id }, h('h2', {}, inline(t.text))); secs.push(sec); toc.push({ t: txt, id, lv: 1 }); d.heads.push({ t: txt, id }); return; }
      const id = uniq(`${cur}/${txt}`), sub = t.lv === top + 1;
      add(h(sub ? 'h3' : 'h4', { class: sub ? null : 'md-h4', id: 'sec-' + id }, inline(t.text)));
      if (sub) toc.push({ t: txt, id, lv: 2 });
      d.heads.push({ t: txt, id });
    });
    doc = null;
    return { title, toc, body: h('div', { class: 'md-body' }, lead, secs) };
  }
  // 拖进来的 MD 没写摘要：取正文第一段（跳过属性区、标题、列表、引用），去掉写法记号
  function summary(text) {
    for (const t of parse(lines(text))) if (t.k === 'p') { const s = plain(t.lines.join(' ')).trim(); if (s) return s.slice(0, 80); }
    return '';
  }
  HM.md = md; HM.mdSummary = summary;
})();
