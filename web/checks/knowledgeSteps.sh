# 网页检查：按存入顺序看一个主题（browserCheck.sh 拼进来跑，自己开页）。四条编的收藏加一步查证，每一步该新增几处、重合几处、哪几件对不上，照 fakeKnowledgeWhole.ts 数。
# 看右边写的和页上动到的对不对得上，还没来的话露没露出来；换一步正读着的那一段动不动；放一遍、停、只用键盘；收成放大镜的搜索；去看原文再回来；窄了、收藏多了怎么摆。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
T=window.__steps
source $here/lib/knowledgePages.zsh

# 走进那一页；$1 是窗口多大，$2 是页面地址里再带的参数
to_steps() {
  to_kb "&kbpage=whole${2-}" knowledgeStepsHelpers.js
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-dock
}
# 走到「$1」这一步：右边写着几处、左边写着几条、页上有哪几节，正好是 $3；$2 说这一条防什么
step_to() { check "走到「$1」：$2" "$T.go('$1').then((said) => said === '$3' || said)"; }

if section 1 一步一步看; then
to_steps 1440x900
checks "window.__all = $T.page();" \
  "底下一条收藏一颗，再是查证、整页，先停在整页（防：一进来就停在半路，以为这一页只有这些）" "($T.stops() === '1,2,3,4,查证,整页' && $T.at() === '整页') || $T.stops() + $T.at()" \
  "那一条整个在窗口里，几颗不压着" "$T.docked()"
step_to 1 "左边只有头一条，后面几条才讲到的几节都不在（防：第一步就看得到后面的话）" '新增 5 处｜来自 1 条收藏｜滤杯怎么选、调味道、怎么记'
check "半句还没来的收得住尾（防：话说到一半，挂着一个逗号）" "$T.words('调味道') === '发酸先把豆子磨细一点。' || $T.words('调味道')"
check "右边列的，点了页上都找得到、都垫着底色；页上垫着的，右边都列着（防：写着新增 5 处，页上只看得到 3 处）" "$T.paired()"
ab screenshot "$shots/知识库-按存入顺序看-1.png" >/dev/null 2>&1
step_to 2 "新来的、又说到的、说法相反的各算各的" '新增 4 处、重合 2 处、有争议 1 处｜来自 2 条收藏｜滤杯怎么选、调味道、怎么记、有争议'
check "第二条补上的半句接回原来那一句里" "$T.words('调味道').endsWith('还酸就把水温提到 92 度。发苦反过来，降两度再试。') || $T.words('调味道')"
check "争起来的那一件先写「没有定论」，只摆已经说过话的两方（防：说明书还没查，就写着它怎么说）" \
  "(() => { const [one, more] = $T.all('.tp-clash');
     return !more && one.querySelector('em').textContent === '没有定论' && one.querySelector('.tp-sides').children.length === 2; })()"
check "右边和页上对得上" "$T.paired()"
step_to 3 "先存的那条说过相反的，等有人说了正面才摆出来" '新增 2 处、重合 3 处、有争议 1 处｜来自 3 条收藏｜滤杯怎么选、调味道、怎么记、有争议'
check "右边和页上对得上" "$T.paired()"
step_to 4 "最后一条" '新增 2 处｜来自 4 条收藏｜滤杯怎么选、调味道、怎么记、豆子排名、有争议'
step_to 查证 "查过的几处列在左边，因此改了哪些写在右边（防：看不出查证起了什么作用）" \
  '改正 1 处、补充 1 处、有争议 1 处、证实 5 处｜来自 4 条收藏、原始出处 2 处、第三方 3 处｜滤杯怎么选、调味道、怎么记、豆子排名、有争议、相关资源、待补充、相关主题、更新记录'
check "右边和页上对得上" "$T.paired()"
ab screenshot "$shots/知识库-按存入顺序看-查证.png" >/dev/null 2>&1
check "回到整页：一个字不差（防：走一遍回来少了几句）" "$T.go('整页').then(() => $T.page() === window.__all)"

# 正读着下面的
ab eval "$T.go('3')" >/dev/null
check "读到一半换步，眼前那一段停在原来那么高：上面多了几行（防：一换步整页跳走，要从头找读到哪了）" "$T.hold('照着这个格式记', '4')"
check "上面多了更多的，一样" "$T.hold('照着这个格式记', '查证')"
check "上面少了几行的，一样" "$T.hold('发酸先把豆子磨细', '2')"
check "点页上的一句：回到整页，点中的就是那一句，它一点没动（防：想看依据，点完不知道跳到哪了）" "$T.choose('发苦反过来')"
no_page_errors "知识库：按存入顺序看"
fi

