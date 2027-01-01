# 网页检查：底下的框（助手第 04、05 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell 和 $S）。
# 停在哪、开着往上长、边打边列、↑↓ 和回车（1）；拖走、换页和重开还在、拖回去吸住（2）；碰到提示条、滚到底、GitHub 首页打字、图片铺开时怎么让（3）；
# 说一句、选模型、答完打开那一条、走开了不拽、停下、没答成（4）；展开着：几条的小数字、接着说、新对话、以前的聊天、选中的字、自己滚过的不拽（5）；
# 拉高拉宽、记住多大、窗口变小（6）。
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
  const press = (key, more = {}) => input().dispatchEvent(new KeyboardEvent('keydown', { key, code: key, bubbles: true, cancelable: true, ...more }));
  const rows = () => S.$$('.askbar[data-on] .askbar-list[aria-label="搜索结果"] .askbar-row');
  const name = (row) => row?.querySelector('b').textContent ?? null, where = (row) => row.querySelector('.askbar-where').textContent.split(' · ')[0];
  const hi = () => name(S.$('.askbar[data-on] .askbar-row[data-hi]'));
  const does = () => S.$('.askbar-does')?.textContent ?? null, none = () => S.$('.askbar[data-on] .askbar-none')?.textContent ?? null;
  const page = () => S.$('.list-pane');
  // 左边图标的正中：按住它拖
  const grip = () => { const b = box(S.$('.askbar-grip')); return Math.round(b.mid) + ' ' + Math.round(b.y + b.h / 2); };
  const kept = () => localStorage.getItem('himind.askbar');
  const go = (source) => S.$('.sb-nav [data-source="' + source + '"]').click();
  const apart = (a, b) => a.right <= b.x || b.right <= a.x || a.bottom <= b.y || b.bottom <= a.y;
  // 和助手说话：⌘J；框里那句灰字；最末几行能点的（能说的几句、⌘↩ 那一种）；展开着的那段聊天；它指着的几条；页上标黄的字
  const call = () => window.dispatchEvent(new KeyboardEvent('keydown', { key: 'j', code: 'KeyJ', metaKey: true, bubbles: true, cancelable: true }));
  const grey = () => input().placeholder, busy = () => bar().hasAttribute('data-busy');
  const others = () => S.$$('.askbar[data-on] .askbar-others .askbar-row'), words = () => others().map((row) => row.querySelector('.askbar-words').textContent);
  const talk = () => S.$('.askbar[data-open] .ask-talk'), said = () => S.$$('.askbar[data-open] .ask-me p').map((one) => one.textContent);
  const refs = () => S.$$('.askbar[data-open] .ask-ref'), tool = (label) => S.$('.askbar[data-open] .ask-bar [aria-label="' + label + '"]');
  const lines = () => F.assistant.talk, last = () => lines().at(-1), opened = () => Number(S.selected()?.dataset.itemId ?? 0);
  const marked = () => [...(CSS.highlights.get('search-hit') ?? [])].map(String).join('');
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item'), head = () => S.$('.menu:not([data-leaving]) .menu-head')?.textContent ?? null;
  return { bar, on, input, box, at, type, press, rows, name, where, hi, does, none, page, grip, kept, go, apart, F,
    call, grey, busy, others, words, talk, said, refs, tool, lines, last, opened, marked, menu, head };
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
expect "⇧⌘F：在原地变宽到 720 或离这一栏两边各 12，底边不动，光标在里面" \
  "(() => { const b = $B.box($B.bar()), p = $B.box($B.page()), wide = Math.min($S.px('--ask-w-on'), p.w - 24);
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
    || (one.path.startsWith('/v1/knowledge/find') && !one.path.includes('words=1')) || one.path.includes('/assistant/say')));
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
expect "哪儿都没有：当场说没有，回车写着交给助手（防：空着，不知道是没有还是没找完）" "$B.none() === '没有匹配的内容' && $B.does() === '交给助手' || $B.does()"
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
# 按住左边的图标拖：横着、竖着各挪多少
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
expect "按住左边的图标拖：跟着走，松手停在那里，还是收着的（防：拖一下当成点开了）" \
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
  return $B.on() && Math.abs(b.w - Math.min($S.px('--ask-w-on'), $B.box($B.page()).w - 24)) <= 1
    && b.right <= innerWidth && b.bottom <= innerHeight || JSON.stringify(b); })()"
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
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyJ', key: 'j', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "铺开着按 ⌘J：框出来（防：在大图上叫助手、存到知识库，看着像没反应）" "$B.on() && !$B.bar().hasAttribute('data-away') && !!$S.\$('.photo-big')"
ab eval "$B.press('Escape')" >/dev/null
expect "按 Esc 收起框：又让开，图还铺着" "!$B.on() && $B.bar().hasAttribute('data-away') && !!$S.\$('.photo-big')"
ab eval "$S.press('Escape')" >/dev/null
expect "收回墙上：框回来" "!$S.\$('.photo-big') && !$B.bar().hasAttribute('data-away')"
no_page_errors "底下的框：图片铺开"
fi

