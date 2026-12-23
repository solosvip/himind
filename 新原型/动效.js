/* PROTOTYPE — 动效：三种动法（布局 / 控件 / 庆祝）+ 换内容、挪位置、飞入、数字翻动。
   规矩：位置变了、出现或消失的东西必须动；只是颜色或文字变了的，不动。系统开了「减少动态效果」就只做淡入淡出 */
(function () {
  const root = document.documentElement;
  const css = name => getComputedStyle(root).getPropertyValue(name).trim();
  const scale = () => parseFloat(css('--motion-scale')) || 1;
  const reduced = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
  const EASE = { get layout() { return css('--ease-layout') || 'cubic-bezier(.22,.9,.26,1)'; }, get control() { return css('--ease-control') || 'cubic-bezier(.34,1.25,.6,1)'; }, out: 'cubic-bezier(.2,.8,.2,1)', in: 'cubic-bezier(.4,0,1,1)', linear: 'linear' };
  const t = name => (parseFloat(css('--t-' + name)) || 200) * scale();

  function animate(el, frames, { d = 'control', ease = 'control', delay = 0, fill = 'none', composite } = {}) {
    if (!el || !el.animate) return { finished: Promise.resolve(), cancel() {} };
    if (reduced()) frames = [{ opacity: frames[0].opacity ?? 1 }, { opacity: frames[frames.length - 1].opacity ?? 1 }];
    const opts = { duration: typeof d === 'number' ? d * scale() : t(d), easing: EASE[ease] || ease, delay: delay * scale(), fill };
    if (composite) opts.composite = composite;
    return el.animate(frames, opts);
  }

  // 挪位置：先记下旧位置，改完布局后让每个元素从旧位置平滑移到新位置（瀑布流让位、列表删行后合拢都用它）
  function flip(getEls, mutate, { d = 'layout', ease = 'layout', key = el => el.dataset.key } = {}) {
    const first = new Map(getEls().map(el => [key(el), el.getBoundingClientRect()]));
    mutate();
    getEls().forEach(el => {
      const a = first.get(key(el));
      if (!a) { animate(el, [{ opacity: 0, transform: 'scale(.96)' }, { opacity: 1, transform: 'none' }], { d: 'swap', ease: 'out' }); return; }
      const b = el.getBoundingClientRect();
      const dx = a.left - b.left, dy = a.top - b.top, sx = a.width / (b.width || 1), sy = a.height / (b.height || 1);
      if (Math.abs(dx) < .5 && Math.abs(dy) < .5 && Math.abs(sx - 1) < .01) return;
      animate(el, [{ transformOrigin: 'top left', transform: `translate(${dx}px, ${dy}px) scale(${sx}, ${sy})` }, { transformOrigin: 'top left', transform: 'none' }], { d, ease });
    });
  }

  // 换内容：旧的往一个方向淡出，新的从另一边淡入（dir = 1 表示新内容在下方，所以往上换）
  function swap(box, newEl, dir = 0) {
    const old = [...box.children];
    const dy = dir * 12;
    old.forEach(o => {
      o.style.position = 'absolute'; o.style.inset = '0 0 auto 0'; o.style.pointerEvents = 'none';
      animate(o, [{ opacity: 1, transform: 'none' }, { opacity: 0, transform: `translateY(${-dy}px)` }], { d: 'swap', ease: 'out', fill: 'forwards' }).finished.then(() => o.remove());
    });
    box.append(newEl);
    animate(newEl, [{ opacity: 0, transform: `translateY(${dy}px)` }, { opacity: 1, transform: 'none' }], { d: 'swap', ease: 'out' });
  }

  // 庆祝：标星、放进分类、入库完成时轻轻弹一下
  const celebrate = el => animate(el, [{ transform: 'scale(1)' }, { transform: 'scale(1.28)', offset: .4 }, { transform: 'scale(.96)', offset: .7 }, { transform: 'scale(1)' }], { d: 'celebrate', ease: 'out' });

  // 数字翻动：计数变化时旧数字往上走、新数字从下面上来
  function roll(el, text) {
    text = String(text);
    if (!el || el.textContent === text) return;
    if (reduced()) { el.textContent = text; return; }
    animate(el, [{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'translateY(-6px)' }], { d: 80, ease: 'in' }).finished.then(() => {
      el.textContent = text;
      animate(el, [{ opacity: 0, transform: 'translateY(6px)' }, { opacity: 1, transform: 'none' }], { d: 'control', ease: 'control' });
    });
  }

  // 飞入：固定定位的元素飞向目标位置并缩小消失（拖放松手、卡片飞进分类）
  function flyTo(el, target, { scaleTo = .3, d = 'control' } = {}) {
    const a = el.getBoundingClientRect();
    const tx = target.left + target.width / 2 - (a.left + a.width / 2), ty = target.top + target.height / 2 - (a.top + a.height / 2);
    return animate(el, [{ transform: 'none', opacity: 1 }, { transform: `translate(${tx}px, ${ty}px) scale(${scaleTo})`, opacity: 0 }], { d, ease: 'layout', fill: 'forwards' }).finished;
  }

  // 布局过渡期间每一帧执行（用来在列表变窄时把点中的那一行钉在原处）
  function during(ms, fn) {
    const end = performance.now() + ms * scale() + 60;
    const tick = now => { fn(); if (now < end) requestAnimationFrame(tick); };
    requestAnimationFrame(tick);
  }

  // 滚到某处：和布局一样的临界阻尼弹簧（起步柔和、前 0.1 秒走约三成、不回弹，约半秒停稳），不管多远都是这么久；中途自己滚一下滚轮就停下交给你
  function scrollTo(sc, top) {
    top = Math.max(0, Math.min(top, sc.scrollHeight - sc.clientHeight));
    const token = sc._mo = {};
    if (reduced()) { sc.scrollTop = top; return Promise.resolve(); }
    const from = sc.scrollTop, w = 12 / scale(), end = .65 * scale(), t0 = performance.now();
    sc.addEventListener('wheel', () => { if (sc._mo === token) sc._mo = null; }, { once: true, passive: true });
    return new Promise(done => {
      const tick = now => {
        if (sc._mo !== token) return done();
        const t = (now - t0) / 1000;
        sc.scrollTop = t >= end ? top : from + (top - from) * (1 - (1 + w * t) * Math.exp(-w * t));
        if (t < end) requestAnimationFrame(tick); else { sc._mo = null; done(); }
      };
      requestAnimationFrame(tick);
    });
  }

  window.MO = { css, t, scale, reduced, EASE, animate, flip, swap, celebrate, roll, flyTo, during, scrollTo };
})();
