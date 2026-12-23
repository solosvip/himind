/* PROTOTYPE — 目录：长文左边的目录（知识库条目在用，以后公众号的阅读页也能用）。
   详情够宽时（铺满窗口，或者窗口很宽）目录是正文左边单独的一栏：正文永远在中间，目录开着关着它都不挪、不变窄，所以正文左右两边都放得下「目录 + 间距」时才摆出来。
   目录跟着文章停在上面，太长时自己也能上下滑；读到哪一节哪一节亮，左边细轨上的蓝条跟着滑过去。
   点一节，文章用和布局一样的弹簧滑过去（约半秒停稳），不是直接跳。工具栏的目录按钮收起、展开这一栏，换一篇也记着；放不下时它弹出一个小目录 */
(function () {
  const { h, popover } = window.HM;
  let shown = true, spy = null, btn = null;   // spy：正在看的这一篇的目录（哪一节亮着）；btn：工具栏上的目录按钮
  const grid = () => SH.detailScroll.querySelector('.entry-grid');
  // 放得下吗：详情的宽 ≥ 正文那一栏 + 两边各「目录 + 间距」（宽度都从 样式-阅读.css 和设计令牌读，这里不另写数）
  const fits = g => { const n = p => HM.cssPx(p, g); return g.parentElement.clientWidth >= n('--art-w') + 2 * (n('--toc-w') + n('--toc-gap')); };
  const wide = () => { const g = grid(); return !!g && g.classList.contains('toc-fits'); };
  const syncBtn = () => btn && btn.isConnected && btn.classList.toggle('on', shown && wide());   // 按钮亮着＝左边那一栏开着
  const place = () => { const g = grid(); if (g) g.classList.toggle('toc-fits', fits(g)); syncBtn(); };

  // items：[{ t 标题, id, lv 第几级 }]；id 对应文章里 id="sec-<id>" 的那个元素
  const target = id => SH.detailScroll.querySelector(`[id="sec-${CSS.escape(id)}"]`);
  function listEl(items, onPick) {
    const ind = h('i', { class: 'toc-ind' });
    const links = items.map(x => h('a', { class: 'lv' + x.lv, dataset: { id: x.id }, onclick: () => onPick(x.id) }, x.t));
    return { el: h('nav', { class: 'toc-list' }, ind, links), links, ind };
  }
  function light(L, id) {   // 亮哪一节：字变深，蓝条滑到它旁边
    L.links.forEach(a => a.classList.toggle('on', a.dataset.id === id));
    const a = L.links.find(x => x.dataset.id === id);
    if (!a || !a.offsetParent) return false;
    L.ind.style.transform = `translateY(${a.offsetTop}px)`; L.ind.style.height = a.offsetHeight + 'px'; L.ind.style.opacity = 1;
    return a;
  }
  function jump(id) {
    const el = target(id), sc = SH.detailScroll; if (!el) return;
    const top = el.getBoundingClientRect().top - sc.getBoundingClientRect().top + sc.scrollTop - HM.cssPx('scroll-margin-top', el);
    if (spy) { spy.lock = true; spy.set(id); }   // 滑过去的路上不让中间那几节轮流亮
    MO.scrollTo(sc, top).then(() => { if (spy) { spy.lock = false; spy.update(); } });
  }

  // 文章左边那一栏
  function column(items) {
    const L = listEl(items, jump), nav = h('aside', { class: 'entry-toc' }, h('div', { class: 'entry-toc-title' }, '目录'), L.el);
    const sc = SH.detailScroll;
    if (spy) sc.removeEventListener('scroll', spy.onScroll);
    let raf = 0;
    spy = {
      cur: null, lock: false,
      set(id) {
        spy.cur = id;
        const a = light(L, id); if (!a) return;
        const r = a.getBoundingClientRect(), n = nav.getBoundingClientRect();   // 目录自己滚着时，让亮的那一节露在看得见的地方
        if (r.top < n.top + 32) nav.scrollTop -= n.top + 32 - r.top; else if (r.bottom > n.bottom - 12) nav.scrollTop += r.bottom - n.bottom + 12;
      },
      // 读到哪了：标题已经过了工具栏下面那条线的，最后一个；滚到底就是最后一节
      update() {
        if (!nav.isConnected) return sc.removeEventListener('scroll', spy.onScroll);
        const line = sc.getBoundingClientRect().top + 96;
        let id = items[0].id;
        items.forEach(x => { const el = target(x.id); if (el && el.getBoundingClientRect().top <= line) id = x.id; });
        if (sc.scrollTop + sc.clientHeight >= sc.scrollHeight - 2) id = items[items.length - 1].id;
        spy.set(id);
      },
      onScroll: () => { if (spy.lock) return; cancelAnimationFrame(raf); raf = requestAnimationFrame(spy.update); },
    };
    sc.addEventListener('scroll', spy.onScroll, { passive: true });
    requestAnimationFrame(spy.update);
    // 详情变宽变窄（铺满、拖分隔线、拖窗口）时，目录这一栏出现或藏起，按钮跟着亮灭
    const ro = new ResizeObserver(() => { if (!nav.isConnected) return ro.disconnect(); place(); spy.update(); });
    requestAnimationFrame(() => nav.parentElement && ro.observe(nav.closest('.entry-wrap')));
    return nav;
  }

  // 工具栏的目录按钮：放得下时收起、展开左边那一栏（正文不动）；放不下时弹出一个小目录
  function button(cb, items) {
    return btn = cb('toc', '目录', b => {
      const g = grid();
      if (wide()) {
        shown = !shown; g.classList.toggle('toc-off', !shown); b.classList.toggle('on', shown);
        if (shown) MO.animate(g.querySelector('.entry-toc'), [{ opacity: 0, transform: 'translateX(-12px)' }, { opacity: 1, transform: 'none' }], { d: 'layout', ease: 'layout' }).finished.then(() => spy && spy.update());
        return;
      }
      const L = listEl(items, id => { HM.closeFloat(); jump(id); });
      popover(b, h('div', { class: 'toc-pop' }, L.el), { width: 240, align: 'end' });
      requestAnimationFrame(() => spy && spy.cur && light(L, spy.cur));
    }, { on: shown && wide() });
  }

  // jump：正文里点「#某一节」的链接（MD排版.js）也这样滑过去；TITLE：目录第一项「文档标题」的 id（文件头上那块标题就是 sec-#），
  // 正文里有一节也叫「#」时排成「# 2」，不会撞上
  HM.toc = { column, button, shown: () => shown, jump, TITLE: '#' };
})();