if section 2 放一遍和键盘; then
to_steps 1440x900
check "看到一半点播放：回到顶上，从第 1 条放起" \
  "(async () => { const view = $T.q('.tp-scroll'); view.scrollTop = 800; await $T.calm();
     const said = await $T.press(); return (said === '放着，1' && view.scrollTop === 0) || said + view.scrollTop; })()"
check "一步一步自己往下走，放到查证就停（防：放完了又从头来，停不下来）" \
  "(async () => { const seen = []; for (let i = 0; i < 4; i++) seen.push(await $T.tick());
     return seen.join('；') === '放着，2；放着，3；放着，4；停着，查证' || seen.join('；'); })()"
check "放着的时候在正文里按下：停在这一步，不再往下走（防：正读着，页面自己换了）" \
  "(async () => { await $T.press(); await $T.tick(); $T.q('.tp-art h1').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); await $T.calm();
     return ($T.playing() === '停着，2' && await $T.tick() === '没在等下一步，停着，2') || $T.playing(); })()"
check "再点播放：从停住的地方接着放" "$T.press().then((said) => said === '放着，3' || said)"
ab press Escape >/dev/null
expect "按 Esc：先停下，还在这一步" "$T.playing() === '停着，3'"
ab press Escape >/dev/null
expect "再按一下：回到整页，还在这个主题（防：按一下退两层）" "$T.playing() === '停着，整页' && !!$T.q('.tp-art h1')"
check "只用键盘：左右键一颗一颗走，两头接起来，光标跟着走（防：只能用鼠标点）" \
  "($T.all('.tp-dock-row button').at(-1).focus(), $T.arrow('Right', 'Right', 'Left', 'Left', 'Left').then((said) => said === '1,2,1,整页,查证' || said))"
no_page_errors "知识库：放一遍、只用键盘"
fi

if section 3 搜索、看原文、改字; then
to_steps 1440x900
ab eval "$T.go('查证')" >/dev/null
# 底下的框收成这一条右边的一颗圆
bar="document.querySelector('.askbar')"
away="document.querySelector('.tp-dock').hasAttribute('data-away')"
expect "底下的框收成一颗圆，和这一条一样高、在它右边、不压着（防：两条叠在一起）" "${bar}.hasAttribute('data-round') && (() => {
  const [go, ask] = ['.tp-dock-bar', '.askbar'].map((css) => document.querySelector(css).getBoundingClientRect());
  return ask.width === ask.height && ask.top === go.top && ask.bottom === go.bottom && ask.left > go.right; })()"
ab click .askbar >/dev/null
expect "点这颗圆：展开成框，光标在里面，这一条让开" "document.activeElement === ${bar}.querySelector('input') && ${bar}.hasAttribute('data-on') && $away"
ab press Escape >/dev/null
expect "按 Esc：又收成圆，这一条回来，步子没动" "!${bar}.hasAttribute('data-on') && ${bar}.hasAttribute('data-round') && !$away && $T.at() === '查证'"
# 伸开的动画放慢：打字时框还是一颗圆那么宽
ab eval "document.documentElement.style.setProperty('--dur-layout', '20000ms'); $S.ask()" >/dev/null
expect "按 ⌘F 也是它，放着「知识库」" "document.activeElement === ${bar}.querySelector('input') && document.querySelector('.askbar-chip')?.textContent === '知识库'"
ab keyboard type "滤纸" >/dev/null
expect "框还没伸开就打字：字照先后排（防：光标停在最前面，打的字倒过来）" "${bar}.querySelector('input').value === '滤纸' || ${bar}.querySelector('input').value"
ab eval "document.documentElement.style.removeProperty('--dur-layout')" >/dev/null
ab press Enter >/dev/null
expect "按回车：照常去搜" "$S.title() === '搜索「滤纸」'"
ab eval "$T.q('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "搜完退回来，还停在查证那一步" "$T.at() === '查证' && !!$T.q('.tp-step')"

