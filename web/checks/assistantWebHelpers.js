// 助手上网查那一份检查（assistantWeb.sh）用的小工具：在底下的框里说一句、看最后一句答话、报告右边那一列。
window.__aw = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const open = () => S.$('.askbar').hasAttribute('data-open'), busy = () => S.$('.askbar').hasAttribute('data-busy');
  const say = (text) => {
    const input = S.$('.askbar input');
    // 展开着时 ⌘J 是收起来
    if (open()) input.focus();
    else window.dispatchEvent(new KeyboardEvent('keydown', { key: 'j', code: 'KeyJ', metaKey: true, bubbles: true, cancelable: true }));
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, text);
    input.dispatchEvent(new Event('input', { bubbles: true }));
    const enter = new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true });
    setTimeout(() => input.dispatchEvent(enter), 60);
  };
  const said = () => S.$$('.ask-said'), last = () => said().at(-1), count = () => said().length;
  /** 框里、灰字里现在写着什么 */
  const shown = () => S.$('.askbar').textContent + S.$('.askbar input').placeholder;
  const refs = () => [...last().querySelectorAll('.ask-ref')], cites = () => [...last().querySelectorAll('button.ask-cite')];
  const words = (row, name) => [row.querySelector(name).textContent, row.querySelector('small').textContent].join('｜');
  const told = () => refs().map((row) => words(row, '.ask-ref-title')).join();
  const copy = () => last().querySelector('.ask-acts [aria-label=复制]'), opened = () => S.sentLast('open')?.url ?? null;
  const copyLeft = () => {
    const range = document.createRange();
    range.selectNodeContents(last().querySelector('.ask-ai p'));
    return copy().querySelector('svg').getBoundingClientRect().left - range.getBoundingClientRect().left;
  };
  const isDraft = () => {
    const text = S.sentLast('copy')?.text ?? '';
    return text.startsWith('纸船下水\n周末折了三只纸船') && text.endsWith('\n\n- 纸要厚一点\n- 船底压两遍') && !/[#*]/.test(text);
  };
  // 编的头一份报告里加一处网上的
  const cite = () => {
    const report = F.reports.list[0], block = report.blocks.find((one) => one.kind === 'text');
    const page = { key: 'w3', group: 'web', kind: 'web', title: '纸船下水试验记录', note: 'paperboat.example', url: 'https://paperboat.example/water?id=1' };
    report.sources = [...report.sources, page];
    block.text += '网上也有人这么说[[w3|漂了四十分钟]]。';
  };
  const reports = () => S.$$('.rp-list-page .rp-row'), beside = () => S.$$('.detail-rest:not([inert]) .rp-source');
  const heads = () => S.$$('.detail-rest h3').map((one) => one.textContent), source = () => words(beside().at(-1), 'b');
  return { S, F, open, busy, say, last, count, shown, refs, cites, told, copy, copyLeft, isDraft, opened, cite, reports, beside, heads, source };
})();
true;
