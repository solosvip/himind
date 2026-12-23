// 设置「模型」「AI 功能」检查用的小工具（aiModels.sh，第 1 段第 22 张工单；照新原型 检查/AI模型一行写什么.js 改写）：之后的式子用 window.__ai 里的函数。
window.__ai = (() => {
  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
  const box = (el) => el.getBoundingClientRect();
  const fake = () => window.__fakeShell.ai;
  const rows = () => $$('.settings [data-group="接口模型"] [data-model]');
  const row = (name) => rows().find((r) => $('.set-label', r).textContent === name);
  const desc = (name) => $('.set-desc', row(name))?.textContent;
  const descs = () => rows().map((r) => $('.set-desc', r).textContent);
  const names = () => rows().map((r) => $('.set-label', r).textContent);
  const add = () => $('.settings .set-add');
  const pick = () => $('.settings [data-row="翻译"] .select');
  const sheet = () => $('.sheet:not([data-leaving])');
  const field = (name) => $(`.sheet [data-field="${name}"] input`);
  const type = (name, value) => {
    const input = field(name);
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, value);
    input.dispatchEvent(new Event('input', { bubbles: true }));
  };
  const button = (text) => $$('.sheet .button').find((b) => b.textContent === text);
  const status = () => $('.sheet .set-form-status')?.textContent ?? '';
  const menuItem = (text) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.textContent.includes(text));
  const more = (name) => $('[aria-label^="管理"]', row(name)).click();
  const posted = (path) => fake().asked.filter((one) => one.path === path).map((one) => one.body);
  const last = () => [...document.querySelectorAll('.toast-message')].map((t) => t.textContent).at(-1) ?? '';
  const textLeft = (el) => {
    const range = document.createRange();
    range.selectNodeContents(el.lastChild);
    return Math.round(range.getBoundingClientRect().left);
  };
  const opacity = (el) => Number(getComputedStyle(el).opacity);
  return { $, $$, box, fake, rows, row, desc, descs, names, add, pick, sheet, field, type, button, status, menuItem, more, posted, last, textLeft, opacity };
})();
