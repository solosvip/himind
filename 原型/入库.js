/* PROTOTYPE — 进知识库：按知识库技能的入库步骤——判断（类型/分类/标签/查重/相关）→ 你确认 → 编译 → 预览 → 入库。
   用 Mac 的弹出窗口（从窗口顶部滑下来）；入完库留在原处，不跳走 */
(function () {
  const { h, put, toast, menu } = window.HM;
  const K = S.K, C = S.C;
  const DIMS = ['操作', '理念', '洞察', '证据', '方法论', '行业趋势', '金句'];

  HM.ingest = function (itemId, n = 1, presetDir) {
    const it = S.item(itemId);
    if (!it) return;
    const first = (it.text || '').split('\n')[0].split(/[。！？!?]/)[0];
    const title = it.title || (first.length > 32 ? first.slice(0, 30) + '…' : first);
    const catNames = it.cats.map(c => (C.categories.find(x => x.id === c) || {}).name).filter(Boolean);
    const plan = { type: '深度参考', dir: presetDir || (it.cats.includes('c-prompt') ? '提示词' : it.cats.includes('c-skill') ? '技能与生态' : it.cats.includes('c-tool') ? '工具与服务' : '方法与框架'),
      tags: [...catNames, 'AI'].slice(0, 3), dup: K.entries.find(e => e.tags.some(t => (it.text || it.title || '').includes(t)) && (!e.source || e.source.item !== it.id)) || null, dupChoice: '新建条目',
      related: K.entries.slice(0, 3).map((e, i) => ({ id: e.id, rel: ['共享概念', '同类对象', '证据支撑'][i], keep: i === 0 })) };
    const stepsEl = h('div', { class: 'ing-steps' });
    const body = h('div', { class: 'sheet-body ing' }), foot = h('div', { class: 'sheet-foot' });
    const steps = k => put(stepsEl, ['判断', '编译', '预览入库'].map((s, i) => [i ? h('span', { class: 'ing-line' }) : null, h('span', { class: 'ing-step' + (i === k ? ' on' : i < k ? ' done' : '') }, h('i', {}, i < k ? icon('check', 12) : i + 1), s)]));
    const sh = HM.sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, n > 1 ? `进知识库（${n} 条，逐条处理）` : '进知识库'), stepsEl), body, foot], { width: 720 });
    const field = (label, why, control) => h('div', { class: 'ing-field' }, h('div', { class: 'ing-label' }, label), h('div', {}, control, why ? h('div', { class: 'ing-why' }, why) : null));
    const swap = (...kids) => { const box = h('div', {}, kids); put(body, box); MO.animate(box, [{ opacity: 0, transform: 'translateX(14px)' }, { opacity: 1, transform: 'none' }], { d: 'swap', ease: 'out' }); };

    function loading() {
      steps(0);
      put(body, h('div', { class: 'rd-gen' }, h('span', { class: 'spin' }), h('div', {}, h('b', {}, '正在按你的知识库规则判断'), h('div', {}, '条目类型、放进哪个分类、标签、有没有重复、相关条目'))));
      put(foot, h('button', { class: 'btn', onclick: sh.close }, '取消'));
      setTimeout(judge, 900);
    }
    function judge() {
      steps(0);
      const seg = (opts, cur, fn) => h('div', { class: 'seg-plain' }, opts.map(o => h('button', { class: o === cur ? 'on' : '', onclick: () => { fn(o); judge(); } }, o)));
      swap(h('div', { class: 'ing-src' }, icon('link', 14), '原文：', h('b', {}, title)),
        field('条目类型', '外部资料的深度编译，按「深度参考」处理', seg(K.types, plan.type, v => { plan.type = v; })),
        field('放进分类', presetDir ? '你拖到了这个分类上' : '按你翻找它的场景归类', h('button', { class: 'select', onclick: e => menu(e.currentTarget, K.dirs.map(d => ({ label: d, checked: plan.dir === d, onClick: () => { plan.dir = d; judge(); } })), { width: 200 }) }, icon('folder', 14), h('span', {}, plan.dir), icon('updown', 13))),
        field('标签', '每个标签都过了替换测试：换成同类词，主题就变了', h('div', { class: 'ing-tags' }, plan.tags.map(t => h('span', { class: 'tag-edit' }, '#' + t, h('button', { title: '去掉', onclick: () => { plan.tags = plan.tags.filter(x => x !== t); judge(); } }, icon('close', 11)))),
          h('input', { class: 'tag-input', placeholder: '＋ 标签', onkeydown: e => { if (e.key === 'Enter' && e.target.value.trim()) { plan.tags.push(e.target.value.trim()); judge(); } } }))),
        field('查重', null, plan.dup ? h('div', {}, h('div', { style: { marginBottom: '8px' } }, '发现相近条目：', h('b', {}, plan.dup.title)), seg(['更新已有条目', '合并', '新建条目'], plan.dupChoice, v => { plan.dupChoice = v; })) : h('span', { class: 'hm-ok' }, icon('check', 13), '没有重复条目')),
        field('相关条目', '只是建议；你勾选的才会加，并双向写进两边的「相关」', h('div', {}, plan.related.map(r => { const e = S.entry(r.id); return h('label', { class: 'ing-rel-row', onclick: () => { r.keep = !r.keep; judge(); } },
          h('span', { class: 'check-box' + (r.keep ? ' on' : '') }, r.keep ? icon('check', 12) : null), h('span', { class: 'grow' }, e.title), h('span', { class: 'rel-type' }, r.rel)); }))));
      put(foot, h('span', { class: 'grow muted' }, '确认后 AI 才开始编译'), h('button', { class: 'btn', onclick: sh.close }, '取消'), h('button', { class: 'btn primary', onclick: compile }, '确认，开始编译'));
    }
    function compile() {
      steps(1);
      let k = 0;
      const rows = DIMS.map(d => h('div', { class: 'ing-dim' }, h('span', { class: 'dot-wait' }), d));
      swap(h('div', { class: 'ing-compile' }, h('p', {}, '编译不是摘要：七类内容完整保留，读完这一条就不用回原文。'), rows));
      put(foot, h('span', { class: 'grow muted' }, '正在编译…'), h('button', { class: 'btn', onclick: sh.close }, '取消'));
      const tick = () => {
        rows.forEach((r, i) => { r.className = 'ing-dim' + (i < k ? ' done' : i === k ? ' doing' : ''); put(r, i < k ? icon('check', 15) : i === k ? h('span', { class: 'spin' }) : h('span', { class: 'dot-wait' }), DIMS[i]); });
        if (k > 0) MO.celebrate(rows[k - 1].firstChild);
        k++;
        if (k <= DIMS.length) setTimeout(tick, 280); else setTimeout(preview, 300);
      };
      tick();
    }
    const newEntry = () => ({ id: 'k' + Date.now().toString(36), type: plan.type, dir: plan.dir, title, date: '2026-10-18', updated: '2026-10-18', tags: plan.tags,
      source: { item: it.id, label: S.source(it.source).label + ' · ' + (S.source(it.source).authorTitle ? S.authorInfo(it).name : it.title) },
      abstract: (it.summary || it.text.split('\n')[0]).slice(0, 120),
      sections: [{ kind: 'text', title: '内容详情', paras: (it.text || it.summary).split('\n').filter(Boolean).map(p => ['p', p]) },
        { kind: 'callout', variant: 'tip', title: '和我的关系', text: '（AI 按你的读者画像写：能用在哪类文章、给读者什么价值）' },
        { kind: 'callout', variant: 'warning', title: '局限和坑', text: '（AI 写：限制、注意事项）' },
        { kind: 'callout', variant: 'success', title: '决策建议', text: '（AI 写：值不值得深入、怎么用最划算）' }],
      timeline: [['2026-10-18', '首次入库']], related: plan.related.filter(r => r.keep).map(r => r.id) });
    function preview() {
      steps(2);
      const e = newEntry();
      swap(h('div', { class: 'ing-preview' }, h('article', { class: 'entry' }, WS.知识库.entryBody(e))));
      put(foot, h('button', { class: 'btn', onclick: judge }, '返回修改'), h('span', { class: 'grow' }), h('button', { class: 'btn', onclick: sh.close }, '取消'),
        h('button', { class: 'btn primary', onclick: () => {
          K.entries.push(e); e.related.forEach(rid => { const r = S.entry(rid); if (r && !r.related.includes(e.id)) r.related.push(e.id); });
          it.kb = e.id; sh.close(); S.emit('items', [it.id]); S.emit('kb');
          const btn = SH.rowEl(it.id) && SH.rowEl(it.id).querySelector('[data-act="kb"]'); btn && MO.celebrate(btn);
          toast(`已入库到「${e.dir}」`, { ic: 'book' });
        } }, '确认入库'));
    }
    loading();
  };
})();
