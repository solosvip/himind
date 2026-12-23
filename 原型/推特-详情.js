/* PROTOTYPE — 推文详情（右侧面板里）：主推文、推文串（一条连续的线）、himind 信息、评论区（作者补充默认展开，别人的收起；⌘ 点选后直接删，不弹确认） */
(function () {
  const { h, put, go, avatar, fullTime, num, toast } = window.HM;
  const C = S.C;
  const WSN = S.source('tweet').n;
  const replyState = new Map();

  function info(it) {
    const cats = it.cats.map(cid => C.categories.find(c => c.id === cid)).filter(Boolean);
    const kb = it.kb && S.entry(it.kb);
    const row = (k, ...v) => h('div', { class: 'hm-row' }, h('span', { class: 'hm-k' }, k), h('div', { class: 'hm-v' }, v));
    const proc = it.proc === 'running' ? [h('span', { class: 'proc-dot running' }), 'AI 正在整理，完成后自动更新']
      : it.proc === 'failed' ? [h('span', { class: 'proc-dot failed' }), '评论区抓取失败', h('button', { class: 'btn sm', onclick: () => { it.proc = 'running'; S.emit('items', [it.id]); setTimeout(() => { it.proc = 'done'; S.emit('items', [it.id]); }, 1600); } }, icon('retry', 13), '重试')]
        : [h('span', { class: 'hm-ok' }, icon('check', 13), 'AI 已整理'), it.images.length ? h('span', { class: 'hm-ok' }, icon('check', 13), `${it.images.length} 张原图已存`) : null];
    return h('section', { class: 'hm-info' },
      row('分类', cats.map(c => h('span', { class: 'chip-tag' }, h('button', { class: 'chip-name', onclick: () => go(WSN, ['分类', c.id]) }, c.name), h('button', { class: 'chip-x', title: '移出这个分类', onclick: () => S.setCat([it.id], c.id, false) }, icon('close', 11)))),
        h('button', { class: 'chip-add', onclick: e => ACT.catPicker(e.currentTarget, [it.id]) }, icon('plus', 12), cats.length ? '添加' : '放进分类')),
      row('知识库', kb ? h('button', { class: 'hm-link', onclick: () => go('知识库', [], { d: kb.id }) }, icon('bookFill', 14), kb.title, icon('chevronR', 13)) : h('button', { class: 'btn sm', onclick: () => ACT.ingest([it.id]) }, icon('book', 13), '进知识库')),
      row('处理', proc),
      row('给 AI', h('button', { class: 'btn sm', title: it.path, dataset: { size: 13 }, onclick: e => ACT.copy([it.id], e.currentTarget) }, icon('copy', 13), '复制路径'), h('span', { class: 'hm-path', title: it.path }, it.path.replace('~/himind资料库/', '…/'))));
  }

  function replies(it) {
    const st = replyState.get(it.id) || { open: false, picked: new Set() };
    replyState.set(it.id, st);
    const box = h('section', { class: 'replies', dataset: { n: it.replies.length } });
    const A = HM.tweet.A;
    const draw = () => {
      const selfs = it.replies.filter(r => r.self), others = it.replies.filter(r => !r.self);
      const del = () => { const ids = [...st.picked]; st.picked.clear(); fade(ids).then(() => { S.deleteReplies(it.id, ids); toast(`已删除 ${ids.length} 条评论，重新抓取时会跳过`, { ic: 'trash' }); }); };
      const row = r => { const a = A(r.author), on = st.picked.has(r.id);
        return h('article', { class: 'tw reply' + (on ? ' picked' : ''), dataset: { rid: r.id }, title: '按住 ⌘ 点选，可以多选后删除',
          onclick: e => { if (!(e.metaKey || e.ctrlKey || st.picked.size)) return; on ? st.picked.delete(r.id) : st.picked.add(r.id); draw(); } },
          h('div', { class: 'tw-avatar' }, avatar(a, 'md')),
          h('div', { class: 'tw-body' },
            h('div', { class: 'tw-head' }, h('span', { class: 'tw-name' }, a.name), h('span', { class: 'tw-meta' }, `@${a.handle} · ${r.time}`), r.self ? h('span', { class: 'self-badge' }, '作者补充') : null, h('span', { class: 'grow' }),
              h('button', { class: 'tw-more', title: '删除这条评论', onclick: e => { e.stopPropagation(); fade([r.id]).then(() => S.deleteReplies(it.id, [r.id])); } }, icon('trash', 15))),
            h('div', { class: 'tw-text selectable' }, HM.tweet.richText(r.text)),
            h('div', { class: 'reply-like' }, icon('like', 14), num(r.like)))); };
      const fade = ids => Promise.all(ids.map(id => { const el = box.querySelector(`[data-rid="${id}"]`); if (!el) return Promise.resolve(); el.style.overflow = 'hidden'; return MO.animate(el, [{ opacity: 1, height: el.offsetHeight + 'px' }, { opacity: 0, height: '0px' }], { d: 'control', ease: 'out', fill: 'forwards' }).finished; }));
      const othersBox = h('div', { class: 'replies-others' + (st.open ? ' open' : '') }, h('div', {}, others.map(row)));
      put(box,
        h('div', { class: 'replies-bar' },
          h('div', { class: 'grow' }, h('span', { class: 'replies-t' }, '评论区'), h('span', { class: 'replies-n' }, it.replies.length ? `收到 ${it.replies.length} 条` : '')),
          st.picked.size ? [h('button', { class: 'btn sm', onclick: () => { st.picked.clear(); draw(); } }, '取消'), h('button', { class: 'btn sm destructive', onclick: del }, `删除 ${st.picked.size} 条`)]
            : [others.length ? h('button', { class: 'btn sm', title: '一键删掉其他人的评论', onclick: () => fade(others.map(r => r.id)).then(() => { S.deleteReplies(it.id, others.map(r => r.id)); toast(`已删除其他人的 ${others.length} 条评论`, { ic: 'trash' }); }) }, '只留作者本人') : null,
              h('button', { class: 'icon-btn sm', title: '更多', onclick: e => HM.menu(e.currentTarget, [{ label: '重新抓取评论区', onClick: () => toast(`重新抓取完成：新增 0 条，跳过删除名单里的 ${C.deleted.filter(x => x.startsWith(it.id + '/')).length} 条`, { ic: 'retry' }) }, { label: '多选删除', shortcut: '⌘ 点选', disabled: true }], { width: 220, align: 'end' }) }, icon('more', 16))]),
        selfs.map(row),
        others.length ? [h('button', { class: 'replies-toggle', onclick: () => { st.open = !st.open; othersBox.classList.toggle('open', st.open); tog.classList.toggle('open', st.open); label.textContent = st.open ? '收起其他人的评论' : `其他人的评论 · ${others.length} 条`; } },
          (tog = h('span', { class: 'replies-toggle-ic' + (st.open ? ' open' : '') }, icon('chevronR', 14))), (label = h('span', {}, st.open ? '收起其他人的评论' : `其他人的评论 · ${others.length} 条`))), othersBox] : null,
        !it.replies.length ? h('div', { class: 'replies-empty' }, '没有收到评论') : null);
    };
    let tog, label;
    draw();
    return box;
  }

  HM.tweetDetail = function (el, id) {
    const it = S.item(id), A = HM.tweet.A, a = A(it.author);
    const toAuthor = () => go(WSN, ['作者', a.key]);
    put(el, h('article', { class: 'td' },
      h('div', { class: 'td-head', dataset: { authorHead: '' } }, h('button', { class: 'td-av', onclick: toAuthor }, avatar(a, 'md')),
        h('div', { class: 'grow' }, h('div', { class: 'tw-name', onclick: toAuthor }, a.name), h('div', { class: 'tw-meta' }, '@' + a.handle))),
      h('div', { class: 'td-text selectable' }, HM.tweet.richText(it.text)),
      HM.tweet.media(it.images, true),
      // 日期和查看、转帖、喜欢、回复写成一行，不再分两行、各压一条线；几点几分放进日期的悬停说明（带上它详情 500 宽时一行放不下）
      h('div', { class: 'td-time' }, h('span', { title: fullTime(it.published) }, fullTime(it.published).split(' · ')[1]),
        [[it.stats.view, '查看'], [num(it.stats.repost), '转帖'], [num(it.stats.like), '喜欢'], [num(it.stats.reply), '回复']].map(([n, w]) => h('span', {}, h('b', {}, n), w)))),
      it.thread.length ? h('section', { class: 'thread' }, it.thread.map((t, i) => h('article', { class: 'tw thread-item' },
        h('div', { class: 'tw-avatar' }, avatar(a, 'md')),
        h('div', { class: 'tw-body' }, h('div', { class: 'tw-head' }, h('span', { class: 'tw-name' }, a.name), h('span', { class: 'tw-meta' }, `@${a.handle} · 推文串 ${i + 2}/${it.thread.length + 1}`)),
          h('div', { class: 'tw-text selectable' }, HM.tweet.richText(t.text)), HM.tweet.media(t.images, true))))) : null,
      h('div', { class: 'hm-slot' }, info(it)),
      replies(it));
  };
  // 详情里的局部更新：标星、分类、入库变化时只换 himind 信息块，滚动位置不动
  HM.tweetDetailUpdate = function (id) {
    const box = document.querySelector('.detail-box .hm-slot'), it = S.item(id);
    if (!box || !it) return;
    put(box, info(it));
    const r = document.querySelector('.detail-box .replies');
    if (r && r.dataset.n !== String(it.replies.length)) r.replaceWith(replies(it));
  };
})();
