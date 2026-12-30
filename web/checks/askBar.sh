# 网页检查：底下的框（助手第 04 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell 和 $S）。
# 停在哪、开着往上长、边打边列、↑↓ 和回车（1）；拖走、换页和重开还在、拖回去吸住（2）；碰到提示条、滚到底、GitHub 首页打字、图片铺开时怎么让（3）。
# 条件胶囊、搜到的那一页在 searchPanel.sh、searchAll.sh；知识库几页停在哪在 knowledge*.sh；主题页收成一颗圆在 knowledgeSteps.sh。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
bar_tools=$(cat <<'JS'
window.__ab = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const bar = () => S.$('.askbar'), on = () => bar().hasAttribute('data-on'), input = () => bar().querySelector('input');
  const box = (el) => {
    const r = el.getBoundingClientRect();
    return { x: r.left, y: r.top, w: r.width, h: r.height, right: r.right, bottom: r.bottom, mid: r.left + r.width / 2 };
  };
  // 现在停在哪：左、上、宽、高
  const at = () => { const { x, y, w, h } = box(bar()); return [x, y, w, h].map(Math.round).join(' '); };
  const type = (text) => { Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input(), text);
    input().dispatchEvent(new Event('input', { bubbles: true })); };
  const press = (key) => input().dispatchEvent(new KeyboardEvent('keydown', { key, code: key, bubbles: true, cancelable: true }));
  const rows = () => S.$$('.askbar[data-on] .askbar-list[aria-label="搜索结果"] .askbar-row');
  const name = (row) => row?.querySelector('b').textContent ?? null, where = (row) => row.querySelector('.askbar-where').textContent.split(' · ')[0];
  const hi = () => name(S.$('.askbar[data-on] .askbar-row[data-hi]'));
  const does = () => S.$('.askbar-does')?.textContent ?? null, none = () => S.$('.askbar[data-on] .askbar-none')?.textContent ?? null;
  const page = () => S.$('.list-pane');
  // 左边放大镜的正中：按住它拖
  const grip = () => { const b = box(S.$('.askbar-grip')); return Math.round(b.mid) + ' ' + Math.round(b.y + b.h / 2); };
  const kept = () => localStorage.getItem('himind.askbar');
  const go = (source) => S.$('.sb-nav [data-source="' + source + '"]').click();
  const apart = (a, b) => a.right <= b.x || b.right <= a.x || a.bottom <= b.y || b.bottom <= a.y;
  return { bar, on, input, box, at, type, press, rows, name, where, hi, does, none, page, grip, kept, go, apart, F };
})();
true
JS
)
B=window.__ab
# 打开一页，装上小工具；$1 是页面参数
open_bar() {
  open_shell "$1"
  ab eval "$bar_tools" >/dev/null
  expect "（框在，停稳了）" "!!$B.bar() && !$B.on() && $S.rows().length > 0 && !$S.animating()"
}
# 按 ⇧⌘F 打开，打 $1
ask_all() {
  ab eval "$S.ask(true)" >/dev/null
  expect "（框打开了）" "$B.on() && document.activeElement === $B.input()"
  ab eval "$B.type('$1')" >/dev/null
}

if section 1 停在哪、边打边列; then
open_bar "?sources=all&prompts=30"
check "收着：340 × 44，停在列表这一栏正中，离底边 22（防：开着详情时停到两栏的缝上）" \
  "(() => { const b = $B.box($B.bar()), p = $B.box($B.page()); return b.w === $S.px('--ask-w') && b.h === $S.px('--h-ask') && Math.abs(b.mid - p.mid) <= 1
    && innerHeight - b.bottom === $S.px('--ask-bottom') || JSON.stringify([b, p]); })()"
