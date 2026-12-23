/* PROTOTYPE — 进知识库：按知识库技能的入库步骤——判断（类型/分类/标签/查重/相关）→ 你确认 → 编译 → 预览 → 入库。
   用 Mac 的弹出窗口（从窗口顶部滑下来）；入完库留在原处，不跳走 */
(function () {
  const { h, put, toast, menu } = window.HM;
  const K = S.K, C = S.C;
  const DIMS = ['操作', '理念', '洞察', '证据', '方法论', '行业趋势', '金句'];

  // 没有标题的（推文）起一个标题，原型里假装是 AI 起的：正文第一句在逗号、冒号、破折号处切成几段，去掉「发现一个宝藏」「结论先放这」这类引子，
  // 从头取到不超过 24 个汉字宽（英文字母算半个），结尾不留标点（原来直接截第一句，「…实测了一晚上，结论先放这：」这样半句话当标题）
  const LEAD = /^(发现一个|结论先放|先说结论|划重点)|宝藏$|如下$|放这$/, END = /[\s，,：:；;—]+$/;
  const wide = s => [...s].reduce((n, c) => n + (/[\u2e80-\uffff]/.test(c) ? 2 : 1), 0);
  function titleOf(text) {
    const segs = text.split('\n')[0].split(/[。！？!?]/)[0].split(/(?<=[，,：:；;—])/).filter(g => !LEAD.test(g.replace(END, '').trim()));
    let t = '';
    for (const g of segs) { if (t && wide(t + g) > 48) break; t += g; }
    return t.replace(END, '').trim();
  }

  HM.ingest = function (itemId, n = 1, presetDir) {
    const it = S.item(itemId);
    if (!it) return;
    const title = it.title || titleOf(it.text || '');
    const catNames = it.cats.map(c => (C.categories.find(x => x.id === c) || {}).name).filter(Boolean);
    const plan = { type: '深度参考', dir: presetDir || (it.cats.includes('c-prompt') ? '提示词' : it.cats.includes('c-skill') ? '技能与生态' : it.cats.includes('c-tool') ? '工具与服务' : '方法与框架'),
      tags: [...catNames, 'AI'].slice(0, 3), dup: K.entries.find(e => e.tags.some(t => (it.text || it.title || '').includes(t)) && (!e.source || e.source.item !== it.id)) || null, dupChoice: '新建条目',
      related: K.entries.slice(0, 3).map((e, i) => ({ id: e.id, rel: ['共享概念', '同类对象', '证据支撑'][i], keep: i === 0 })) };
    const stepsEl = h('div', { class: 'ing-steps' });
    const body = h('div', { class: 'sheet-body ing' }), foot = h('div', { class: 'sheet-foot' });
    const steps = k => put(stepsEl, ['判断', '编译', '预览入库'].map((s, i) => [i ? h('span', { class: 'ing-line' }) : null, h('span', { class: 'ing-step' + (i === k ? ' on' : i < k ? ' done' : '') }, h('i', {}, i < k ? icon('check', 'sm') : i + 1), s)]));
    const sh = HM.sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, n > 1 ? `进知识库（${n} 条，逐条处理）` : '进知识库'), stepsEl), body, foot], { width: 720, height: 680 });
    const field = (label, why, control) => h('div', { class: 'ing-field' }, h('div', { class: 'ing-label' }, label), h('div', {}, control, why ? h('div', { class: 'ing-why' }, why) : null));
    const swap = (...kids) => { const box = h('div', {}, kids); put(body, box); MO.animate(box, [{ opacity: 0, transform: 'translateX(14px)' }, { opacity: 1, transform: 'none' }], { d: 'swap', ease: 'out' }); };

    function loading() {
      steps(0);
      put(body, h('div', { class: 'rd-gen' }, h('span', { class: 'proc-dot running' }), h('div', {}, h('b', {}, '正在按你的知识库规则判断'), h('div', {}, '条目类型、放进哪个分类、标签、有没有重复、相关条目'))));
      put(foot, h('button', { class: 'btn', onclick: sh.close }, '取消'));
      setTimeout(judge, 900);
    }
    // again：在这一步里改了什么（换类型、换分类、加减标签、勾相关条目）是原地重画，不再整块滑进来一次；焦点留在原来的位置（Tab 到的按钮、标签框）
    function judge(again) {
      steps(0);
      const ctl = () => [...body.querySelectorAll('button, input')], at = again ? ctl().indexOf(document.activeElement) : -1, inTag = again && document.activeElement.matches('input.tag');
      const seg = (opts, cur, fn) => h('div', { class: 'seg-plain' }, opts.map(o => h('button', { class: o === cur ? 'on' : '', onclick: () => { fn(o); judge(true); } }, o)));
      (again ? (...kids) => put(body, h('div', {}, kids)) : swap)(h('div', { class: 'ing-src' }, icon('link', 'md'), '原文：', h('b', {}, title)),
        field('条目类型', '外部资料的深度编译，按「深度参考」处理', seg(K.types, plan.type, v => { plan.type = v; })),
        field('放进分类', presetDir ? '你拖到了这个分类上' : '按你翻找它的场景归类', h('button', { class: 'select', onclick: e => menu(e.currentTarget, K.dirs.map(d => ({ label: d, checked: plan.dir === d, onClick: () => { plan.dir = d; judge(true); } })), { width: 200 }) }, h('span', {}, plan.dir), icon('updown', 'md'))),   // 和 Mac 表单里的弹出按钮一样只有字和上下箭头；字打头，左边的名字才对得上它的基线
        field('标签', 'AI 挑了最能说明这条讲什么的几个词；点 × 去掉，在后面打字回车加一个', h('div', { class: 'ing-tags' }, plan.tags.map(t => h('span', { class: 'tag has-x' }, '#' + t, h('button', { class: 'tag-x', title: '去掉', onclick: () => { plan.tags = plan.tags.filter(x => x !== t); judge(true); } }, icon('close', 'sm')))),
          h('input', { class: 'tag add', placeholder: '＋ 标签', onkeydown: e => { if (e.key === 'Enter' && e.target.value.trim()) { plan.tags.push(e.target.value.trim()); judge(true); } } }))),
        field('查重', null, plan.dup ? h('div', {}, h('div', { class: 'ing-dup' }, '发现相近条目：', h('b', {}, plan.dup.title)), seg(['更新已有条目', '合并', '新建条目'], plan.dupChoice, v => { plan.dupChoice = v; })) : h('span', { class: 'hm-ok' }, icon('check', 'md'), '没有重复条目')),
        field('相关条目', '只是建议；你勾选的才会加，并双向写进两边的「相关」', h('div', {}, plan.related.map(r => { const e = S.entry(r.id); return h('label', { class: 'ing-rel-row', onclick: () => { r.keep = !r.keep; judge(true); } },
          h('span', { class: 'check-box' + (r.keep ? ' on' : '') }, r.keep ? icon('check', 'sm') : null), h('span', { class: 'grow' }, e.title), h('span', { class: 'tag' }, r.rel)); }))));
      put(foot, h('span', { class: 'grow muted' }, '确认后 AI 才开始编译'), h('button', { class: 'btn', onclick: sh.close }, '取消'), h('button', { class: 'btn primary', onclick: compile }, '确认，开始编译'));
      if (again) { const f = inTag ? body.querySelector('input.tag') : ctl()[at]; if (f) f.focus({ preventScroll: true }); }
    }
    function compile() {
      steps(1);
      let k = 0;
      const cell = x => h('span', { class: 'ing-dim-ic' }, x), rows = DIMS.map(d => h('div', { class: 'ing-dim' }, cell(h('span', { class: 'dot-wait' })), d));
      swap(h('div', { class: 'ing-compile' }, h('p', {}, '编译不是摘要：七类内容完整保留，读完这一条就不用回原文。'), rows));
      put(foot, h('span', { class: 'grow muted' }, '正在编译…'), h('button', { class: 'btn', onclick: sh.close }, '取消'));
      const tick = () => {
        rows.forEach((r, i) => { r.className = 'ing-dim' + (i < k ? ' done' : i === k ? ' doing' : ''); put(r, cell(i < k ? icon('check', 'md') : i === k ? h('span', { class: 'proc-dot running' }) : h('span', { class: 'dot-wait' })), DIMS[i]); });
        if (k > 0) MO.celebrate(rows[k - 1].firstChild.firstChild);
        k++;
        if (k <= DIMS.length) setTimeout(tick, 280); else setTimeout(preview, 300);
      };
      tick();
    }
    const newEntry = () => ({ id: 'k' + Date.now().toString(36), type: plan.type, dir: plan.dir, title, date: '2026-10-18', updated: '2026-10-18', tags: plan.tags,
      source: { item: it.id, label: S.source(it.source).label + ' · ' + (S.source(it.source).authorTitle ? S.authorInfo(it).name : it.title) },
      abstract: it.summary ? it.summary.slice(0, 120) : '（AI 写：一两句话说清这条讲了什么、对你有什么用）',   // 没有现成摘要的不拿正文第一句凑：它就在下面「内容详情」里，凑上去是同一句话连着出现
      sections: [{ kind: 'text', title: '内容详情', paras: (it.text || it.summary).split('\n').filter(Boolean).map(p => ['p', p]) },
        { kind: 'callout', variant: 'tip', title: '和我的关系', text: '（AI 按你的读者画像写：能用在哪类文章、给读者什么价值）' },
        { kind: 'callout', variant: 'warning', title: '局限和坑', text: '（AI 写：限制、注意事项）' },
        { kind: 'callout', variant: 'success', title: '决策建议', text: '（AI 写：值不值得深入、怎么用最划算）' }],
      timeline: [['2026-10-18', '首次入库']], related: plan.related.filter(r => r.keep).map(r => r.id) });
    function preview() {
      steps(2);
      const e = newEntry();
      swap(h('div', { class: 'ing-preview' }, h('article', { class: 'entry' }, WS.知识库.entryBody(e))));
      put(foot, h('button', { class: 'btn', onclick: () => judge() }, '返回修改'), h('span', { class: 'grow' }), h('button', { class: 'btn', onclick: sh.close }, '取消'),
        h('button', { class: 'btn primary', onclick: () => {
          S.addEntry(e, it.id); const back = S.undoer(); sh.close();
          const btn = SH.rowEl(it.id) && SH.rowEl(it.id).querySelector('[data-act="kb"]'); btn && MO.celebrate(btn);
          toast(`已入库到「${e.dir}」`, { ic: 'book', actions: [{ label: '撤销', onClick: back }, { label: '去看看', onClick: () => HM.go('知识库', [], { d: e.id }) }] });
        } }, '确认入库'));
    }
    loading();
  };
})();
