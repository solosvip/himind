# 网页检查：图片有自己的一套分类（图片页第 02 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 左边：在「图片」里只列图片的，别的来源照旧共用一套；新建建在正在看的这一套里，两套里可以同名。
# 放进：小面板只列这一条能放的；全部来源的结果里几条用的不是同一套时说要分开放。
# 换来源：共用一套的之间，正看着的分类跟着走；和图片之间换，到新来源的全部。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all&photos=12"
ab eval "$(cat <<'JS'
window.__sets = (() => {
  const S = window.__shell, F = window.__fakeShell, { $, $$ } = S;
  const rows = () => $$('.sb-cat[data-sort]');
  const label = (el) => el.querySelector('.nav-row-label')?.textContent ?? '';
  const names = () => rows().map(label).join('、');
  const row = (name) => rows().find((one) => label(one) === name);
  const count = (name) => row(name)?.querySelector('.nav-row-count')?.textContent ?? '';
  const go = (source) => $(`.sb-nav [data-source="${source}"]`).click();
  const shared = () => F.categories.filter((one) => !one.source).map((one) => one.name).join('、');
  const same = () => shared().split('、')[0];
  const picks = () => $$('.panel .pick-name').map((one) => one.textContent).join('、');
  const pick = (name) => $$('.panel .pick-row').find((one) => one.querySelector('.pick-name').textContent === name).click();
  const press = (code, key, metaKey = false) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey, bubbles: true, cancelable: true }));
  const type = (el, text) => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text);
    el.dispatchEvent(new Event('input', { bubbles: true }));
  };
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const menu = (name) => {
    const at = { bubbles: true, cancelable: true, clientX: 90, clientY: S.box(row(name)).top + 10 };
    row(name).dispatchEvent(new MouseEvent('contextmenu', at));
  };
  const choose = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name)?.click();
  const hint = () => $('.panel textarea')?.placeholder ?? '';
  const list = (id) => (F.items.find((one) => one.id === id).categories ?? []).map((n) => F.categories.find((one) => one.id === n));
  return { names, row, count, go, shared, same, picks, pick, press, type, toasts, menu, choose, hint, list };
})();
JS
)" >/dev/null
K=window.__sets
own='界面、海报、插画、照片、图表、字体'

expect "X 左边是共用的那一套，没有图片的（防：一升级，推文下面多出六个空分类）" "$K.names() === $K.shared() && $K.names().length > 0 || $K.names()"
ab eval "$K.go('image')" >/dev/null
expect "图片左边只有图片自己的几个（防：一堆给推文用的分类，全是空的）" "$S.title() === '全部图片' && $K.names() === '$own' || $S.title() + $K.names()"
ab eval "$S.\$('.photo-tile [aria-label=\"放进分类\"]').click()" >/dev/null
expect "放进分类的小面板也只列这几个" "$K.picks() === '$own' || $K.picks()"
ab eval "window.__photo = Number($S.\$('.photo-tile').dataset.itemId); $K.pick('海报')" >/dev/null
expect "勾「海报」：这张放进去了，左边「海报」是 1" \
  "$K.count('海报') === '1' && $K.list(window.__photo).map((one) => one.name + one.source).join() === '海报image' || JSON.stringify($K.list(window.__photo))"
ab press Escape >/dev/null
expect "收起小面板" "!$S.\$('.panel')"

ab eval "$S.\$('[data-new-category]').click()" >/dev/null
expect "点「＋」出来一行输入框" "!!$S.\$('.sb-edit')"
ab eval "$K.type($S.\$('.sb-edit'), $K.same())" >/dev/null
ab press Enter >/dev/null
expect "在图片里新建一个和推文那边同名的：建得成，去看它，只在图片这一套里多出来" \
  "$K.names() === '$own、' + $K.same() && $S.title() === $K.same() && window.__fakeShell.categories.at(-1).source === 'image' || $K.names()"
ab eval "$K.menu($K.same())" >/dev/null
expect "右键它，菜单出来" "!!$S.\$('.menu:not([data-leaving]) .menu-item')"
ab eval "$K.choose('分类说明')" >/dev/null
expect "图片的分类说明，框里提示写画面（防：照推文那样写「不收什么」，图片认不得）" "$K.hint() === '收哪些画面，几样之间用顿号隔开' || $K.hint()"
ab press Escape >/dev/null
expect "收起说明" "!$S.\$('.panel')"
ab eval "$K.go('x')" >/dev/null
expect "从图片的一个分类点 X：到全部推文，左边还是原来那几个（防：右边空着说「没有这个分类」）" \
  "$S.title() === '全部推文' && $K.names() === $K.shared() || $S.title()"

ab eval "$K.row($K.same()).querySelector('.nav-row').click()" >/dev/null
expect "看 X 的一个分类" "$S.title() === $K.same()"
ab eval "$K.go('wechat')" >/dev/null
expect "点公众号：还是这个分类（它们共用一套）" \
  "$S.title() === $K.same() && $K.names() === $K.shared() && !!$S.\$('.sb-nav [data-source=wechat][aria-current]') || $S.title()"
ab eval "$K.go('image')" >/dev/null
expect "点图片：到全部图片" "$S.title() === '全部图片' || $S.title()"

# —— 全部来源一起搜，几条用的不是同一套
ab eval "window.__fakeShell.items.find((one) => one.id === window.__photo).lead = '对照用的一张'; \
  window.__fakeShell.add({ authorHandle: 'sets_check', lead: '对照用的一条推文' }); $K.press('KeyF', 'f', true)" >/dev/null
expect "搜索面板开了" "!!$S.\$('.search-panel .search-input')"
ab press Backspace >/dev/null
ab eval "$K.type($S.\$('.search-panel .search-input'), '对照用的')" >/dev/null
expect "没有来源胶囊，框里是要搜的字" "!$S.\$('.search-panel .search-chip') && $S.\$('.search-panel .search-input').value === '对照用的'"
ab press Enter >/dev/null
expect "搜出一张图、一条推文" "$S.title().endsWith('全部来源') && $S.rows().length === 2 || $S.title() + $S.rows().length"
ab eval "document.activeElement.blur(); $K.press('KeyA', 'a', true)" >/dev/null
expect "两条都选上" "$S.title() === '已选 2 条' || $S.title()"
ab eval "$K.press('KeyT', 't')" >/dev/null
expect "两条一起放进分类：不开小面板，说要分开放（防：放进去报错，或者只放了一条）" \
  "!$S.\$('.panel') && $K.toasts().includes('图片和 GitHub 有单独的分类，请与其他来源的内容分开放入') || JSON.stringify($K.toasts())"
no_page_errors "各有一套的分类"