ab eval "window.__was = $B.box($B.bar()); window.__sent = window.__fakeShell.sent.length; $S.ask(true)" >/dev/null
expect "⇧⌘F：在原地变宽到 600 或离这一栏两边各 24，底边不动，光标在里面" \
  "(() => { const b = $B.box($B.bar()), p = $B.box($B.page()), wide = Math.min($S.px('--ask-w-on'), p.w - 48);
    return document.activeElement === $B.input() && Math.abs(b.w - wide) <= 1 && Math.abs(b.mid - window.__was.mid) <= 1
      && b.bottom === window.__was.bottom || JSON.stringify([b, p]); })()"
check "还没打字：回车没有事可做，右边那颗按不动" "$B.does() === '' && $S.\$('.askbar-go').disabled && $B.rows().length === 0"
ab eval "$B.type('的')" >/dev/null
expect "打一个字，不用回车就列出来：主题、收藏、提示词都在，最多五行（防：要按了回车才知道有没有）" \
  "(() => { const from = $B.rows().map($B.where);
    return from.length === 5 && from[0] === '知识库' && from.at(-1) === '图片提示词' && from.filter((one) => one === 'X').length === 3 || from.join(); })()"
expect "往上长，底边不动；搜的字标黄（防：往下长，出了窗口）" \
  "(() => { const b = $B.box($B.bar());
    return b.bottom === window.__was.bottom && b.h > 250 && b.y > 70 && $B.rows().every((row) => !!row.querySelector('mark')) || JSON.stringify(b); })()"
expect "右边写回车会做什么、一共几条，和那一页的一样多" "$B.does() === '列出全部 ' + $B.F.items.filter((one) => !one.trashed
  && (one.lead + '\n' + (one.author_name ?? '') + '\n@' + one.author_handle).includes('的')).length + ' 条' || $B.does()"
# 开着的那条过一会儿自己标已读（/v1/items/mark），不算
check "打字不问 AI：只读，知识库只按字找（防：每打一个字花一回钱）" \
  "(() => { const bad = window.__fakeShell.sent.slice(window.__sent).filter((one) => one.type === 'request' && one.path !== '/v1/items/mark'
    && (one.method !== 'GET'
    || (one.path.startsWith('/v1/knowledge/find') && !one.path.includes('words=1')) || one.path.includes('/assistant')));
    return !bad.length || JSON.stringify(bad); })()"
check "开着的时候没先挑着哪一行（防：打完字回车，开了一条没想开的）" "$B.hi() === null"
# 一个键一步：第二下要看到头一下的结果
ab eval "$B.press('ArrowDown')" >/dev/null
expect "↓ 挑着头一行，右边改写成「打开」" "$B.hi() === $B.name($B.rows()[0]) && $B.does() === '打开'"
ab eval "$B.press('ArrowDown')" >/dev/null
expect "再 ↓ 到第二行" "$B.hi() === $B.name($B.rows()[1])"
ab eval "window.__pick = $B.hi(); $B.press('Enter')" >/dev/null
expect "回车打开这条收藏：框收起来，列表是搜到的那一页，开着的就是它（防：只到了那一页，还要自己再找一遍）" \
  "!$B.on() && $S.title() === '搜索「的」 · 全部来源' && !!$S.selected()?.textContent.includes(window.__pick.slice(0, 8)) || $S.title()"
ab eval "$S.navKey('back')" >/dev/null
expect "「‹」退回刚才那一页" "$S.title() === '全部推文'"
ask_all 的
expect "（又列出来了）" "$B.rows().length === 5"
ab eval "$B.rows()[0].click()" >/dev/null
expect "点一个主题：到它那一页（防：只有收藏点得开）" "!$B.on() && !!$S.\$('.tp-art h1')"
ask_all 海
expect "只有提示词里有：回车写着去提示词" "$B.does() === '在提示词中查看' && $B.rows().length === 1 || $B.does()"
ab eval "$B.press('Enter')" >/dev/null
expect "回车：到提示词页，那里也搜着这个字（防：说找到了，去的是空的一页）" \
  "!$B.on() && !!$S.\$('.prompt-wall') && $S.\$('.list-pane .search-field input')?.value === '海'"
