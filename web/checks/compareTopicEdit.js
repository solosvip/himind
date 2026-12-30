// 截图对比用的一步（compareMain.sh 的「窗口-助手改过的一句」）：走进一个主题，点着一句跟助手说「这里写的不对」。每一步等要点的出来、页面走完再点。
void (async () => {
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  const there = async (css) => {
    while (!(document.querySelector(css) && !document.querySelector('.kb-walk'))) await wait(50);
    await wait(700);
    return document.querySelector(css);
  };
  window.__fakeShell.ai.uses.assistant = 'm00000002';
  (await there('.sb-nav [data-kb]')).click();
  (await there('.kt-trunk')).click();
  (await there('.kt-limb .kt-row:not([data-soft]):not(.kt-more)')).click();
  (await there('.tp-art .tp-say[data-claim~=sk3m7qz0005]')).click();
  await wait(300);
  const input = document.querySelector('.askbar input');
  input.focus();
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, '这里写的不对');
  input.dispatchEvent(new Event('input', { bubbles: true }));
  await wait(200);
  input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true }));
  window.__told = true;
})();