# 打 $1，回车交给助手；$2 写 held 的停在头一步（正在思考）
say() {
  [[ ${2-} != held ]] || ab eval "$pace.hold('assistant')" >/dev/null
  ab eval "$B.type('$1')" >/dev/null
  expect "（打着「$1」，回车是交给助手）" "$B.does() === '交给助手' || $B.does()"
  ab eval "$B.press('Enter')" >/dev/null
}

if section 4 说一句; then
open_bar "?sources=all&prompts=30"
ask_all 讲同样的话的是哪条
expect "打一句话：回车写着交给助手，不列搜到的，最末一行是只搜（防：打一个字搜一回，回车还去了一页空的）" \
  "$B.does() === '交给助手' && !$B.rows().length && $B.none() === null && $B.words().join() === '搜索「讲同样的话的是哪条」' || $B.words().join()"
ab eval "$pace.hold('assistant'); $B.press('Enter')" >/dev/null
expect "还没给助手选模型：当场弹出来选，打的字还在（防：叫人去设置里选，回来还要重打一遍）" \
  "$B.head() === '选择助手使用的模型' && $B.menu().some((one) => one.textContent.includes('Claude 强'))
    && $B.on() && $B.input().value === '讲同样的话的是哪条' && !$B.lines().length"
ab eval "$B.menu().find((one) => one.textContent.includes('Claude 强')).click()" >/dev/null
expect "选好了自己接着说：话交出去，框收回去，灰字写在做哪一步（防：选完还得再按一回发送）" \
  "$B.F.ai.uses.assistant === 'm00000002' && $B.lines().length === 1 && !$B.on() && $B.busy() && $B.grey() === '正在思考' && $B.input().value === '' || $B.grey()"
check "说的时候把正开着的那条一起交过去（防：问「这条」，它不知道是哪条）" "$B.F.assistant.places[0].item === $B.opened() && $B.opened() > 0"
ab eval "$pace.step('assistant')" >/dev/null
expect "在找" "$B.grey() === '正在查找「讲同样的话的是哪条」' || $B.grey()"
ab eval "$pace.step('assistant')" >/dev/null
expect "在读哪一条" "$B.grey().startsWith('正在阅读「') || $B.grey()"
ab eval "window.__was = $B.opened(); $pace.release('assistant')" >/dev/null
expect "答完：自己打开它指着的那条，抄的那句标黄，框还收着、写着答的话（防：只告诉你是哪条，还要自己去找）" \
  "(() => { const line = $B.last(), ref = line.refs[0], quote = line.answer.split('|')[1]?.split(']]')[0];
    return line.state === 'done' && $B.opened() === ref.id && ref.id !== window.__was && !!quote && $B.marked() === quote && !$B.on() && !$B.talk()
      && $B.grey().startsWith('是') && !$B.grey().includes('[[') || JSON.stringify([$B.opened(), ref.id, quote, $B.marked(), $B.grey()]); })()"
check "收着的框右边换成「展开说过的话」" "!!$S.\$('.askbar-more') && !$S.\$('.askbar-line .keycap')"

