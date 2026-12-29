// 选题写没写过用的小工具（knowledgeIdeas.sh）：画着哪几条、两处写的数、状态那一栏写着什么、小面板、右下角最新那句话。
window.__ideas = (() => {
  const q = (css, root = document) => root.querySelector(css);
  const all = (css, root = document) => [...root.querySelectorAll(css)];
  const text = (el) => el?.innerText.replace(/\s+/g, ' ').trim() ?? '';
  /** 正在淡出的那张是一份复制品，不算 */
  const cards = () => all('.kb-pi:not([data-leaving])');
  const toast = () => all('.toast:not([data-leaving])').at(-1);
  const panel = () => q('.panel:not([data-leaving]) .idea-panel');
  return {
    q, all, cards, toast, panel,
    keys: () => cards().map((el) => el.dataset.cardKey),
    /** 左栏那一行、标题后面，各写着几个 */
    counts: () => ['[data-kb-row=d0000000004] .nav-row-count', '.list-pane .tb-count'].map((css) => text(q(css)) || '没有').join(' '),
    /** 第 i 条的状态那一栏、发布那一栏 */
    state: (i = 0) => text(q('.kb-idea', cards()[i])),
    link: (i = 0) => text(q('.kb-idea-link', cards()[i])),
    button: (i = 0) => q('.kb-idea-state', cards()[i]),
    /** 第 i 条的题目在窗口里多高的地方 */
    top: (i) => Math.round(q('.kb-pi-open b', cards()[i]).getBoundingClientRect().top),
    /** 小面板里的三行，挑到的那行、打着勾的那行 */
    rows: () => all('.idea-choice').map((row) => text(q('button', row)) + (row.dataset.hi ? '‹' : '') + (q('[aria-checked=true]', row) ? '✓' : '')).join(' '),
    choose: (name) => all('.idea-choice button').find((one) => text(one) === name).click(),
    field: () => q('.idea-choice input'),
    /** 工具栏右上角切到哪一种 */
    show: (name) => all('.segmented-option').find((one) => text(one) === name).click(),
    said: () => text(toast() && q('.toast-message', toast())),
    act: () => q('.toast-action', toast()),
    roll: () => { const s = q('.kb-lib-scroll'); s.scrollTop = s.scrollHeight; return Math.round(s.scrollTop); },
    colour: (i) => getComputedStyle(q('.kb-pi-open b', cards()[i])).color,
  };
})();
