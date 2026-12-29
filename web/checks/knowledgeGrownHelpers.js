// 详情最底下那本书点开的小面板用的小工具（knowledgeGrown.sh）：列着什么、叶子和茎对不对得上、字压不压、面板摆在哪。
// 之后的式子用 window.__grown 里的函数；挑得出毛病的回一句写着差在哪的话，没有就回 true。
window.__grown = (() => {
  const q = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const box = (el) => el.getBoundingClientRect();
  const fine = (wrong) => wrong.length === 0 || wrong.join('；');
  const panel = () => q('.panel:not([data-leaving]) .grown');
  const book = () => q('.detail-pane .detail-body:not(.detail-ghost) .info-bar [data-act=kb]');
  /** 三段的灰标题 */
  const heads = () => all('.grown h3').map((one) => one.textContent).join('，');
  /** 几个主题：叫什么、写着几句、列着几句 */
  const topics = () => all('.grown-branch').map((one) => ({
    name: q('.grown-name span', one).textContent, said: q('.grown-count', one).textContent, shown: all('.grown-say', one).length,
  }));
  /** 没长上去的几句，字后面写着为什么 */
  const notes = () => all('.grown-left small').map((one) => one.textContent).join('，');
  const button = (label) => all('.grown button').find((one) => one.textContent.trim().startsWith(label));
  /** 一行里头一截字真占的地方 */
  const words = (el) => {
    const text = [...el.childNodes].find((one) => one.nodeType === Node.TEXT_NODE), all = new Range();
    all.selectNodeContents(text ?? el);
    return [...all.getClientRects()];
  };
  /** 茎从哪儿到哪儿（窗口里的高低），在左右哪儿 */
  const stem = (branch) => {
    const svg = q('.grown-stem', branch), d = svg.firstElementChild.getAttribute('d');
    if (!d) return null;
    const at = d.match(/-?[\d.]+/g).map(Number), top = box(svg).top, left = box(svg).left;
    return { x: left + at[0], from: top + at[1], to: top + at.at(-1) };
  };
  /** 一句一片叶子，长在茎上、字的左边，不压字；茎从主题那片叶子起，收在最后一片上（后面还收着几句的往下伸） */
  const leaves = () => fine(all('.grown-branch').flatMap((branch) => {
    const name = q('.grown-name span', branch).textContent, says = all('.grown-say', branch), at = stem(branch);
    if (!says.length) return at ? [`「${name}」收着，还画着一根茎`] : [];
    const wrong = says.flatMap((say) => {
      const leaf = box(q('.tp-mark', say)), first = words(say)[0], text = say.textContent.slice(0, 8);
      return [
        leaf.right > first.left - 2 && `「${text}」的叶子压着字`,
        (leaf.left > at.x + 1.5 || leaf.right < at.x - 1.5) && `「${text}」的叶子不在茎上`,
        (leaf.bottom < first.top || leaf.top > first.bottom) && `「${text}」的叶子不在头一行上`,
      ].filter(Boolean);
    });
    const root = box(q('.grown-leaf', branch)), last = says.at(-1), node = box(q('[data-node]', last)).top, more = q('.grown-more', branch);
    if (at.from < root.top || at.from > root.bottom || Math.abs(at.x - (root.left + root.width * 0.59)) > 1) wrong.push(`「${name}」的茎不从它那片叶子起`);
    if (more ? at.to < box(more).bottom - 2 : Math.abs(at.to - node) > 1) wrong.push(`「${name}」的茎${more ? '没往下伸' : '没收在最后一片上'}：差 ${Math.round(at.to - node)}`);
    return wrong;
  }));
  /** 灰标题、主题的叶子、别的内容的图标，左边一条线；几行字也一条线 */
  const lined = () => {
    const left = (els, of = (el) => box(el).left) => els.map(of), apart = (xs) => Math.max(...xs) - Math.min(...xs) > 1;
    const one = (name, xs) => (apart(xs) ? [`${name}差 ${xs.map((x) => x.toFixed(1)).join(' ')}`] : []);
    const text = (el) => words(el)[0].left;
    return fine([
      ...one('标题、叶子、图标', [...left(all('.grown h3'), text), ...left(all('.grown-leaf, .grown-other > .icon'))]),
      ...one('几行字', ['.grown-name span', '.grown-say', '.grown-left > *', '.grown-other > span:not(.icon)'].flatMap((name) => left(all(name), text))),
    ]);
  };
  /** 面板整个在窗口里，不盖着那本书，底下那排按钮看得见；里面不左右滑 */
  const placed = () => {
    const at = box(q('.panel:not([data-leaving])')), foot = box(q('.grown > footer')), list = q('.grown-list');
    return fine([
      (at.left < 0 || at.top < 0 || at.right > innerWidth || at.bottom > innerHeight)
        && `出了窗口：${[at.left, at.top, at.right, at.bottom].map(Math.round).join(' ')}`,
      at.bottom > box(book()).top + 0.5 && `盖着那本书 ${Math.round(at.bottom - box(book()).top)}`,
      foot.bottom > at.bottom + 0.5 && '底下那排按钮在面板外面',
      all('.grown > footer button').some((one) => box(one).right > foot.right + 0.5) && '按钮伸到面板外面',
      list.scrollWidth > list.clientWidth && '里面能左右滑',
    ].filter(Boolean));
  };
  return { q, all, panel, book, heads, topics, notes, button, stem, leaves, lined, placed };
})();
true;
