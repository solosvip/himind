# 网页检查：自己改 GitHub 项目的介绍和标签（GitHub这条线第 13 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 1 自己改：摊开表单、保存、改到一半点开别的、放弃先问、挑标签；2 重新生成的先看新旧两份再换；3 点标签回首页找、工具栏写第几个。
# 假后台照后台的样子记（fakeIntroWriting.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
edit_tools=$(cat <<'JS'
window.__pe = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const d = (sel) => S.$('.detail-pane .detail-body:not(.detail-ghost) ' + sel);
  const tile = (name) => S.$$('.home-tile').find((one) => one.querySelector('.project-name').textContent === name);
  const open = (name) => tile(name).click();
  const id = () => Number(S.$$('.home-tile').find((one) => one.hasAttribute('data-selected'))?.dataset.itemId);
  const intro = () => F.articles.get(id()).project.intro;
  const button = (text) => S.$$('.detail-pane .detail-body:not(.detail-ghost) button').find((one) => one.textContent.trim() === text);
  const part = (name) => d(`.intro-form-part[data-part=${name}]`);
  const field = (name) => part(name)?.querySelector('input, textarea');
  const type = (el, text) => {
    el.focus();
    const kind = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement : HTMLInputElement;
    Object.getOwnPropertyDescriptor(kind.prototype, 'value').set.call(el, text);
    el.dispatchEvent(new Event('input', { bubbles: true }));
  };
  const press = (key, more = {}) => document.activeElement.dispatchEvent(
    new KeyboardEvent('keydown', { key, code: key, bubbles: true, cancelable: true, ...more }));
  const tags = (name) => [...part(name).querySelectorAll('.tag[data-has-x] .tag-label')].map((one) => one.textContent).join();
  const picks = () => S.$$('.panel:not([data-leaving]) .pick-row, .float:not([data-leaving]) .pick-row');
  const pick = (name) => picks().find((one) => one.querySelector('.pick-name').textContent === name);
  const search = () => S.$('.pick-field input');
  const toast = () => S.$$('.toast:not([data-leaving]) .toast-message').at(-1)?.textContent ?? null;
  const sent = (path) => F.sent.filter((one) => one.path === '/v1/github/intros/' + path).map((one) => JSON.parse(one.body));
  const seat = () => S.$('.detail-pane .cap-seat > span')?.textContent ?? null;
  return { F, d, tile, open, id, intro, button, part, field, type, press, tags, picks, pick, search, toast, sent, seat };
})(); true
JS
)
E=window.__pe
open_edit() {
  open_shell "?sources=all&projects=60"
  ab eval "$edit_tools" >/dev/null
  ab eval "$S.\$('.sb-nav [data-source=github]').click()" >/dev/null
  expect "首页在（检查自己的准备）" "!!$E.tile('tidepool')"
  ab eval "$E.open('tidepool')" >/dev/null
  expect "点开一个有介绍的（检查自己的准备）" "$S.detail() === 'split' && !$S.animating() && !!$E.d('.project-intro') && !!$E.button('编辑介绍')"
}

if section 1 自己改; then
open_edit
ab eval "window.__was = $E.intro(); $E.button('编辑介绍').click()" >/dev/null
expect "在原处摊开表单：六样照现在的填好，焦点在一句话上；原来那几块收起来（防：同一段话摆两遍）" \
  "$E.field('line')?.value === window.__was.line && $E.field('abilities').value.split('\\n').length === window.__was.abilities.length \
  && $E.tags('tags') === window.__was.tags.join() && document.activeElement === $E.field('line') && !$E.d('.project-intro') && !$E.d('.project-detail-line')"
ab eval "$E.press('Escape')" >/dev/null
expect "没改就按 Esc：直接收起来，详情还开着（防：想退出编辑，整个详情关了）" "!$E.d('.intro-form') && $S.detail() === 'split' && !!$E.d('.project-intro')"
ab eval "$E.button('编辑介绍').click()" >/dev/null
expect "再摊开（检查自己的准备）" "!!$E.field('line')"
ab eval "$E.type($E.field('line'), ' ')" >/dev/null
ab eval "$E.button('保存').click()" >/dev/null
expect "一句话空着保存：写清要填，没发出去" "$E.d('.intro-form-problem')?.textContent === '请填写一句话介绍' && $E.sent('edit').length === 0"
ab eval "$E.type($E.field('line'), '自己写的一句话'); $E.type($E.field('scenes'), '出差路上\\n\\n 开会以前 ')" >/dev/null
ab eval "$E.open('nightshift')" >/dev/null
expect "改到一半点开别的：那个照常看" "$E.d('.project-detail-name')?.textContent === 'nightshift' && !$S.animating() && !$E.d('.intro-form')"
ab eval "$E.open('tidepool')" >/dev/null
expect "回来：改了一半的还在（防：点错一下，写了半天的没了）" "$E.field('line')?.value === '自己写的一句话' && $E.field('scenes').value.includes('开会以前')"