# 答到一半人走开了
ab eval "$B.go('reddit')" >/dev/null
expect "（到 Reddit）" "$S.title() !== '全部推文' && !$S.animating()"
ask_all ''
say 再找一下是哪条 held
expect "（在答）" "$B.busy() && $B.last().said === '再找一下是哪条'"
ab eval "$B.go('wechat')" >/dev/null
expect "（又换到公众号）" "$S.title() === '全部文章' && !!$S.selected()"
ab eval "window.__was = $B.opened(); $pace.release('assistant')" >/dev/null
expect "答完了人已经走开：不拽回去，框里写着答了什么（防：正看着别的，页面自己跳走）" \
  "!$B.busy() && $B.last().state === 'done' && $B.grey().startsWith('是') && $S.title() === '全部文章' && $B.opened() === window.__was && !$B.talk() || $B.grey()"

# 停下、没答成、几个词哪儿都没有
ask_all ''
say 帮我再找一遍 held
expect "（在答，右边有「停止」）" "$B.busy() && !!$S.\$('.askbar-stop')"
ab eval "$S.\$('.askbar-stop').click()" >/dev/null
expect "停下：马上不答了，写着已停止，框不自己展开" "$B.last().state === 'stopped' && !$B.busy() && $B.grey() === '已停止' && !$B.talk() || $B.grey()"
ab eval "$pace.release('assistant'); $B.F.assistant.outcome = { answer: '', state: 'failed', problem: '模型没有回应' }; true" >/dev/null
ask_all ''
say 为什么会这样
expect "没答成：框自己展开，写着为什么，能重试（防：一直转，或者悄悄没了）" \
  "!!$B.talk() && $S.\$('.askbar .ask-doing[data-bad]')?.textContent === '模型没有回应重试' || $S.\$('.askbar .ask-doing[data-bad]')?.textContent"
ab eval "$S.\$('.askbar .ask-doing[data-bad] button').click()" >/dev/null
expect "重试：同一句再说一回（防：要自己重打）" "$B.lines().length === 5 && $B.last().said === '为什么会这样' && $B.last().state === 'done'
  && !$S.\$\$('.askbar .ask-said').at(-1).querySelector('.ask-doing') && !$S.\$('.askbar .ask-doing button')"
ab eval "$B.tool('收起').click()" >/dev/null
expect "（收起来）" "!$B.talk() && !$B.on()"
ask_all zqxj
expect "几个词哪儿都没有：说没有，回车写着交给助手（防：去了一页空的）" "$B.none() === '没有匹配的内容' && $B.does() === '交给助手' || $B.does()"
ab eval "$B.press('Enter')" >/dev/null
expect "回车就是问助手" "$B.last().said === 'zqxj' && $B.last().state === 'done'"
ab eval "$B.talk() && $B.tool('收起').click(); true" >/dev/null

# 放了条件的是在指定的地方搜
ab eval "$S.ask()" >/dev/null
expect "（⌘F：放着公众号）" "$B.on() && $S.\$('.askbar-chip')?.textContent === '公众号'"
ab eval "$B.type('怎么做才对')" >/dev/null
expect "放着条件打一句话：回车照旧是搜，⌘↩ 那一行才是问助手（防：在这个来源里找，却拿去问了）" \
  "$B.does() !== '交给助手' && $B.does() !== '' && $B.words().join() === '向助手提问「怎么做才对」' || JSON.stringify([$B.does(), $B.words()])"
ab eval "$B.press('Enter', { metaKey: true })" >/dev/null
expect "⌘↩：问助手" "$B.last().said === '怎么做才对' && $S.title() === '全部文章'"
no_page_errors "底下的框：说一句"
fi

if section 5 展开说过的话; then
open_bar "?sources=all&prompts=30"
ab eval "$B.F.ai.uses.assistant = 'm00000002'; $B.call()" >/dev/null
expect "⌘J：光标到框里，还没打字列着照这一条能问的两句（防：开了不知道能问什么）" \
  "$B.on() && document.activeElement === $B.input() && $B.words().join() === '这条讲了什么,还有哪几条讲同一件事' || $B.words().join()"
