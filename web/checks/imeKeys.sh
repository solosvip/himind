# 网页检查：拼音打到一半按的 ↩、Esc（browserCheck.sh 拼进来跑，待定第 142 张；自己开页，单独一串）。
# himind 窗口用的 WebKit 先说「拼完了」再送来上屏、取消拼音的那一下按键：isComposing 已经是 false，按键编号还是 229。
# 照这样送一下（ime）：改分类名、搜索面板、⌘K、窗口本身（Esc 退一层）、设置的搜索框、设置里的弹出窗口都当没按；
# 平常按的照旧（存、关、清空）。各处都用 parts 的 isComposing（composing.test.ts 守着没有直接看属性的）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
# 装上送那一下的小工具（整页重开以后再装一回）
install_ime() {
  ab eval "window.__ime = (el, key) => { const e = new KeyboardEvent('keydown', { key, code: key, bubbles: true, cancelable: true }); \
    Object.defineProperty(e, 'keyCode', { get: () => 229 }); (el ?? document.body).dispatchEvent(e); return true; }" >/dev/null
}
open_shell ""
install_ime
ime="window.__ime"
# 照 React 认的那样改输入框的值
typein="((el, text) => { Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text); \
  el.dispatchEvent(new Event('input', { bubbles: true })); return true; })"
# 送完那一下等一会儿再看：真按了的话，存、关这些要过一下才显出来
after() { ab eval "$ime($1, '$2')" >/dev/null; sleep 0.3; }

# —— 改分类名（侧栏的「＋」新建、「重命名」是同一个输入框）
edit="document.querySelector('.sb-edit')"
ab eval "$S.\$('[data-new-category]').click()" >/dev/null
expect "点「分类」旁的「＋」：出来输入框，焦点在里面" "!!$edit && document.activeElement === $edit"
ab eval "$typein($edit, '读书')" >/dev/null
after $edit Enter
check "拼完按的 ↩：只是上屏，没建分类、输入框还在（防：拼音打到一半按回车，就把字母存成了分类名）" \
  "!!$edit && !window.__fakeShell.categories.some((c) => c.name === '读书')"
after $edit Escape
check "拼完按的 Esc：只是取消拼音，输入框和打的字都在（防：按 Esc 取消拼音，整个不建了）" "!!$edit && $edit.value === '读书'"
ab press Enter >/dev/null
# 等页面跳到新建的分类再往下：抢在它跳之前打开搜索面板，一跳面板就关了
expect "平常按 ↩：建好「读书」，页面到了这个分类" "!$edit && window.__fakeShell.categories.some((c) => c.name === '读书') && $S.title() === '读书'"

# —— 搜索面板
search="document.querySelector('.search-panel .search-input')"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyF', key: 'f', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "⌘F 打开搜索面板，焦点在框里" "!!$search && document.activeElement === $search"
title=$(ab eval "$S.title()")
ab eval "$typein($search, 'zhong')" >/dev/null
after $search Enter
check "拼完按的 ↩：不算搜，面板还开着（防：拼音上屏那一下就拿半截字母搜了）" "!!$search && $S.title() === $title"
after $search Escape
check "拼完按的 Esc：面板还开着、字还在（防：取消拼音把搜索面板关了）" "!!$search && $search.value === 'zhong'"
ab press Escape >/dev/null
expect "平常按 Esc：关掉" "!$search"

# —— ⌘K
palette="document.querySelector('.command-palette .command-input')"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "⌘K 打开面板，焦点在框里" "!!$palette && document.activeElement === $palette"
ab eval "$typein($palette, 'she')" >/dev/null
after $palette Escape
check "拼完按的 Esc：面板还开着（防：取消拼音把 ⌘K 关了）" "!!$palette && $palette.value === 'she'"
after $palette Enter
check "拼完按的 ↩：不执行亮着的那一项，面板还开着（防：拼音上屏那一下就去做了别的事）" "!!$palette && $S.title() === $title"
ab press Escape >/dev/null
expect "平常按 Esc：关掉" "!$palette"

# —— 窗口本身：详情开着时 Esc 是关详情（建好的分类是空的，先回全部推文）
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "回到全部推文" "$S.rows().length > 0"
ab eval "$S.rows()[0].click()" >/dev/null
expect "点第一条：详情开着" "$S.detail() !== 'none'"
after document.body Escape
check "拼完按的 Esc 落到窗口上：详情还开着（防：在详情里的框中取消拼音，连详情一起关了）" "$S.detail() !== 'none'"
ab eval "$S.press('Escape')" >/dev/null
expect "平常按 Esc：关上详情" "$S.detail() === 'none'"
no_page_errors "拼音：窗口"

# —— 设置：侧栏的搜索框、弹出窗口
open_settings_page
install_ime
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
find="document.querySelector('.set-nav .search-field input')"
expect "打开设置" "!!$find"
ab eval "$find.focus(); $typein($find, 'beifen')" >/dev/null
after $find Escape
check "设置的搜索框里拼完按的 Esc：字还在、还在设置里（防：取消拼音把打的字清空了，或者退出了设置）" "$find?.value === 'beifen' && !!$T.\$('.set-nav')"
ab eval "$find.focus()" >/dev/null
ab press Escape >/dev/null
expect "平常按 Esc：清空" "$find.value === ''"
ab eval "$T.tab('备份').click()" >/dev/null
expect "备份页：还没设密码" "$T.row('备份密码')?.querySelector('button')?.textContent === '设置密码'"
ab eval "$T.row('备份密码').querySelector('button').click()" >/dev/null
pw="document.querySelector('.sheet input[type=password]')"
expect "点「设置密码」：弹出窗口，两个密码框" "document.querySelectorAll('.sheet input[type=password]').length === 2"
# 两遍都输好、勾上抄下来了：这时真按 ↩ 就设好了
ab eval "document.querySelectorAll('.sheet input[type=password]').forEach((one) => $typein(one, 'correct horse')); \
  document.querySelector('.sheet .set-check').click(); $pw.focus()" >/dev/null
expect "都填好了：「设置密码」能点" "[...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '设置密码')?.disabled === false"
after $pw Escape
check "弹出窗口里拼完按的 Esc：窗口还开着、字还在（防：取消拼音把整个窗口关了，打的全没了）" "!!$pw && $pw.value === 'correct horse'"
after $pw Enter
check "弹出窗口里拼完按的 ↩：没设上，窗口还开着（防：拼音上屏那一下就按了「设置密码」）" "!!$pw && !window.__fakeShell.backup.password"
ab press Escape >/dev/null
expect "平常按 Esc：关掉窗口，没设" "!document.querySelector('.sheet') && !window.__fakeShell.backup.password"
no_page_errors "拼音：设置"
