// 看「存到知识库」助手摆出来的一屏用的小工具（assistantKeep.sh）：点哪一样、现在摆着哪几样、交出去那颗按钮写什么、写好的那一页。之后的式子用 window.__kp 里的函数。
window.__kp = (() => {
  const S = window.__shell, F = window.__fakeShell, text = (el) => el?.textContent.trim() ?? null, box = (el) => el.getBoundingClientRect();
  const key = (at, name, more = {}) => at.dispatchEvent(new KeyboardEvent('keydown', { key: name, code: name, bubbles: true, cancelable: true, ...more }));
  const bar = () => S.$('.askbar'), input = () => S.$('.askbar input'), busy = () => bar().hasAttribute('data-busy');
  const form = () => S.$('.ask-form');
  /** 一块一块：胶囊那两行按名字，别的按是哪一种 */
  const row = (name) => S.$(`.ask-label[aria-label="${name}"]`), block = (kind) => S.$(`.ask-form section[data-kind="${kind}"]`);
  const tags = (name) => [...row(name).querySelectorAll('.ask-tags [aria-pressed]')];
  /** 标着的几个 */
  const marked = (name) => tags(name).filter((one) => one.getAttribute('aria-pressed') === 'true').map(text).join();
  const tag = (name, word) => tags(name).find((one) => text(one) === word).click();
  /** 在「＋」里挑一个没列出来的 */
  const add = (name) => row(name).querySelector('.ask-tags > :last-child').click();
  const menu = (word) => S.$$('.menu:not([data-leaving]) .menu-item').find((one) => text(one.querySelector('.menu-name')) === word).click();
  /** 勾着的前面带 ✓，推荐的后面带「荐」 */
  const choices = () => [...block('choices').querySelectorAll('.ask-pick')].map((one) =>
    (one.getAttribute('aria-checked') === 'true' ? '✓' : '') + text(one.querySelector('b')) + (one.querySelector('.ask-pick-tip') ? '荐' : ''));
  const choose = (n) => block('choices').querySelectorAll('.ask-pick')[n].click();
  const items = () => [...(block('items')?.querySelectorAll('.ask-pick') ?? [])].map((one) =>
    (one.getAttribute('aria-checked') === 'true' ? '✓' : '') + text(one.querySelector('b > span:not(.icon)')));
  const item = (n) => block('items').querySelectorAll('.ask-pick')[n].click();
  const gaps = () => [...(block('gaps')?.querySelectorAll('.ask-gap') ?? [])].map(text), pages = () => S.$$('.ask-form .ask-page b').map(text).join();
  const send = () => S.$('.askbar-send'), lines = () => F.assistant.talk, last = () => lines().at(-1);
  const write = (words) => {
    input().focus();
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input(), words);
    input().dispatchEvent(new Event('input', { bubbles: true }));
  };
  const enter = () => key(input(), 'Enter');
  /** 第一条收藏现在的原因、分类 */
  const labels = () => { const one = F.items.find((it) => it.id === window.__id); return JSON.stringify([one.reasons ?? [], one.categories ?? []]); };
  const topic = () => text(S.$('.tp-art h1')), turns = () => S.$$('.tp-chose > li');
  /** 一回的选择里，叫这个名字的那一行 */
  const told = (name, at = 0) => text(
    [...(turns()[at]?.querySelectorAll('dl > div') ?? [])].find((one) => one.querySelector('dt').firstChild.textContent === name)?.querySelector('dd'),
  );
  /** 摆着的一屏：左右不用滚，每一行里的字不碰右边那颗，交出去的按钮看得见 */
  const fits = () => {
    const around = box(form()), wrong = [];
    let scroller = form();
    while (scroller && scroller.scrollHeight <= scroller.clientHeight + 1) scroller = scroller.parentElement;
    if (form().scrollWidth > form().clientWidth) wrong.push('左右要滚');
    for (const one of form().querySelectorAll('.ask-pick, .ask-tags > *, .ask-page, .ask-gap')) {
      if (box(one).right > around.right + 0.5) wrong.push(`出边：${text(one).slice(0, 12)}`);
    }
    for (const one of form().querySelectorAll('.ask-pick')) {
      const words = box(one.querySelector('.ask-pick-words')), tip = one.querySelector('.ask-pick-tip');
      if (tip && words.right > box(tip).left) wrong.push(`压着「推荐」：${text(one).slice(0, 12)}`);
    }
    const button = box(send()), seen = document.elementFromPoint((button.left + button.right) / 2, (button.top + button.bottom) / 2);
    if (!send().contains(seen)) wrong.push('交出去的按钮被挡住');
    if (button.bottom > innerHeight) wrong.push('按钮出了屏');
    return wrong.join('；') || true;
  };
  return {
    S, F, text, key, bar, input, busy, form, marked, tag, add, menu, choices, choose, items, item, gaps, pages,
    send, lines, last, write, enter, labels, topic, turns, told, fits,
  };
})();