ab eval "$B.press('ArrowDown')" >/dev/null
expect "↓ 挑着头一句，右边写交给助手" "$S.\$('.askbar-others .askbar-row[data-hi]')?.textContent.startsWith('这条讲了什么') && $B.does() === '交给助手'"
ab eval "$B.press('ArrowDown')" >/dev/null
expect "再 ↓ 到第二句" "$S.\$('.askbar-others .askbar-row[data-hi]')?.textContent.startsWith('还有哪几条')"
ab eval "$B.press('Enter')" >/dev/null
expect "回车就说这一句。指着几样的：框自己展开，下面一样一行标着数字，话里的小数字对得上（防：说有三条，不知道是哪三条）" \
  "$B.said().join() === '还有哪几条讲同一件事' && $B.refs().length === 3 && $B.refs().map((one) => one.querySelector('.ask-cite').textContent).join('') === '123'
    && $S.\$\$('.askbar :is(p, li) > .ask-cite').map((one) => one.textContent).join('') === '123' || JSON.stringify([$B.said(), $B.refs().length])"
expect "展开着整个在窗口里，不盖住顶上那一条" \
  "(() => { const b = $B.box($B.bar()); return !$S.animating() && b.y >= $S.px('--tb-band') && b.bottom <= innerHeight && b.h > 250 || JSON.stringify(b); })()"
ab eval "$B.refs()[1].click()" >/dev/null
expect "点第二条：在它那个来源里打开、标黄，框还展开着，那一行写正在看（防：点一条框就没了，看不了下一条）" \
  "$B.opened() === $B.last().refs[1].id && $B.marked() !== '' && !!$B.talk()
    && $B.refs().map((one) => one.hasAttribute('aria-current')).join() === 'false,true,false'
    && $B.refs()[1].textContent.endsWith('正在看') || JSON.stringify([$B.opened(), $B.last().refs[1].id, $B.marked()])"
ab eval "$B.input().focus()" >/dev/null
expect "（光标回到框里，灰字写继续提问）" "$B.grey() === '继续提问'"
ab eval "$B.type('咖啡')" >/dev/null
expect "展开着时打两个字也是接着说，最末一行是搜索（防：聊着聊着跳去搜）" "$B.does() === '交给助手' && $B.words().join() === '搜索「咖啡」' && !$B.rows().length || $B.does()"
ab eval "$B.press('Enter')" >/dev/null
expect "接着说：两句在同一段里，光标还在框里" \
  "$B.said().join() === '还有哪几条讲同一件事,咖啡' && $B.last().state === 'done' && $B.input().value === '' && document.activeElement === $B.input()"

# 收起、再展开；收着时光标不在框里也收得起来
ab eval "$B.press('Escape')" >/dev/null
expect "Esc：收回一小条，右边那条还开着" "!$B.talk() && !$B.on() && $S.detail() === 'split' && $B.box($B.bar()).h === $S.px('--h-ask')"
ab eval "$S.\$('.askbar-more').click()" >/dev/null
expect "点右边那颗：展开，两句都在" "$B.said().length === 2 && document.activeElement === $B.input()"
ab eval "$B.input().blur()" >/dev/null
expect "光标离开了还展开着（防：点一下详情，正对照着的那段没了）" "!!$B.talk() && document.activeElement !== $B.input()"
ab eval "$S.press('Escape')" >/dev/null
expect "这时按 Esc：先收它，右边那条不动" "!$B.talk() && $S.detail() === 'split'"

# 新对话、以前的聊天
ab eval "$S.\$('.askbar-more').click()" >/dev/null
expect "（又展开）" "$B.said().length === 2 && !$B.tool('以前的聊天')"
ab eval "$B.tool('新对话').click()" >/dev/null
expect "新对话：空出来，框还展开着、等着打字，照正开着的列能问的两句" \
  "$B.lines().length === 0 && !!$B.talk() && !$B.said().length && $B.grey() === '输入问题'
    && $B.words().length === 2 && document.activeElement === $B.input() || $B.grey()"
