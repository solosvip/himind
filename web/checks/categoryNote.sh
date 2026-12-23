# 网页检查：分类说明（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；快速决策和技能第 05 张）。
# 右键分类「分类说明」，贴着那一行弹出一个能写几行的框：写收什么、不收什么，AI 自动归类时照着看。
# 「完成」、⌘↩、点别处都存，「取消」和 Esc 不要这回改的；没存成时字还在框里；全删空了就是没有说明。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__cn = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const label = (el) => el.querySelector('.nav-row-label')?.textContent ?? '';
  const row = (name) => $$('.sb-cat[data-sort]').find((r) => label(r) === name);
  const cat = (name) => F().categories.find((c) => c.name === name);
  const pane = () => $('.panel:not([data-leaving]) .note-panel');
  const field = () => pane()?.querySelector('textarea');
  const button = (text) => [...(pane()?.querySelectorAll('button') ?? [])].find((b) => b.textContent === text);
  const choose = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name)?.click();
  const rightClick = (name) => {
    const r = row(name).getBoundingClientRect();
    row(name).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 60, clientY: r.top + 10 }));
  };
  const sent = () => F().sent.filter((m) => m.type === 'request' && m.path === '/v1/categories/note').length;
  const hint = () => pane()?.querySelector('.note-panel-foot > span')?.textContent ?? '';
  // 贴着这一行下面、整块在窗口里
  const fits = (name) => {
    const p = S.box(pane().closest('.panel')), r = S.box(row(name));
    return p.top >= r.bottom - 1 && p.top <= r.bottom + 12 && p.left >= 0 && p.right <= innerWidth && p.bottom <= innerHeight;
  };
  // 按钮和框右边对齐；标题、框里的字、小字左边在一条竖线上
  const lined = () => {
    const inner = (el) => S.box(el).left + parseFloat(getComputedStyle(el).paddingLeft);
    const lefts = [field(), pane().querySelector('.note-panel-h'), pane().querySelector('.note-panel-foot > span')].map(inner);
    return Math.abs(S.box(field()).right - S.box(button('完成')).right) < 0.5 && Math.max(...lefts) - Math.min(...lefts) < 0.5;
  };
  const elsewhere = () => document.body.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, clientX: 900, clientY: 500 }));
  const failed = () => $$('.toast').some((t) => t.textContent.includes('保存分类说明失败'));
  // 一下填满（一个个打 260 个字太慢）
  const fill = (text) => {
    Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set.call(field(), text);
    field().dispatchEvent(new Event('input', { bubbles: true }));
  };
  // 拼音打到一半按的 Esc：有的浏览器写着 isComposing，WebKit 只有按键编号是 229
  const pinyinEsc = (how) => field().dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true, ...how }));
  return { row, cat, pane, field, button, choose, rightClick, sent, hint, fits, lined, elsewhere, failed, fill, pinyinEsc };
})();
JS
)" >/dev/null
N="window.__cn"
open_note() {
  ab eval "$N.rightClick('写作方法')" >/dev/null
  expect "$1：右键菜单出来" "document.querySelectorAll('.menu:not([data-leaving]) .menu-item').length > 0"
  ab eval "$N.choose('分类说明')" >/dev/null
  expect "$1：「分类说明」打开" "!!$N.field()"
}

open_note "没写过"
expect "贴着「写作方法」那一行弹出来，整块在窗口里；标题、框里的字、小字左边对齐，按钮和框右边对齐" "$N.fits('写作方法') && $N.lined()"
check "框是空的，光标已经在里面，不用先点一下；小字写着给谁看" "$N.field().value === '' && document.activeElement === $N.field() && $N.hint() === 'AI 自动归类时参照'"
ab keyboard type "收怎么写的" >/dev/null
ab press Enter >/dev/null
ab keyboard type "不收写好的文章" >/dev/null
check "回车是换行，不是存了关掉（防：写第二句时一按回车就没了）" "!!$N.field() && $N.field().value === '收怎么写的\n不收写好的文章'"
ab eval "$N.button('完成').click()" >/dev/null
expect "点「完成」：收起，后台记下这两行" "!$N.pane() && $N.cat('写作方法').note === '收怎么写的\n不收写好的文章'"