ask_all 咖啡
expect "收藏里没有、知识库里有：回车写着去知识库" "$B.does() === '在知识库中查看' || $B.does()"
ab eval "$B.press('Enter')" >/dev/null
expect "回车：到知识库找到的那一页（防：去了一页空的收藏）" "!$B.on() && $S.title() === '搜索「咖啡」' && !!$S.\$('.kb-fd')"
ask_all zqxj
expect "哪儿都没有：当场说没有（防：空着，不知道是没有还是没找完）" "$B.none() === '没有匹配的内容'"
ab eval "$B.type('')" >/dev/null
expect "删空了：不再说没有，也没列着东西" "$B.none() === null && $B.rows().length === 0"
ab eval "$B.go('x')" >/dev/null
expect "（到 X）" "$S.title() === '全部推文'"
ab eval "$S.ask()" >/dev/null
expect "⌘F：放着「X」这一颗" "$B.on() && $S.\$('.askbar-chip')?.textContent === 'X'"
ab eval "$B.press('Enter')" >/dev/null
check "只放着来源、没打字：回车不动（防：回车一下，到了和眼前一样的一页）" "$B.on() && $S.title() === '全部推文' && $B.does() === ''"
no_page_errors "底下的框：停在哪、边打边列"
fi

if section 2 拖走再拖回来; then
# 按住放大镜拖：横着、竖着各挪多少
pull() {
  local xy=$(ab eval "$B.grip()")
  xy=(${=xy//\"/})
  ab mouse move $xy >/dev/null; ab mouse down >/dev/null
  ab mouse move $(( xy[1] + $1 / 2 )) $(( xy[2] + $2 / 2 )) >/dev/null
  ab mouse move $(( xy[1] + $1 )) $(( xy[2] + $2 )) >/dev/null; ab mouse up >/dev/null
}
open_bar "?sources=all"
ab eval "window.__home = $B.box($B.bar())" >/dev/null
pull 260 -180
expect "按住放大镜拖：跟着走，松手停在那里，还是收着的（防：拖一下当成点开了）" \
  "(() => { const b = $B.box($B.bar()), w = window.__home;
    return !$B.on() && Math.abs(b.x - w.x - 260) <= 1 && Math.abs(b.y - w.y + 180) <= 1 || JSON.stringify([b, w]); })()"
ab eval "window.__there = $B.at(); $B.go('reddit')" >/dev/null
expect "换一页：还停在拖到的地方" "$S.title() !== '全部推文' && !$S.animating() && $B.at() === window.__there || $B.at()"
there=$(ab eval "$B.at()")
open_bar "?sources=all"
expect "整页重开：还在那里（防：每回打开都要重新拖）" "$B.at() === $there || $B.at()"
pull 3000 3000
expect "往窗口外面拖：整个留在窗口里（防：拖出去就再也找不回来）" \
  "(() => { const b = $B.box($B.bar()); return b.right <= innerWidth && b.bottom <= innerHeight && b.x > innerWidth / 2 || JSON.stringify(b); })()"
ab eval "$S.ask(true)" >/dev/null
expect "停在角上点开：也整个在窗口里" "(() => { const b = $B.box($B.bar());
  return $B.on() && b.w === $S.px('--ask-w-on') && b.right <= innerWidth && b.bottom <= innerHeight || JSON.stringify(b); })()"
ab eval "$B.press('Escape')" >/dev/null
expect "（收起来，停稳）" "!$B.on() && $B.box($B.bar()).w === $S.px('--ask-w')"
delta=$(ab eval "(() => { const b = $B.box($B.bar()), p = $B.box($B.page());
  return Math.round(p.mid - b.mid + 9) + ' ' + Math.round(innerHeight - $S.px('--ask-bottom') - b.bottom - 7); })()")
pull ${=delta//\"/}
expect "拖到平常那儿附近松手：吸回原来的地方，以后照旧跟着页面走（防：差几个点，永远对不齐）" \
  "(() => { const b = $B.box($B.bar()), p = $B.box($B.page());
    return Math.abs(b.mid - p.mid) <= 1 && innerHeight - b.bottom === $S.px('--ask-bottom') && $B.kept() === null || JSON.stringify([b, p, $B.kept()]); })()"