expect "收起来的那段在「以前的聊天」里" "!!$B.tool('以前的聊天')"
ab eval "$B.tool('以前的聊天').click()" >/dev/null
expect "点开列着那段的头一句" "$B.menu().length === 1 && $B.menu()[0].textContent.startsWith('还有哪几条讲同一件事')"
ab eval "$B.menu()[0].click()" >/dev/null
expect "点它：那段回来了，接着说（防：点了新对话，前面说过的就找不回来）" "$B.said().join() === '还有哪几条讲同一件事,咖啡' && !!$B.talk() && !$B.tool('以前的聊天')"

# 选中的字
ab eval "$B.tool('收起').click(); (() => { const say = document.createTreeWalker($S.\$('.detail-pane .tweet-detail-text'), NodeFilter.SHOW_TEXT);
  let node = say.nextNode(); while (node && node.data.trim().length < 6) node = say.nextNode();
  const range = document.createRange(); range.setStart(node, 0); range.setEnd(node, 6); getSelection().removeAllRanges(); getSelection().addRange(range);
  window.__picked = String(getSelection()).trim(); })(); true" >/dev/null
expect "（选中了详情里的几个字）" "window.__picked.length > 2 && !$B.talk()"
ab eval "$B.call()" >/dev/null
expect "选中几个字按 ⌘J：放在框里，能去掉，看得见交过去的是哪几个字" \
  "$S.\$('.askbar-chip')?.textContent.includes(window.__picked.slice(0, 4)) && !!$S.\$('.askbar-chip .tag-x') && $B.grey() === '就选中的内容提问' || $B.grey()"
say 讲的什么
expect "说完：选中的字一起交过去，展开看写在那句话上面（防：回头看不出「这句」是哪句）" \
  "$B.last().quote === window.__picked && $B.F.assistant.places.at(-1).quote === window.__picked && !$S.\$('.askbar-chip')"
ab eval "$B.talk() || $S.\$('.askbar-more').click(); true" >/dev/null
expect "（那句话上面写着选中的字）" "$S.\$\$('.askbar .ask-me').at(-1)?.querySelector('q')?.textContent === window.__picked"

# 长的答话从头读起；自己滚过的不拽
ab eval "$B.F.assistant.outcome = { answer: Array.from({ length: 40 }, (_, n) => '第 ' + (n + 1) + ' 段编的话。').join('\n\n') }; $B.input().focus()" >/dev/null
say 写长一点 held
ab eval "$pace.step('assistant')" >/dev/null
ab eval "$pace.step('assistant')" >/dev/null
log="$S.\$('.askbar .ask-log')"
expect "写到一半：停在你那句顶着最上面，答的从头读起（防：字往外冒，一直滚到最后，得自己翻回去）" \
  "(() => { const mine = $S.\$\$('.askbar .ask-me').at(-1), top = $B.box(mine).y - $B.box($log).y;
    return $S.\$('.askbar .ask-said:last-child .ask-ai').textContent.includes('第 9 段') && top >= 0 && top <= 48 || top; })()"
# 人滚的时候，位置和「滚了」是一起到的；只写 scrollTop，「滚了」要等下一帧，赶上它隔半秒看一眼后台、重画一次，就又回去了（本机拨 200 次有 21 次）
ab eval "$log.scrollTop = 0; $log.dispatchEvent(new Event('scroll')); true" >/dev/null
ab eval "$pace.release('assistant')" >/dev/null
expect "自己往上翻了：接着写的不把他拽回来" "$B.last().state === 'done' && $S.\$('.askbar .ask-log').textContent.includes('第 40 段') && $log.scrollTop === 0 || $log.scrollTop"

# 窗口窄，详情盖满
ab set viewport 760 800 >/dev/null
expect "窗口窄到详情盖满：展开着的收起来（防：正好压在要看的那条上）" "$S.detail() === 'overlay' && !$B.talk() && !$S.animating()"
ab eval "$S.press('Escape')" >/dev/null
expect "（关掉详情，剩列表）" "$S.detail() === 'none'"
ab eval "$S.\$('.askbar-more').click()" >/dev/null
expect "（在列表上展开）" "$B.refs().length === 3 && !$S.animating()"
ab eval "$B.refs()[0].click()" >/dev/null
expect "点它指着的一条：详情盖上来，框收成一小条" "$S.detail() === 'overlay' && !$B.talk() && $B.opened() === $B.F.assistant.talk[0].refs[0].id || $B.opened()"
no_page_errors "底下的框：展开说过的话"
fi

