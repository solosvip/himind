// 看助手改知识库的一处用的小工具（assistantKnowledge.sh）：点着一句、跟助手说一句，改过的几个字、旁边那张小卡写着什么。之后的式子用 window.__kd 里的函数。
window.__kd = (() => {
  const S = window.__shell, F = window.__fakeShell, box = (el) => el.getBoundingClientRect(), text = (el) => el?.textContent.trim() ?? null;
  const key = (at, name, more = {}) => at.dispatchEvent(new KeyboardEvent('keydown', { key: name, code: name, bubbles: true, cancelable: true, ...more }));
  const type = (input, words) => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, words);
    input.dispatchEvent(new Event('input', { bubbles: true }));
  };

  /** 正文里写着那一句的几处，看得见的；几个编号写在一起的也认 */
  const says = (id) => S.$$(`.tp-art .tp-say[data-claim~="${id}"]`).filter((one) => one.checkVisibility());
  const pick = (id) => {
    const [one] = says(id);
    one.scrollIntoView({ block: 'center' });
    one.click();
  };
  /** 各节都打开 */
  const unfold = () => S.$('.tp-rest button').click();
  const topic = () => text(S.$('.tp-art h1'));

  /** 改过的几个字：划掉的、新写的 */
  const line = () => S.$('.tp-redline'), was = () => text(line()?.querySelector('s')), now = () => text(line()?.querySelector('ins'));
  const card = () => S.$('.tp-note .ed-said'), title = () => text(card()?.querySelector('h4'));
  const acts = () => [...(card()?.querySelectorAll('.ed-said-acts button') ?? [])], buttons = () => acts().map(text).join();
  const press = (name) => acts().find((one) => text(one) === name).click();
  /** 小卡下面还列着平常的依据没有 */
  const proof = () => !!S.$('.tp-proof > :not(.tp-note)');
  /** 牵过去的线，头上和小卡题目的正中差多少 */
  const wired = () => {
    const dot = box(S.$('.tp-thread circle')), head = box(card().querySelector('h4'));
    return Math.abs(dot.top + dot.height / 2 - head.top - head.height / 2);
  };
  /** 一栏时小卡左右两边空得差多少 */
  const even = () => {
    const around = box(S.$('.tp-proof')), mine = box(card());
    return Math.abs(mine.left - around.left - (around.right - mine.right));
  };
  const still = () => !S.animating() && !S.$('.tp[data-arriving]');

  // 底下的框
  const bar = () => S.$('.askbar'), input = () => S.$('.askbar input'), hints = () => S.$$('.askbar-others [role=option]').map(text).join();
  const told = () => [input().placeholder, text(S.$('.askbar-undo'))].filter(Boolean).join(' ');
  const say = (words) => {
    if (bar().matches('[data-open]')) input().focus();
    else key(window, 'j', { code: 'KeyJ', metaKey: true });
    type(input(), words);
  };
  const send = () => key(input(), 'Enter'), place = () => F.assistant.places.at(-1) ?? {};
  const back = () => key(window, '[', { code: 'BracketLeft', metaKey: true });

  // 标注
  const field = () => S.$('.ed-said .ed-note input'), redone = () => S.$$('.ed-said .ed-note[data-done]').map(text).join();
  const write = (words) => {
    type(field(), words);
    key(field(), 'Enter');
  };

  // 改了好几处的那一批；按存入顺序看
  const rows = () => S.$$('.ed-own li').map((one) => text(one.querySelector('b'))), open = (at) => S.$$('.ed-own .ed-open')[at].click();
  const steps = () => S.$$('.tp-dock-row button'), step = (n) => steps()[n - 1].click();
  const stepping = () => text(steps().find((one) => one.getAttribute('aria-checked') === 'true'));

  const prompts = () => {
    S.$('.sb-nav [data-prompts]').click();
    setTimeout(() => S.$('.prompt-pic [data-face]').click(), 600);
  };
  return {
    S, F, box, says, pick, unfold, topic, line, was, now, card, title, buttons, press, proof, wired, even, still, bar, hints, told, say, send, place, back,
    field, redone, write, rows, open, step, stepping, prompts,
  };
})();
