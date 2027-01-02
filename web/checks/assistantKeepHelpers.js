// 看「存到知识库」怎么聊用的小工具（assistantKeep.sh）：说了什么、给了哪几句回话、点哪一句、写好的那一页。之后的式子用 window.__kp 里的函数。
window.__kp = (() => {
  const S = window.__shell, F = window.__fakeShell, text = (el) => el?.textContent.trim() ?? null, box = (el) => el.getBoundingClientRect();
  const key = (at, name, more = {}) => at.dispatchEvent(new KeyboardEvent('keydown', { key: name, code: name, bubbles: true, cancelable: true, ...more }));
  const bar = () => S.$('.askbar'), input = () => S.$('.askbar input'), busy = () => bar().hasAttribute('data-busy');
  const lines = () => F.assistant.talk, last = () => lines().at(-1);
  /** 最后一句在做哪一步、答了什么 */
  const doing = () => text(S.$('.ask-said:last-of-type .ask-doing')), told = () => text(S.$$('.ask-said .ask-ai').at(-1));
  /** 底下列着的几句回话 */
  const replies = () => S.$$('.ask-replies button').map(text).join();
  const reply = (words) => S.$$('.ask-replies button').find((one) => text(one) === words).click();
  const write = (words) => {
    input().focus();
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input(), words);
    input().dispatchEvent(new Event('input', { bubbles: true }));
  };
  const enter = () => key(input(), 'Enter');
  const topic = () => text(S.$('.tp-art h1')), turns = () => S.$$('.tp-chose > li');
  /** 一回的记录里，叫这个名字的那一行 */
  const noted = (name, at = 0) => text(
    [...(turns()[at]?.querySelectorAll('dl > div') ?? [])].find((one) => one.querySelector('dt').firstChild.textContent === name)?.querySelector('dd'),
  );
  /** 几句回话：不出边、不碰在一起、每一句都点得到，打字那一行没被挤出去 */
  const fits = () => {
    const around = box(bar()), all = S.$$('.ask-replies button'), wrong = [];
    for (const [n, one] of all.entries()) {
      const at = box(one), seen = document.elementFromPoint((at.left + at.right) / 2, (at.top + at.bottom) / 2);
      if (at.left < around.left || at.right > around.right + 0.5) wrong.push(`出边：${text(one)}`);
      if (!one.contains(seen)) wrong.push(`点不到：${text(one)}`);
      if (one.scrollWidth > one.clientWidth + 1) wrong.push(`字没露全：${text(one)}`);
      const next = all[n + 1] && box(all[n + 1]);
      if (next && at.bottom > next.top && at.right > next.left && at.left < next.right) wrong.push(`碰在一起：${text(one)}`);
    }
    if (!all.length) wrong.push('一句都没有');
    if (box(input()).bottom > innerHeight || box(input()).width < 60) wrong.push('打字那一行出了屏');
    return wrong.join('；') || true;
  };
  return { S, F, text, key, bar, input, busy, lines, last, doing, told, replies, reply, write, enter, topic, turns, noted, fits };
})();
