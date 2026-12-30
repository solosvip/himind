# 网页检查：设置「知识库」里的「自动读取」（browserCheck.sh 拼进来跑，自己开页，知识库第 39 张）。接假外框的 fakeStudy.ts。
# 1 开关；一次存入太多等着确认；读到哪了、花了多少；停住的原因；2 挑来源、分类补读以前的，停下、下回接着挑；右下角说的那一句。
# 「存到知识库」小窗里的「读进知识树」在 knowledgeSave.sh。每个 ✓ 后面写着它防什么问题。
AT="window.__fakeShell.study"
row() { print -r -- "document.querySelector('[data-row=\"自动读取-$1\"]')"; }
label() { print -r -- "($(row $1)?.querySelector('.set-label')?.textContent ?? '')"; }
desc() { print -r -- "($(row $1)?.querySelector('.set-desc')?.textContent ?? '')"; }
buttons() { print -r -- "[...($(row $1)?.querySelectorAll('button') ?? [])].map((one) => one.textContent).join()"; }
press() { ab eval "[...$(row $1).querySelectorAll('button')].find((one) => one.textContent === '$2').click()" >/dev/null; }
rows="[...document.querySelectorAll('[data-row^=\"自动读取-\"]')].map((one) => one.dataset.row.slice(5)).join()"
switch="document.querySelector('[data-row=保存后自动读取] [role=switch]')"
acts="$AT.acts.map((one) => one.action).join()"
line() { print -r -- "document.querySelector('.sheet [data-pick=\"$1\"]')"; }
picked="[...document.querySelectorAll('.sheet .study-line[aria-checked=true]')].map((one) => one.dataset.pick).join()"
note="(document.querySelector('.sheet .sheet-note')?.textContent ?? '')"
toasts="[...document.querySelectorAll('.toast:not([data-leaving]) .toast-message')].map((one) => one.textContent).join()"
open_study() {
  ab set viewport 1440 900 >/dev/null
  open_shell "?sources=all$1"
  ab eval "$2; $S.\$('[data-foot=settings]').click()" >/dev/null
  ab wait --fn "!!document.querySelector('.set-nav [data-tab=\"知识库\"]')" >/dev/null 2>&1 || true
  ab eval "$S.\$('.set-nav [data-tab=\"知识库\"]').click()" >/dev/null
}

if section 1 开关和读到哪了; then
open_study '' true
expect "没选模型：开关打不开，写去哪选（防：开着的开关其实什么都不做）" "$switch?.disabled && $switch.getAttribute('aria-checked') === 'false' \
  && document.querySelector('[data-row=保存后自动读取] .set-desc').textContent === '尚未选择模型，请在「AI 功能」中为「知识树沉淀」选择'"

open_study '' "window.__fakeShell.ai.uses = { ...window.__fakeShell.ai.uses, knowledgeSettle: 'm00000001' }"
expect "装好以后关着：写明要花钱，自己的文件什么时候读、哪些不读，别的行都不出（防：没点过就开始花钱）" "$switch?.getAttribute('aria-checked') === 'false' && !$switch.disabled \
  && document.querySelector('[data-row=保存后自动读取] .set-desc').textContent.endsWith('会产生接口费用') && $rows === '' \
  && document.querySelector('[data-group=自动读取] .set-foot').textContent.includes('「不给其他 AI 看」的内容不会读取')"
ab eval "$switch.click()" >/dev/null
expect "打开：以前收的说还有几条，没读过的写不出要花多少就不写；一条都没自己开始读" "$acts === 'on' && $rows === 'older' && $(label older) === '360 条以前的收藏尚未读取' \
  && $(desc older) === '可以按来源和分类选择要读取的内容' || $rows"

ab eval "$pace.hold('study'); $AT.put({ held: 200, each: { worth: 0.12 } })" >/dev/null
expect "一次存入 200 条：先停住，说几条、大约多少，两颗按钮（防：导入一批就悄悄花掉一大笔）" "$(label held) === '新存入 200 条，等待确认' \
  && $(desc held) === '一次存入较多，预计消耗约合 24 美元的订阅额度' && $(buttons held) === '不读取,开始读取' && $acts === 'on'"
expect "右下角也说一句（防：不进设置就不知道停着）" "$toasts === '新存入 200 条，是否读取'"
press held 开始读取
expect "点「开始读取」：写还剩几条；自己存进来的这批没有「停止」，要停关开关" "$acts === 'on,start' && $rows === 'now,older' && $(label now) === '正在读取，还剩 200 条' \
  && $(buttons now) === ''"
ab eval "$pace.step('study')" >/dev/null
expect "读着：剩下的往下数，今天读了几条、这个月花了多少" "$(label now) === '正在读取，还剩 180 条' && $(label used) === '今天已读取 20 条' \
  && $(desc used) === '本月共 20 条，订阅额度约合 2.40 美元' || $(label now) + $(desc used)"