# 去看原文，再回来
ab eval "$T.go('2')" >/dev/null
ab eval "$T.q('.tp-step .tp-entry button').click()" >/dev/null
expect "点这一步的标题：去看那条收藏的原文，底下是平常的框" "!!$T.q('.or-sheet') && !$T.q('.tp-dock') && !document.querySelector('.askbar[data-round]')"
ab eval "$T.q('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "退回来：还停在第 2 步（防：看一眼原文，回来又是整页）" "$T.at() === '2' && $T.q('.tp-step header').textContent.startsWith('第 2 条')"
ab eval "$T.q('.list-pane .tb button[aria-label^=返回]').click()" >/dev/null
ab wait --fn "!!document.querySelector('.kt-limb .kt-row') && !document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-dock
expect "从树上重新点进来：先看整页（防：隔天打开，页上少了一半）" "$T.at() === '整页' && !$T.q('.tp-step')"

# 改字的时候
ab eval "$T.go('2')" >/dev/null
ab eval "$T.q('.list-pane .tb [aria-label=更多]').click()" >/dev/null
ab wait --fn "!!document.querySelector('.menu:not([data-leaving]) [role^=menuitem]')" >/dev/null 2>&1 || true
ab eval "$T.all('.menu:not([data-leaving]) [role^=menuitem]').find((el) => el.textContent.includes('改名')).click()" >/dev/null
expect "一步步看时去改名：回到整页再改，改完以前底下那一条按不动（防：换了一步，正打着的字没了）" \
  "!!$T.q('.tp-title-input') && $T.at() === '整页' && $T.all('.tp-dock-bar button').every((one) => one.disabled)"
no_page_errors "知识库：按存入顺序看时搜索、看原文、改字"
fi

if section 4 窗口窄了; then
to_steps 1000x800
for size in 1000x800 760x900 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  checks "await $T.go('整页'); await $T.go('2');" \
    "窗口 $size：底下那一条整个露着，几颗不压着（防：窄了被切掉半截，点不到整页）" "$T.docked()" \
    "窗口 $size：正文和右边不压着、不出页面" "$T.crowded()" \
    "窗口 $size：这一步带来了什么还看得到，和页上对得上（防：窄了右边那一栏没了）" "$T.paired()"
  ab screenshot "$shots/知识库-按存入顺序看-$size.png" >/dev/null 2>&1
done
no_page_errors "知识库：按存入顺序看，窗口窄了"
fi

if section 5 收藏很多和只有一条; then
to_steps 1440x900 '&kbitems=14'
turn="$T.all('.tp-dock-turn button')"
now="$T.q('.tp-dock-turn > span').textContent"
checks "" \
  "收藏多了不一颗一颗排：写着一共几条，左右翻（防：十几颗挤成一长条）" "($now === '共 14 条' && $T.q('.tp-dock-row').offsetWidth === 0) || $now" \
  "那一条摆得下" "$T.docked()"
check "往右翻：从第 1 条起；从第 1 条往左翻，绕回整页，再往左是查证" \
  "(async () => { const seen = []; for (const i of [1, 0, 0]) { ${turn}[i].click(); await $T.calm(); seen.push($now); }
     return seen.join() === '1 / 14,共 14 条,查证' || seen.join(); })()"
ab screenshot "$shots/知识库-按存入顺序看-很多条.png" >/dev/null 2>&1

# 只有一条收藏的主题
to_kb '&kbpage=whole&kbitems=1' knowledgeStepsHelpers.js
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
expect "只有一条收藏的：没得分步，底下是平常的框（防：摆出一排按钮，点了都一样）" \
  "$T.q('.tp-src h4')?.textContent === '来自 1 条收藏' && !$T.q('.tp-dock') && !document.querySelector('.askbar[data-round]')"
no_page_errors "知识库：按存入顺序看，很多条和只有一条"
fi

if section 6 减少动态效果; then
ab set media light reduced-motion >/dev/null
to_steps 1440x900
check "系统开了「减少动态效果」：换步直接换好，不挪不淡（防：看着晕）" \
  "(async () => { $T.all('.tp-dock-row button')[2].click(); await new Promise(requestAnimationFrame);
     const moving = document.getAnimations().filter((one) => one.playState === 'running' && one.effect.target?.closest('.tp-in'));
     return (moving.length === 0 && $T.at() === '3') || moving.length + ' 样还在动'; })()"
check "放一遍照样往下走" "$T.press().then(async (said) => (said === '放着，4' && await $T.tick() === '停着，查证') || said)"
ab set media light >/dev/null
no_page_errors "知识库：按存入顺序看，减少动态效果"
fi
