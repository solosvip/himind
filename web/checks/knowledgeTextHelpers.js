// 知识库一页上的字和线（knowledgeText.sh；knowledgeKeys.sh 借 inks 量那一圈离字多远）：字压没压着字、写没写出边、有没有被切掉、
// 线从不从字上过。量的是浏览器真摆出来的位置，画布上的线看像素。之后的式子用 window.__text 里的函数。
window.__text = (() => {
  const q = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const SEEN = { opacityProperty: true, visibilityProperty: true };
  /** 底下浮着的：底下的框，主题页还有按存入顺序看的那一条，一个主题都没有时还有写着下一步的那一条 */
  const FOOT = '.askbar, .tp-dock, .kt-next';
  /** 自己带底、浮在页面上面的几层：页面上的字从它后面过，不算压着 */
  const LAYERS = `.tb, ${FOOT}, .kt-peek, .toast, .kb-full > header`;
  /** 能滚的几处 */
  const ROLLS = '.tp-scroll, .kb-lib-scroll, .kt-scroll, .kb-rc-side, .kb-fd-side, .scroller';
  /** 后台没开时顶上多一行字，这两处滚动区顶上有一截是淡没了的，高 --kb-lid（app 的 offlineNote.css） */
  const LIDS = '.tp-scroll, .kb-lib-scroll';
  /** 差一个像素以内不算：小数像素、字略宽过自己的字号 */
  const SLACK = 1;
  /** 线有粗细，字的四边也有一丝空：往里收这么多还碰着才算穿过去 */
  const LINE = 1.5;

  const page = () => q('.list-pane');
  const meet = (a, b) => ({
    left: Math.max(a.left, b.left), right: Math.min(a.right, b.right), top: Math.max(a.top, b.top), bottom: Math.min(a.bottom, b.bottom),
  });
  const solid = (r) => r.right - r.left > SLACK && r.bottom - r.top > SLACK;

  /** 一段字的每一行占多大一块；高只算一个字号，行高多出来的是空。竖写的横竖对调 */
  const runs = (node) => {
    const s = getComputedStyle(node.parentElement);
    const size = parseFloat(s.fontSize);
    const upright = s.writingMode.startsWith('vertical');
    // 全角括号靠外的半个字本来是空的，写着 data-wide 的拿负的外边距收掉了它（主题页的模板）：这半个不算字，收多了照样算压着
    const spare = node.parentElement.matches('[data-wide]') ? Math.min(size / 2, -parseFloat(s.marginLeft)) : 0;
    const range = new Range();
    range.selectNodeContents(node);
    return [...range.getClientRects()].filter((r) => r.width && r.height).map((r, i, lines) => {
      const [x, y] = [(r.left + r.right) / 2, (r.top + r.bottom) / 2];
      const [w, h] = upright ? [size, r.height] : [r.width, size];
      const [front, back] = [i ? 0 : spare, i < lines.length - 1 ? 0 : spare];
      return { left: x - w / 2 + front, right: x + w / 2 - back, top: y - h / 2, bottom: y + h / 2 };
    });
  };
  /** 遮罩从上往下、末尾一截全透明的（没展开的模板），那一截多高：里面的字看不见 */
  const clear = (mask) => parseFloat(/^linear-gradient\((?!to ).*rgba\(0, 0, 0, 0\) calc\(100% - ([\d.]+)px\)\)$/.exec(mask)?.[1] ?? 0);
  /** 会把里面的字切掉的一层：rolls 是能滚的，dots 是放不下写省略号的 */
  const cutOf = (el) => {
    const s = getComputedStyle(el);
    if (s.overflowX === 'visible' && s.overflowY === 'visible') return null;
    const box = el.getBoundingClientRect();
    const rolls = /auto|scroll/.test(s.overflowX + s.overflowY);
    const dots = s.textOverflow === 'ellipsis';
    const faded = s.maskImage !== 'none';
    return {
      el, rolls, dots, faded,
      left: box.left + (dots ? parseFloat(s.paddingLeft) : 0),
      right: box.right - (dots ? parseFloat(s.paddingRight) : 0),
      top: box.top + (el.matches(LIDS) ? parseFloat(s.getPropertyValue('--kb-lid')) || 0 : 0),
      bottom: box.bottom - (rolls ? 0 : clear(s.maskImage)),
    };
  };
  const cutsOver = (el, root, known) => {
    const out = [];
    for (let one = el; one && root.contains(one); one = one.parentElement) {
      if (!known.has(one)) known.set(one, cutOf(one));
      if (known.get(one)) out.push(known.get(one));
    }
    return out;
  };
  /** 一段字在 root 里真露出来的那几块 */
  const inks = (node, root) => {
    const cuts = cutsOver(node.parentElement, root, new Map());
    return runs(node).map((run) => cuts.reduce(meet, run)).filter(solid);
  };

  /** 这一块里看得见的每一行字。raw 是没切之前的，ink 是收掉省略的以后的，seen 是滚到眼前的那部分（没滚到就是空的） */
  const words = (root) => {
    const known = new Map();
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    const out = [];
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const el = node.parentElement;
      if (!node.nodeValue.trim() || !el.checkVisibility(SEEN)) continue;
      const cuts = cutsOver(el, root, known);
      const rolls = cuts.filter((one) => one.rolls);
      for (const raw of runs(node)) {
        const ink = cuts.filter((one) => !one.rolls).reduce(meet, raw);
        if (!solid(ink)) continue;
        const seen = rolls.reduce(meet, ink);
        const said = node.nodeValue.trim().slice(0, 12);
        out.push({ node, el, said, layer: el.closest(LAYERS), roll: rolls[0] ?? null, cuts, raw, ink, seen: solid(seen) ? seen : null });
      }
    }
    return out;
  };

  /** 在同一个滚动区里的整篇都比；不在一起的只比眼前看得到的 */
  const pressed = (list) => list.flatMap((a, i) => list.slice(i + 1).flatMap((b) => {
    if (a.layer !== b.layer || a.node === b.node) return [];
    const [p, r] = a.roll?.el === b.roll?.el ? [a.ink, b.ink] : [a.seen, b.seen];
    return p && r && solid(meet(p, r)) ? [`「${a.said}」压着「${b.said}」`] : [];
  }));
  const strayed = (list, root) => {
    const edge = root.getBoundingClientRect();
    return list.flatMap(({ said, ink, roll }) => {
      if (roll && roll.el.scrollWidth > roll.el.clientWidth + SLACK) return [];
      return ink.left < edge.left - SLACK || ink.right > edge.right + SLACK ? [`「${said}」写出了边`] : [];
    });
  };
  const trimmed = (list) => list.flatMap(({ said, raw, cuts }) => cuts.filter((one) => !one.rolls && !one.dots).flatMap((one) => {
    if (raw.right > one.right + SLACK || raw.left < one.left - SLACK) return [`「${said}」被切掉一截，没有省略号`];
    return raw.top < one.bottom - SLACK && raw.bottom > one.bottom + SLACK ? [`「${said}」只露出半行`] : [];
  }));
  /** 底下不淡出的页（知识树、最近更新），字不能躲在底下的框后面；没往下滚的时候，也不能躲在工具栏的标题和按钮后面 */
  const hidden = (list) => {
    const boxes = (css, root = page()) => all(css, root).filter((el) => el.checkVisibility(SEEN)).map((el) => el.getBoundingClientRect());
    const asks = boxes(FOOT, document);
    const bar = [...boxes('.tb .capsule, .tb .segmented, .tb .search-field'), ...list.filter((one) => one.layer?.matches('.tb')).map((one) => one.ink)];
    const under = (one, over) => over.some((box) => solid(meet(one.seen, box)));
    return list.filter((one) => !one.layer && one.seen).flatMap((one) => [
      ...(!one.roll?.faded && under(one, asks) ? [`「${one.said}」躲在底下的框后面`] : []),
      ...(!(one.roll?.el.scrollTop > 0) && under(one, bar) ? [`「${one.said}」躲在工具栏后面`] : []),
    ]);
  };

  /** 画着的线、叶子、小圈：沿着边每隔 3 像素取一点 */
  const outline = (el) => {
    const matrix = el.getScreenCTM();
    const points = [];
    if (matrix) for (let at = 0, long = el.getTotalLength(); at <= long; at += 3) points.push(el.getPointAtLength(at).matrixTransform(matrix));
    return points;
  };
  const drawn = (root) => all('svg', root).filter((svg) => !svg.closest('.icon, .tp-mark') && svg.checkVisibility(SEEN)).flatMap((svg) =>
    all('path, line, circle', svg).filter((el) => {
      const s = getComputedStyle(el);
      return !el.closest('defs, mask, clipPath') && el.checkVisibility(SEEN) && (s.stroke !== 'none' || s.fill !== 'none');
    }));
  const inside = (r, { x, y }) => x > r.left + LINE && x < r.right - LINE && y > r.top + LINE && y < r.bottom - LINE;
  const crossed = (list, lines) => lines.flatMap((line) => {
    const roll = line.closest(ROLLS);
    if (!roll) return [];
    // 顶上淡没了的那一截看不见，线从那儿过不算穿过上面浮着的字
    const view = cutOf(roll) ?? roll.getBoundingClientRect();
    const points = outline(line);
    return list.filter((one) => !one.layer).filter((one) => {
      if (one.roll?.el === roll) return points.some((point) => inside(one.ink, point));
      return one.seen && points.some((point) => inside(view, point) && inside(one.seen, point));
    }).map(({ said }) => `线（${line.getAttribute('class') ?? line.tagName}）从「${said}」上穿过去`);
  });
  /** 画布上的线：字那一块里有没有画上东西 */
  const smeared = (list, root) => all('canvas', root).filter((one) => one.width && one.checkVisibility(SEEN)).flatMap((canvas) => {
    const box = canvas.getBoundingClientRect();
    const near = list.filter((one) => !one.layer && solid(meet((one.roll?.el === canvas.closest(ROLLS) ? one.ink : one.seen) ?? {}, box)));
    if (!near.length || !box.width) return [];
    const { data, width, height } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height);
    const many = canvas.width / box.width;
    const hit = ({ ink }) => {
      let dots = 0;
      const [x1, x2] = [ink.left + LINE - box.left, ink.right - LINE - box.left].map((v) => Math.min(width, Math.max(0, Math.round(v * many))));
      const [y1, y2] = [ink.top + LINE - box.top, ink.bottom - LINE - box.top].map((v) => Math.min(height, Math.max(0, Math.round(v * many))));
      for (let y = y1; y < y2; y++) for (let x = x1; x < x2; x++) if (data[(y * width + x) * 4 + 3] > 40) dots++;
      return dots > 2;
    };
    return near.filter(hit).map(({ said }) => `画着的线从「${said}」上穿过去`);
  });

  /** 这一页上挑得出的全部毛病 */
  const faults = () => {
    const root = page();
    const list = words(root);
    const roll = q('.scroller', root);
    const more = roll.scrollHeight - roll.clientHeight;
    return [
      ...(more > SLACK ? [`整页多出 ${more} 像素，底下的框被挤出去`] : []),
      ...pressed(list), ...strayed(list, root), ...trimmed(list), ...hidden(list), ...crossed(list, drawn(root)), ...smeared(list, root),
    ];
  };
  /** 每一行字、底下的框在哪（不算后台没开那一行）：前后一样就是一个像素没动 */
  const places = () => {
    const at = (said, r) => `「${said}」在 ${[r.left, r.top].map((v) => Math.round(v * 10) / 10).join(' ')}`;
    const text = words(page()).filter((one) => !one.el.closest('.app-offline')).map((one) => at(one.said, one.raw));
    return [...all(FOOT).map((el) => at('底下的框', el.getBoundingClientRect())), ...text];
  };
  /** 两回之间挪了地方的 */
  const moved = (was, now) => was.filter((one) => !now.includes(one)).map((one, i) => `${one}，后来${now.filter((at) => !was.includes(at))[i] ?? '没了'}`);
  const frame = () => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
  /**
   * 列表照现在的宽排好了没有。窗口刚变宽变窄时它先等宽度停下来，那一会儿什么都不动，不等于停稳了。
   * 排好了：最右边那一列正好到右边的留白；一行一条、已经到了最宽的，宽就是最宽
   */
  const laid = () => all('.card-wall').every((wall) => {
    const set = (name) => parseFloat(getComputedStyle(wall).getPropertyValue(name)) || 0;
    const cards = all('[data-card-key]', wall);
    const right = Math.max(0, ...cards.map((el) => el.offsetLeft + el.offsetWidth));
    const widest = set('--wall-cols-max') === 1 && cards.every((el) => Math.abs(el.offsetWidth - set('--wall-col-max')) <= 1);
    return !cards.length || Math.abs(right + set('--wall-pad') - wall.clientWidth) <= 1 || (widest && right <= wall.clientWidth);
  });
  /** 等走动的过渡放完、字和线都停住（隔两帧看一回，连着三回一样）；最多两秒 */
  const settled = async () => {
    await document.fonts.ready;
    const now = () => [...places(), all('.list-pane svg path').length].join();
    for (let i = 0, same = 0, was = ''; i < 60 && same < 2; i++) {
      await frame();
      // 底下的框滑到位的最后一像素走得很慢，隔几帧看是一样的：等它放完
      const at = q('.kb-walk') || all(FOOT).some((el) => el.getAnimations().length) || !laid() ? '' : now();
      same = at && at === was ? same + 1 : 0;
      was = at;
    }
  };
  /** 挑出来的毛病一条没有是 true，有就把头几条写出来（check 没过时印的就是它） */
  const fine = (bad) => (bad.length ? `${bad.length} 处：${[...new Set(bad)].slice(0, 6).join('；')}` : true);
  /** 停稳了看这一页；往下还有的，滚到一半再看一遍 */
  const clean = async () => {
    await settled();
    const bad = faults();
    const roll = all(ROLLS, page()).find((el) => el.scrollHeight - el.clientHeight > 40);
    if (roll) {
      roll.scrollTop = (roll.scrollHeight - roll.clientHeight) / 2;
      await settled();
      bad.push(...faults().map((one) => `滚到一半，${one}`));
      roll.scrollTop = 0;
      await settled();
    }
    return fine(bad);
  };
  /** 主题页：点得着的每一处都点一遍（同一句写在表里、写在正文里算两处），每回换出来的依据、牵过去的线都看 */
  const eachClaim = async () => {
    const bad = [];
    for (const spot of new Set(all('.tp-art [data-claim]').map((el) => el.dataset.spot))) {
      const said = q(`.tp-art [data-claim][data-spot="${spot}"]`);
      said.click();
      await settled();
      if (q('.tp:not([data-columns="1"])') && !q('.tp-thread path')) bad.push(`点着「${said.textContent.slice(0, 10)}」没有牵线`);
      bad.push(...faults());
    }
    return fine(bad);
  };
  /**
   * 画着内容时后台断了。三种说法（平常断开、要去系统设置里允许、正在重新启动）各来一遍：那一行写得出来、不压着字和工具栏，底下的框整个露着；
   * 它来了、走了，别的一个像素不动。往下滚得动的页，滚下去一截再来一遍平常那种：滚到它跟前的字要先淡掉
   */
  const offline = async () => {
    const bad = [];
    const turn = async (online, how) => {
      window.__fakeShell.setOnline(online, how);
      await settled();
    };
    // 知识树在很矮的窗口里要往下滚才看得到底下的框，那不算
    const whole = () => ((ask) => !!ask && ask.top >= 0 && ask.bottom <= innerHeight)(q(FOOT)?.getBoundingClientRect());
    const round = async (how, name) => {
      await settled();
      const [before, shown] = [places(), whole()];
      await turn(false, how);
      const wrong = [
        !words(page()).some((one) => one.el.closest('.app-offline')) && '那一行没写出来',
        shown && !whole() && '底下的框没整个露着',
        ...moved(before, places()),
        ...faults(),
      ];
      await turn(true);
      wrong.push(q('.app-offline') && '后台回来以后那一行还在', ...moved(before, places()).map((one) => `后台回来以后${one}`));
      bad.push(...wrong.filter(Boolean).map((one) => `${name}，${one}`));
    };
    await round(undefined, '断了');
    await round('approval', '要允许');
    await round('restarting', '正在重新启动');
    const roll = q('.tp-scroll, .kb-lib-scroll');
    if (roll) {
      roll.scrollTop = 160;
      await round(undefined, '滚下去一截再断');
      roll.scrollTop = 0;
    }
    return fine(bad);
  };

  return { inks, clean, eachClaim, offline };
})();