if section 6 拉高拉宽; then
# 按住展开着的哪一边（top、left、right、top-left、top-right）拉：横着、竖着各挪多少
edge() {
  local xy=$(ab eval "(() => { const b = $B.box($S.\$('.askbar-edge[data-edge=$1]')); return Math.round(b.mid) + ' ' + Math.round(b.y + b.h / 2); })()")
  xy=(${=xy//\"/})
  ab mouse move $xy >/dev/null; ab mouse down >/dev/null
  ab mouse move $(( xy[1] + $2 / 2 )) $(( xy[2] + $3 / 2 )) >/dev/null
  ab mouse move $(( xy[1] + $2 )) $(( xy[2] + $3 )) >/dev/null; ab mouse up >/dev/null
}
# 框的四条边和刚记下的 window.__was 差多少：左 上 右 下
drift="(() => { const b = $B.box($B.bar()), w = window.__was;
  return [b.x - w.x, b.y - w.y, b.right - w.right, b.bottom - w.bottom].map(Math.round).join(' '); })()"
was="window.__was = $B.box($B.bar()); true"
open_bar "?sources=all&prompts=30"
ab eval "$B.F.ai.uses.assistant = 'm00000002'; $B.call()" >/dev/null
expect "（⌘J）" "$B.on() && $B.words().length === 2"
ab eval "$B.press('ArrowDown')" >/dev/null
ab eval "$B.press('ArrowDown')" >/dev/null
expect "（挑着第二句）" "$S.\$('.askbar-others .askbar-row[data-hi]')?.textContent.startsWith('还有哪几条')"
ab eval "$B.press('Enter')" >/dev/null
expect "（答完展开了，列着三样）" "$B.refs().length === 3 && !$B.busy() && !$S.animating()"
ab eval "$was" >/dev/null
edge top 20 -120
expect "按住上边往上拉：变高，底下和两边不动（防：拖成了挪框）" "$drift === '0 -120 0 0' || $drift"
ab eval "$was" >/dev/null
edge right 150 40
expect "按住右边往右拉：只有右边动，能盖到详情上（防：两头一起长，或者到这一栏的边就拉不动）" "$drift === '0 0 150 0' || $drift"
check "松手以后五边都在，没有一边还铺着整扇窗口（防：拉完一回，哪儿都点不动了）" "$S.\$\$('.askbar-edge').length === 5 && !$S.\$('.askbar-edge[data-held]')"
ab eval "$was" >/dev/null
edge top-left 60 30
expect "按住左上角往里拉：高和宽一起变，右边和底下不动" "$drift === '60 30 0 0' || $drift"

ab eval "$was; $B.tool('新对话').click()" >/dev/null
expect "新对话，一句都没有：还是拉的那么大（防：忽大忽小）" "$B.lines().length === 0 && !$S.animating() && $drift === '0 0 0 0' || $drift"
ab eval "$B.tool('收起').click()" >/dev/null
expect "收起来：底下那一小条还在这一栏正中（防：拉宽一回，底下那条就歪了）" \
  "(() => { const b = $B.box($B.bar()), p = $B.box($B.page());
    return !$S.animating() && b.w === $S.px('--ask-w') && Math.abs(b.mid - p.mid) <= 1 || JSON.stringify([b, p]); })()"
