// 设置里向量模型、「语义搜索」选用哪个的检查用的小工具（vectorModels.sh，待定第 303 张；接在 aiModelsHelpers.js 后面）：之后的式子用 window.__vm 里的函数。
window.__vm = (() => {
  const { $, $$, menuItem, posted, fake } = window.__ai;
  const group = () => $('.settings [data-group="向量模型"]');
  const rows = () => $$('[data-model]', group());
  const lines = () => rows().map((r) => $('.set-label', r).textContent + '：' + $('.set-desc', r).textContent);
  const row = (feature) => $('.settings [data-row="' + feature + '"]');
  const picks = (feature) => $$('.select', row(feature));
  const open = (feature) => picks(feature)[0].click();
  const value = () => $('.select-value', row('语义搜索'))?.textContent;
  const desc = (feature) => $('.set-desc', row(feature))?.textContent;
  const confirm = () => $('.confirm:not([data-leaving])');
  const facts = () => $$('.facts-row', confirm()).map((r) => r.textContent).join('/');
  const answer = (which) => $('[data-answer=' + which + ']', confirm()).click();
  const heads = () => $$('.menu:not([data-leaving]) .menu-head').map((h) => h.textContent);
  const items = () => $$('.menu:not([data-leaving]) .menu-item').map((one) => one.textContent);
  const manage = () => $('[aria-label^="管理"]', rows()[0]).click();
  const uses = () => posted('/v1/ai/uses');
  const used = () => fake().uses.semanticSearch;
  const local = () => window.__fakeShell.local;
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const progress = () => $('.q-card .set-desc');
  const run = () => $('.q-card [data-act=run]');
  const schedule = () => $('.settings [data-group="什么时候处理"]');
  // 停住了、十分钟后再试
  const stop = (why) => Object.assign(local().queue, { stopped: why, until: new Date(Date.now() + 600000).toISOString() });
  return {
    group, rows, lines, row, picks, open, value, desc, confirm, facts, answer, heads, items, manage, uses, used, local,
    toasts, progress, run, schedule, stop, menuItem,
  };
})();