# 标签
ab eval "$E.part('tags').querySelector('[data-add]').click()" >/dev/null
expect "点「添加」：现有的勾着，用得多的在前、写着几个项目用" "$E.pick('知识库问答')?.dataset.state === 'on' && $E.pick('开发工具')?.dataset.state === 'off' \
  && Number($E.picks()[0].querySelector('.pick-n').textContent) > 0"
ab eval "$E.pick('开发工具').click(); $E.type($E.search(), '出差用')" >/dev/null
expect "打一个没有的：能新建" "!!$E.pick('新建标签「出差用」')"
ab eval "$E.pick('新建标签「出差用」').click()" >/dev/null
expect "勾的、新建的都到表单里了" "$E.tags('tags') === '知识库问答,本地 AI,开发工具,出差用'"
ab eval "$E.type($E.search(), ''); $E.pick('设计素材').click()" >/dev/null
expect "满四个：再勾不上，说清先去掉一个（防：悄悄挤掉一个，或者保存时才说）" \
  "$E.toast() === '用途标签最多 4 个，请先移除一个' && $E.pick('设计素材').dataset.state === 'off' && $E.tags('tags').split(',').length === 4"
ab eval "$E.press('Escape')" >/dev/null
expect "Esc 只关小面板，表单还在" "$E.picks().length === 0 && !!$E.d('.intro-form')"
ab eval "[...$E.part('tags').querySelectorAll('.tag-x')][1].click()" >/dev/null
expect "× 去掉一个" "$E.tags('tags') === '知识库问答,开发工具,出差用'"

ab eval "$E.field('line').focus(); $E.press('Enter', { metaKey: true })" >/dev/null
expect "⌘↩ 保存：详情马上是新的，写着哪几样是自己改的（防：存上了还闪一下旧的，或者看不出 AI 会不会盖掉）" \
  "!$E.d('.intro-form') && $E.d('.project-detail-line')?.textContent === '自己写的一句话' \
  && $E.d('.project-intro-mine')?.textContent === '已自行修改，重新生成时保留：一句话介绍、什么时候用得上、用途标签'"
check "发出去的一行一条，空行和两头的空格不要；没动过的几样原样带着" \
  "(() => { const [one] = $E.sent('edit'); return $E.sent('edit').length === 1 && one.scenes.join() === '出差路上,开会以前' && one.about === window.__was.about \
  && one.tags.join() === '知识库问答,开发工具,出差用' && one.tech.join() === window.__was.tech.join() && !('release' in one); })()"
ab eval "$E.button('编辑介绍').click()" >/dev/null
expect "再打开：改过的几样写着重新生成时保留，没改过的不写" "$E.part('line')?.innerText.includes('重新生成时保留') && !$E.part('about').innerText.includes('保留')"
ab eval "[...$E.part('line').querySelectorAll('button')].find((one) => one.textContent === '不再保留').click()" >/dev/null
expect "点「不再保留」：说以后可以替换，能改回来" "$E.part('line').innerText.includes('重新生成时可替换') && $E.part('line').querySelector('button').textContent === '保留'"
ab eval "$E.button('取消').click()" >/dev/null
expect "改过没保存就取消：先问一句" "$S.\$('.confirm')?.innerText.includes('放弃未保存的修改')"
ab eval "$S.\$\$('.confirm button').find((one) => one.textContent === '继续编辑').click()" >/dev/null
expect "「继续编辑」：还在原处" "!!$E.d('.intro-form') && !$S.\$('.confirm-backdrop:not([data-leaving])')"
ab eval "$E.button('保存').click()" >/dev/null
expect "保存：那一样不再写着保留，字没变" "$E.d('.project-intro-mine')?.textContent === '已自行修改，重新生成时保留：什么时候用得上、用途标签' \
  && $E.d('.project-detail-line').textContent === '自己写的一句话' && $E.sent('edit').at(-1).release.join() === 'line'"
no_page_errors "编辑介绍：自己改"
fi