ab eval "$AT.put({ paused: '模型繁忙，稍后自动继续' })" >/dev/null
expect "模型忙：写在等，不写成停了" "$(label now) === '等待读取，还剩 180 条' && $(desc now) === '模型繁忙，稍后自动继续'"
ab eval "$AT.put({ paused: null, stopped: '余额不足', failed: 2 })" >/dev/null
expect "停住了：红字写原因，只有一颗「重试」" "$(label now) === '自动读取已停止，还剩 180 条' && !!$(row now).querySelector('[data-tone=error]') && $(buttons now) === '重试' \
  && !$(row failed)"
press now 重试
expect "点「重试」：接着读" "$acts === 'on,start,retry' && $(label now) === '正在读取，还剩 182 条' || $(label now)"
ab set viewport 620 700 >/dev/null
check "窄窗口：几行都在这一组里，字和按钮不叠（防：两颗按钮把字压没了）" "(() => { \
  const card = document.querySelector('[data-group=自动读取] .set-card'), box = card.getBoundingClientRect(); \
  return [...card.querySelectorAll('.set-row')].every((one) => { \
  const text = one.querySelector('.set-text').getBoundingClientRect(), end = one.querySelector('.set-end'); \
  return text.width > 120 && text.right <= box.right && (!end || end.getBoundingClientRect().left >= text.right - 1); }); })()"
ab set viewport 1440 900 >/dev/null
ab eval "$switch.click()" >/dev/null
expect "关掉：后台记下了，下面几行收起来" "$acts === 'on,start,retry,off' && $rows === '' && $AT.waiting === 0"
ab eval "$AT.put({ offered: false })" >/dev/null
expect "后台不让列：整组不出" "!document.querySelector('[data-group=自动读取]') && !!document.querySelector('[data-group=directions]')"
no_page_errors "自动读取：开关和读到哪了"
fi

if section 2 补读以前的; then
open_study '&kbstudy=1' "window.__fakeShell.ai.uses = { ...window.__fakeShell.ai.uses, knowledgeSettle: 'claude' }; $pace.hold('study')"
expect "读过一些的：以前收的写全部读取大约多少" "$(desc older) === '全部读取预计消耗约合 43.2 美元的订阅额度' && $(desc used).includes('本周额度已用 37%')"
press older 选择
expect "「选择」：来源、分类各一列，先是全部，写共几条、大约多少，还没开始" "$picked === '全部来源,全部分类' && $note === '共 360 条，预计消耗约合 43.2 美元的订阅额度' && $acts === '' || $picked + $note"
check "两列的勾对齐窗口标题那一边，数字靠右对齐" "(() => { const x = (s) => document.querySelector(s).getBoundingClientRect(); \
  const ends = [...document.querySelectorAll('.sheet [aria-label=来源] .study-line-count')].map((one) => one.getBoundingClientRect().right); \
  const box = $(line 全部来源).firstElementChild.getBoundingClientRect(); \
  const title = x('.sheet .sheet-title'); \
  return Math.abs(box.left - title.left) < 1 && Math.max(...ends) - Math.min(...ends) < 1 || [box.left, title.left, ...ends].join(); })()"
ab eval "$(line X).click(); $(line 生图提示词).click()" >/dev/null
expect "挑了一个来源、一个分类：「全部」的勾去掉，条数和花多少照新挑的（防：以为只读一类，结果全读了）" \
  "$picked === 'X,生图提示词' && $note === '共 96 条，预计消耗约合 11.5 美元的订阅额度' || $picked + $note"
ab eval "document.querySelector('.sheet-foot [data-variant=primary]').click()" >/dev/null
expect "开始读取：照挑的发，窗口关上，写还剩几条、能停" "JSON.stringify($AT.acts.at(-1)) === '{\"action\":\"fill\",\"sources\":[\"x\"],\"categories\":[1]}' \
  && !document.querySelector('.sheet') && $(label now) === '正在读取，还剩 96 条' && $(buttons now) === '停止' && $(label older) === '264 条以前的收藏尚未读取'"
press now 停止
expect "停止：没读的回到以前收的里" "$rows === 'used,older' && $(label older) === '360 条以前的收藏尚未读取'"
press older 选择
expect "再打开：上回挑的先勾着，接着读点一下就行" "$picked === 'X,生图提示词' && $note.startsWith('共 96 条')"
ab eval "$(line 全部来源).click(); $(line 全部分类).click()" >/dev/null
expect "点「全部」：挑的都去掉" "$picked === '全部来源,全部分类' && $note.startsWith('共 360 条')"
ab eval "[...document.querySelectorAll('.sheet-foot button')].find((one) => one.textContent === '取消').click()" >/dev/null
expect "取消：一条都没发" "!document.querySelector('.sheet') && $acts === 'fill,stop'"
ab eval "$AT.put({ held: 35 })" >/dev/null
expect "（又多了一批）" "$toasts === '新存入 35 条，是否读取'"
ab eval "[...document.querySelectorAll('.toast:not([data-leaving]) button')].find((one) => one.textContent === '不读取').click()" >/dev/null
expect "右下角点「不读取」：就地定下来，算作以前收的" "$acts === 'fill,stop,skip' && $rows === 'used,older' && $(label older) === '395 条以前的收藏尚未读取' || $acts"
no_page_errors "自动读取：补读以前的"
fi