big=$(ab eval "[window.__was.x, window.__was.y, window.__was.w, window.__was.h].map(Math.round).join(' ')")
open_bar "?sources=all&prompts=30"
ab eval "$B.F.ai.uses.assistant = 'm00000002'; $B.call()" >/dev/null
say 为什么会这样
ab eval "$B.talk() || $S.\$('.askbar-more')?.click(); true" >/dev/null
expect "整页重开再展开：还是那么大、在那里（防：每回都要重新拉）" "!!$B.talk() && !$B.busy() && !$S.animating() && $B.at() === $big || $B.at()"
# 详情还在旁边的窗口（再窄详情盖满，展开着的照规矩收起来，第 5 段看过）
ab set viewport 1180 560 >/dev/null
expect "窗口小了：自己缩进来，整个露着，不盖工具栏" \
  "(() => { const b = $B.box($B.bar());
    return !!$B.talk() && !$S.animating() && b.x >= 12 && b.right <= innerWidth - 12 && b.y >= 70 && b.bottom <= innerHeight - 12
      || JSON.stringify([$S.detail(), b]); })()"
ab set viewport 1440 900 >/dev/null
expect "变回去：又是拉的那么大（防：缩过一回就回不去）" "!$S.animating() && $B.at() === $big || $B.at()"

top="$S.px('--win-inset') + $S.px('--block-inset') + $S.px('--tb-band') + $S.px('--sp-12')"
ab eval "$was" >/dev/null
edge top 0 -800
expect "一直往上拉：停在工具栏底下，那颗按钮换成「恢复高度」" "$B.box($B.bar()).y === $top && !!$B.tool('恢复高度') || $B.at()"
ab eval "$S.holdToasts(); $B.input().blur(); window.dispatchEvent(new KeyboardEvent('keydown',
  { key: 'Backspace', code: 'Backspace', metaKey: true, bubbles: true, cancelable: true })); true" >/dev/null
expect "框顶到最上面时出提示条：整个看得见，不盖打字那一行（防：抬到框上面，就出了窗口）" \
  "(() => { const one = $S.\$('.toast:not([data-leaving])'); if (!one) return '没出';
    const t = $B.box(one); return t.y >= 0 && t.bottom <= $B.box($S.\$('.askbar-line')).y || JSON.stringify(t); })()"
ab eval "$B.tool('恢复高度').click()" >/dev/null
expect "恢复高度：回到拉到最高以前的那么高" "!$S.animating() && $drift === '0 0 0 0' || $drift"
ab eval "$S.\$('.askbar-edge[data-edge=top-left]').dispatchEvent(new MouseEvent('dblclick', { bubbles: true }))" >/dev/null
expect "双击角上：回到平常那么大，什么都不记了" \
  "(() => { const b = $B.box($B.bar()), p = $B.box($B.page()); return !$S.animating() && Math.abs(b.w - Math.min($S.px('--ask-w-on'), p.w - 24)) <= 1
    && Math.abs(b.mid - p.mid) <= 1 && localStorage.getItem('himind.askbar.size') === null || JSON.stringify([b, p]); })()"

# 键盘：上边 ↑↓、右边 ←→，↩ 和双击一样
ab eval "$was; $S.\$('.askbar-edge[data-edge=top]').focus();
  document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowUp', bubbles: true }))" >/dev/null
expect "Tab 到上边按 ↑：高一档（防：只有鼠标拉得动）" "!$S.animating() && $drift === '0 -24 0 0' || $drift"
ab eval "document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }))" >/dev/null
expect "↩：回到平常那么高" "!$S.animating() && $drift === '0 0 0 0' || $drift"

# 拉大过的再挪走
ab eval "$was" >/dev/null
edge right 120 0
xy=$(ab eval "(() => { const b = $B.box($S.\$('.askbar .ask-bar')); return Math.round(b.x + 60) + ' ' + Math.round(b.y + 24); })()")
xy=(${=xy//\"/})
ab mouse move $xy >/dev/null; ab mouse down >/dev/null
ab mouse move $(( xy[1] + 50 )) $(( xy[2] - 40 )) >/dev/null
ab mouse move $(( xy[1] + 100 )) $(( xy[2] - 80 )) >/dev/null; ab mouse up >/dev/null
expect "按住最上面那一条别的地方：整个挪走，多大不变（防：拉宽过就挪不动）" "$drift === '100 -80 220 -80' || $drift"
no_page_errors "底下的框：拉高拉宽"
fi