if section 2 先看再换; then
open_edit
ab eval "$E.F.ai.uses.projectIntro = 'm00000001'; $E.F.articles.get($E.id()).project.intro.edited = ['line']; \
  $E.F.setOnline(false); $E.F.setOnline(true)" >/dev/null
expect "自己改过一句话的（检查自己的准备）" "$E.d('.project-intro-mine')?.textContent.endsWith('一句话介绍')"
again() {
  ab eval "$S.\$('.detail-pane .tb [aria-label=\"更多\"]').click()" >/dev/null
  expect "菜单开了（检查自己的准备）" "$S.\$\$('.menu:not([data-leaving]) .menu-item').some((one) => one.textContent.includes('生成中文介绍'))"
  ab eval "window.__was = $E.intro(); $S.\$\$('.menu:not([data-leaving]) .menu-item').find((one) => one.textContent.includes('生成中文介绍')).click()" >/dev/null
}
again
expect "写好了：摆出新旧两份，不一样的才列，自己改过的那样不列、写着保持不变" \
  "$E.d('.intro-draft')?.innerText.includes('已自行修改的内容保持不变：一句话介绍') \
  && [...$E.d('.intro-draft').querySelectorAll('h3')].map((one) => one.textContent).join() === '是什么,能做什么,什么时候用得上,怎么用上,别人会怎么叫它,用途标签,技术标签' \
  || $E.d('.intro-draft')?.innerText"
check "这时原来的介绍一个字没变" "$E.d('.project-intro-about').textContent === window.__was.about && $E.intro() === window.__was"
ab eval "$E.button('保留现有介绍').click()" >/dev/null
expect "「保留现有介绍」：那一块收走，一个字不变" "!$E.d('.intro-draft') && $E.d('.project-intro-about').textContent === window.__was.about && $E.intro() === window.__was"
again
expect "再写一份（检查自己的准备）" "!!$E.button('使用新介绍')"
ab eval "$E.button('使用新介绍').click()" >/dev/null
expect "「使用新介绍」：换上了，自己改的那一句还在（防：AI 把用户改的盖掉）" \
  "!$E.d('.intro-draft') && $E.d('.project-intro')?.innerText.includes('一句命令开灯') && $E.d('.project-detail-line').textContent === window.__was.line"
ab eval "$S.\$('.detail-pane .tb [aria-label=\"更多\"]').click()" >/dev/null
expect "「更多」里也有「编辑介绍」" "$S.\$\$('.menu:not([data-leaving]) .menu-item').some((one) => one.textContent.includes('编辑介绍'))"
ab eval "$S.\$\$('.menu:not([data-leaving]) .menu-item').find((one) => one.textContent.includes('编辑介绍')).click()" >/dev/null
expect "点它：摊开表单" "!!$E.d('.intro-form')"
no_page_errors "编辑介绍：先看再换"
fi

if section 3 标签和第几个; then
open_edit
place="$S.\$\$('.home-tile:not([data-leaving])').find((one) => one.hasAttribute('data-selected')).getAttribute('aria-posinset')"
expect "工具栏写着第几个、一共几个" "$E.seat() === $place + ' / 60'"
ab eval "window.__at = Number($place); $S.\$('.cap-seat [aria-label=\"下一个\"]').click()" >/dev/null
expect "点下一个：开下一个，数跟着走" "$E.seat() === (window.__at + 1) + ' / 60' && Number($place) === window.__at + 1 \
  && $E.d('.project-detail-name')?.textContent !== 'tidepool'"
ab eval "$S.\$('.cap-seat [aria-label=\"上一个\"]').click()" >/dev/null
expect "点上一个：回来" "$E.seat() === window.__at + ' / 60' && $E.d('.project-detail-name')?.textContent === 'tidepool' && !$S.animating()"
ab eval "[...$E.d('.project-intro-tags').querySelectorAll('button')].find((one) => one.textContent === '本地 AI').click()" >/dev/null
expect "点一个标签：回到首页找它，详情收起来，剩下的都带着这个标签（防：标签看着能点，点了没用）" \
  "$S.\$('.home-find-input').value === '本地 AI' && $S.detail() === 'none' && $E.tile('tidepool') \
  && $S.\$\$('.home-tile:not([data-leaving])').length < 60"
ab eval "$E.open('tidepool')" >/dev/null
expect "从找到的里面点开：第几个照找到的数" "$E.seat() === $place + ' / ' + $S.\$('.home-find-count').dataset.count"
no_page_errors "编辑介绍：标签和第几个"
fi