open_note "写过的"
check "写过的原样在框里" "$N.field().value === '收怎么写的\n不收写好的文章'"
ab eval "window.__cn_sent = $N.sent(); $N.button('完成').click()" >/dev/null
expect "什么都没改点「完成」：收起，不叫后台" "!$N.pane() && $N.sent() === window.__cn_sent"

open_note "改一半不要了"
ab keyboard type "乱写的" >/dev/null
check "光标停在写过的末尾，接着往下写（防：打开接着写，字插到了最前面）" "$N.field().value === '收怎么写的\n不收写好的文章乱写的'"
ab eval "$N.pinyinEsc({ isComposing: true }); $N.pinyinEsc({ keyCode: 229 })" >/dev/null
ab wait 400 >/dev/null
check "拼音打到一半按 Esc 是取消拼音：框还开着，没存（防：面板关了，还把写一半的存进去）" \
  "!!$N.field() && $N.field().value.endsWith('乱写的') && $N.sent() === window.__cn_sent"
ab press Escape >/dev/null
expect "Esc：收起，这回改的不要（防：按 Esc 反而存了）" "!$N.pane() && $N.sent() === window.__cn_sent && !$N.cat('写作方法').note.includes('乱写的')"
open_note "点取消"
ab keyboard type "乱写的" >/dev/null
ab eval "$N.button('取消').click()" >/dev/null
expect "「取消」也是不要" "!$N.pane() && $N.sent() === window.__cn_sent && !$N.cat('写作方法').note.includes('乱写的')"

open_note "点别处"
ab eval "$N.field().select()" >/dev/null
ab keyboard type "只收方法" >/dev/null
ab eval "$N.elsewhere()" >/dev/null
expect "写完直接点别处：存下了（防：写了一段，点一下别的地方全没了）" "!$N.pane() && $N.cat('写作方法').note === '只收方法'"

open_note "切去别的应用"
ab keyboard type "，不收成品" >/dev/null
ab eval "window.dispatchEvent(new Event('blur'))" >/dev/null
expect "写到一半切去别的应用：框收起，写的存下了（防：去别处查个词回来，写的全没了）" "!$N.pane() && $N.cat('写作方法').note === '只收方法，不收成品'"

open_note "没存成"
ab eval "$N.field().select()" >/dev/null
ab keyboard type "后台没开时写的" >/dev/null
ab eval "window.__fakeShell.setOnline(false); $N.button('完成').click()" >/dev/null
expect "没存成：提示条说了，框还开着、字还在（防：没存上却收起来，写的字丢了）" \
  "$N.failed() && $N.field()?.value === '后台没开时写的' && $N.cat('写作方法').note === '只收方法，不收成品'"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
ab press Meta+Enter >/dev/null
expect "后台回来了按 ⌘↩：存下、收起" "!$N.pane() && $N.cat('写作方法').note === '后台没开时写的'"

open_note "没存完就点别处"
ab keyboard type "，再补一句" >/dev/null
ab eval "window.__cn_sent = $N.sent(); $N.button('完成').click(); $N.elsewhere(); $N.rightClick('AI 工具')" >/dev/null
expect "点了「完成」马上点别处、又开了别的菜单：只存一遍（防：关的时候又存一回）" \
  "!$N.pane() && $N.cat('写作方法').note === '后台没开时写的，再补一句' && $N.sent() === window.__cn_sent + 1"
check "存完不去关新开的那个菜单" "document.querySelectorAll('.menu:not([data-leaving]) .menu-item').length > 0"
ab press Escape >/dev/null

open_note "写得很长"
ab eval "$N.fill('字'.repeat(260))" >/dev/null
expect "快写满时小字换成还能写几个" "$N.hint() === '还可输入 40 字'"
check "写多了在框里滚，面板不变高、不出窗口" "$N.field().scrollHeight > $N.field().clientHeight && $N.fits('写作方法')"
ab eval "$N.field().select()" >/dev/null
ab press Backspace >/dev/null
ab eval "$N.button('完成').click()" >/dev/null
expect "全删空点「完成」：这个分类没有说明了" "!$N.pane() && !('note' in $N.cat('写作方法'))"