no_page_errors "底下的框：拖走再拖回来"
fi

if section 3 该让的时候让; then
ab set viewport 1000 800 >/dev/null
open_bar "?sources=all"
ab eval "$S.hit('KeyJ', 'j')" >/dev/null
expect "（选中一条）" "!!$S.selected()"
ab eval "$S.holdToasts(); window.dispatchEvent(new KeyboardEvent('keydown',
  { key: 'Backspace', code: 'Backspace', metaKey: true, bubbles: true, cancelable: true })); true" >/dev/null
expect "窗口窄，右下角的提示条碰得到框：抬到框上面，谁也不压谁" \
  "(() => { const one = $S.\$('.toast:not([data-leaving])'), b = $B.box($B.bar());
    return !!one && $B.apart($B.box(one), b) && $B.box(one).right <= innerWidth || JSON.stringify([one && $B.box(one), b]); })()"
ab set viewport 1440 900 >/dev/null
# 一屏一屏滚到底（还有没装进来的，到了再装）
for source in x reddit wechat file; do
  ab eval "$B.go('$source')" >/dev/null
  ab wait --fn "document.querySelectorAll('.list-pane [data-item-id]').length > 0 && !$S.animating()" >/dev/null 2>&1 || true
  ab eval "(async () => { const s = $S.\$('.list-pane .scroller'), wait = () => new Promise((done) => setTimeout(done, 120));
    for (let was = -1; was !== s.scrollTop;) { was = s.scrollTop; s.scrollTop = s.scrollHeight; await wait(); } })()" >/dev/null
  expect "$source 滚到底：最后一条整个露在框上面（防：最后一条被挡着、点不到）" "(() => {
    const all = $S.\$\$('.list-pane [data-item-id]').map((one) => $B.box(one).bottom), top = $B.box($B.bar()).y;
    return all.length > 0 && Math.max(...all) <= top || JSON.stringify([Math.max(...all), top]); })()"
done
no_page_errors "底下的框：提示条、滚到底"

open_shell "?sources=all&projects=30"
ab eval "$bar_tools; $B.go('github')" >/dev/null
expect "（GitHub 首页）" "!!$S.\$('.home-find-input') && $S.\$\$('.home-tile').length > 0"
ab eval "$S.\$('.home-find-input').focus()" >/dev/null
ab keyboard type er >/dev/null
expect "在 GitHub 首页的大框里打字：底下写按键提示，框让开（防：两样叠在一起）" \
  "$B.bar().hasAttribute('data-away') && getComputedStyle($B.bar()).visibility === 'hidden'"
ab eval "$S.ask(true)" >/dev/null
expect "这时按 ⇧⌘F：照样出来，光标在里面（防：按了没反应）" \
  "$B.on() && document.activeElement === $B.input() && getComputedStyle($B.bar()).visibility === 'visible'"
ab eval "$B.press('Escape')" >/dev/null
expect "收起来：大框里没在打字了，框在原处" "!$B.on() && !$B.bar().hasAttribute('data-away')"
no_page_errors "底下的框：GitHub 首页"

open_shell "?sources=all&photos=40"
ab eval "$bar_tools; $B.go('image')" >/dev/null
expect "（图片墙）" "$S.\$\$('.list-pane [data-item-id]').length > 4 && !$S.animating() && !$B.bar().hasAttribute('data-away')"
ab eval "$S.\$\$('.list-pane [data-item-id]')[2].click()" >/dev/null
expect "一张图铺开看着：框不在（防：压在图上）" "!!$S.\$('.photo-big') && $B.bar().hasAttribute('data-away')"
ab eval "$S.press('Escape')" >/dev/null
expect "收回墙上：框回来" "!$S.\$('.photo-big') && !$B.bar().hasAttribute('data-away')"
no_page_errors "底下的框：图片铺开"
fi
