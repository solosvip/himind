# 网页检查：设置「知识库」里的拆解方向（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有；
# 接假外框的拆解方向（fakeDirections.ts）。开关、拖动排序、管理窗口、新建、删除、试跑。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
ab set viewport 1440 900 >/dev/null

# 拍图：等动画放完再拍，不然窗口是半透明的
snap() {
  ab wait --fn "!window.__shell.animating()" >/dev/null 2>&1 || true
  ab screenshot $shots/$1.png >/dev/null
}

open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__d = (() => {
  const S = window.__shell, $ = S.$, $$ = S.$$;
  const rows = () => $$('.set-dir');
  const names = () => rows().map((row) => row.dataset.row).join();
  const row = (name) => $(`.set-dir[data-row="${name}"]`);
  const sheet = () => $('.sheet');
  const title = () => $('.sheet .sheet-title')?.textContent ?? '';
  const field = (name) => $(`.sheet [data-field="${name}"] :is(input, textarea)`);
  const flag = (name) => $(`.sheet [data-field="${name}"] [role=switch]`);
  const foot = (label) => $$('.sheet-foot button').find((b) => b.textContent === label);
  const button = (label) => $$('.sheet button').find((b) => b.textContent === label);
  const status = () => $('.sheet .set-form-status')?.textContent ?? '';
  const sent = () => window.__fakeShell.sent.filter((m) => m.path === '/v1/knowledge/change').map((m) => JSON.parse(m.body));
  // 照人打字那样填：先清掉原来的，再走一遍输入事件，页面才知道字变了
  const type = (el, value) => {
    const set = Object.getOwnPropertyDescriptor(el.constructor.prototype, 'value').set;
    set.call(el, value);
    el.dispatchEvent(new Event('input', { bubbles: true }));
  };
  const xy = (el) => { const r = el.getBoundingClientRect(); return `${Math.round(r.left + 120)} ${Math.round(r.top + r.height / 2)}`; };
  return { rows, names, row, sheet, title, field, flag, foot, button, status, sent, type, xy };
})();
true
JS
)" >/dev/null
D=window.__d
ab eval "$S.\$('[data-foot=settings]').click()" >/dev/null
ab wait --fn "!!document.querySelector('.set-nav [data-tab=\"知识库\"]')" >/dev/null 2>&1 || true
ab eval "$S.\$('.set-nav [data-tab=\"知识库\"]').click()" >/dev/null
ab wait --fn "document.querySelectorAll('.set-dir').length > 0" >/dev/null 2>&1 || true

expect "五个方向一行一个，照后台的先后（防：名单空着、顺序乱）" "$D.names() === '长到知识树,提示词,写作方法,选题,工具'"
check "每行写着适用内容、有「管理」和开关（防：看不出这个方向拆什么）" \
  "$D.rows().every((r) => r.querySelector('.set-desc').textContent.length > 2 && !!r.querySelector('[role=switch]') \
   && r.querySelector('button').textContent === '管理')"
check "行里的图标、名字、开关各自对齐成一列（防：名字参差）" \
  "new Set($D.rows().map((r) => Math.round(r.querySelector('.set-label').getBoundingClientRect().left))).size === 1 \
   && new Set($D.rows().map((r) => Math.round(r.querySelector('[role=switch]').getBoundingClientRect().right))).size === 1"
snap knowledge-settings-1440

ab eval "$D.row('工具').querySelector('[role=switch]').click()" >/dev/null
expect "关掉「工具」：当场变灰，发给后台（防：点了没反应）" \
  "$D.row('工具').querySelector('[role=switch]').getAttribute('aria-checked') === 'false' && $D.sent().at(-1).field === 'on' && $D.sent().at(-1).on === false"

# 按住第五行拖到第一行上面
from=$(ab eval "$D.xy($D.rows()[4])"); from=${from//\"/}
x=${from% *} y=${from#* }
to=$(ab eval "Math.round($D.rows()[0].getBoundingClientRect().top + 4)")
ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
for k in 1 2 3 4 5 6 7 8; do ab mouse move $x $(( y + (to - y) * k / 8 )) >/dev/null; done
expect "拖着时这一行浮起来、别的行让开（防：拖了看不出放在哪）" \
  "$D.row('工具').classList.contains('sort-lift') && $D.rows().some((r) => r.classList.contains('sort-shift') && r.style.transform)"
ab mouse up >/dev/null
expect "松手落到第一行，后台记下新顺序（防：关掉再开又跳回去）" \
  "$D.names() === '工具,长到知识树,提示词,写作方法,选题' && $D.sent().at(-1).op === 'order' && $D.sent().at(-1).ids[0] === 'd0000000005'"

ab eval "$D.row('选题').querySelector('button').click()" >/dev/null
expect "点「管理」：窗口写着方向的名字，各栏照存着的填好" \
  "$D.title() === '管理「选题」' && $D.field('name').value === '选题' && $D.field('when').value.length > 2 && $D.field('body').value.length > 2 \
   && !!$D.field('写给谁看') && !$D.button('删除')"
snap knowledge-direction-1440
ab eval "$D.foot('保存').click()" >/dev/null
expect "什么都没改就点「保存」：一样都不发（防：白白多一回记录）" "!$D.sheet() && $D.sent().every((c) => c.field !== 'name' && c.field !== 'body')"

ab eval "$D.row('选题').querySelector('button').click()" >/dev/null
ab wait --fn "!!window.__d.sheet()" >/dev/null 2>&1 || true
ab eval "window.__before = $D.sent().length; $D.type($D.field('写给谁看'), '刚开始养花的人'); $D.flag('settles').click()" >/dev/null
ab eval "$D.foot('保存').click()" >/dev/null
expect "改了两样：只发这两样（防：没改的也被当成改过）" \
  "!$D.sheet() && $D.sent().slice(window.__before).map((c) => c.field).sort().join() === 'settles,写给谁看'"

ab eval "$D.row('写作方法').querySelector('button').click()" >/dev/null
ab wait --fn "!!window.__d.sheet()" >/dev/null 2>&1 || true
ab eval "$D.type($D.field('name'), '提示词'); $D.foot('保存').click()" >/dev/null
expect "改成已经有的名字：窗口不关、说清楚为什么（防：以为改好了）" "!!$D.sheet() && $D.status().includes('已有名为「提示词」')"
ab eval "$D.foot('取消').click()" >/dev/null

ab eval "$S.\$('.set-dirs .set-add').click()" >/dev/null
expect "新建：空的窗口，没有「删除」" "$D.title() === '新建方向' && $D.field('name').value === '' && !$D.button('删除')"
ab eval "$D.foot('保存').click()" >/dev/null
expect "没填名称就保存：说一句，不发（防：造出一个没名字的方向）" "$D.status() === '请填写名称' && $D.sent().every((c) => c.op !== 'create')"
ab eval "$D.type($D.field('name'), '读书笔记'); $D.type($D.field('when'), '读完一本书的感想'); $D.type($D.field('body'), '把书里的要点记下来'); $D.foot('保存').click()" >/dev/null
expect "新建成：排在最后一行，开着（防：建了看不见）" "!$D.sheet() && $D.names().endsWith(',读书笔记') \
  && $D.row('读书笔记').querySelector('[role=switch]').getAttribute('aria-checked') === 'true'"

ab eval "$D.row('读书笔记').querySelector('button').click()" >/dev/null
ab wait --fn "!!window.__d.button('删除')" >/dev/null 2>&1 || true
ab eval "$D.button('删除').click()" >/dev/null
expect "删自己建的方向：先问一句" "[...document.querySelectorAll('.confirm')].some((c) => c.textContent.includes('删除「读书笔记」？'))"
ab eval "[...document.querySelectorAll('.confirm button')].find((b) => b.textContent === '删除').click()" >/dev/null
expect "确认后那一行没了、窗口关掉" "!$D.sheet() && !$D.row('读书笔记')"

ab eval "$D.row('长到知识树').querySelector('button').click()" >/dev/null
ab wait --fn "!!window.__d.sheet()" >/dev/null 2>&1 || true
check "管理「长到知识树」：没有名称、使用方式、沉淀这三样（防：关了沉淀，拆出来的说法没有一页可看）" \
  "$D.title() === '管理「长到知识树」' && !!$D.field('body')
    && ['name', 'use', 'settles'].every((name) => !document.querySelector('.sheet [data-field=\"' + name + '\"]'))"
check "自带的说明没改过：不摆「恢复内置说明」" "!$D.button('恢复内置说明')"
ab eval "$D.type($D.field('body'), '只记做法'); $D.foot('保存').click()" >/dev/null
expect "（改了说明、存上）" "!$D.sheet()"
ab eval "$D.row('长到知识树').querySelector('button').click()" >/dev/null
expect "改过了：出来「恢复内置说明」" "!!$D.button('恢复内置说明')"
ab eval "$D.button('恢复内置说明').click()" >/dev/null
ab wait --fn "!![...document.querySelectorAll('.confirm button')].find((b) => b.textContent === '恢复')" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.confirm button')].find((b) => b.textContent === '恢复').click()" >/dev/null
expect "恢复以后：说明换回内置的，按钮收掉" "$D.field('body').value !== '只记做法' && !$D.button('恢复内置说明')"
ab wait --fn "!!document.querySelector('.set-trial .select:not([disabled])')" >/dev/null 2>&1 || true
ab eval "$S.\$('.set-trial [data-act=trial]').scrollIntoView({ block: 'center' })" >/dev/null
ab eval "window.__before = $D.sent().length; $pace.hold('extract'); $S.\$('.set-trial [data-act=trial]').click()" >/dev/null
expect "试跑：写着正在拆解（防：点了像没反应）" "$S.\$('.set-trial').textContent.includes('正在拆解')"
ab eval "$pace.release('extract')" >/dev/null
expect "拆完：列出两条、说丢掉了一处（防：看不出拆成什么样）" \
  "$S.\$\$('.set-trial-entry').length === 2 && $S.\$('.set-trial').textContent.includes('拆出 2 条') && $S.\$('.set-trial').textContent.includes('1 处在原文中找不到')"
ab eval "$S.\$('.set-trial-result').scrollIntoView({ block: 'start' })" >/dev/null
snap knowledge-trial-1440
check "试跑什么都不存：没有改动发出去（防：试一下就改了库）" "$D.sent().length === window.__before"
ab eval "$D.foot('取消').click()" >/dev/null

for size in 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  settle
  check "设置「知识库」（$size）：每一行不出页面（防：开关被挤到外面）" \
    "$D.rows().every((r) => r.getBoundingClientRect().right <= innerWidth + 0.5 \
     && r.querySelector('[role=switch]').getBoundingClientRect().right <= innerWidth)"
  snap knowledge-settings-${size%x*}
  ab eval "$D.row('选题').querySelector('button').click()" >/dev/null
  ab wait --fn "!!window.__d.sheet()" >/dev/null 2>&1 || true
  check "管理窗口（$size）：整个在窗口里、底下的按钮看得见（防：保存点不着）" \
    "(() => { const s = $D.sheet().getBoundingClientRect(), f = $D.foot('保存').getBoundingClientRect(); \
     return s.top >= 0 && s.bottom <= innerHeight && f.bottom <= innerHeight; })()"
  snap knowledge-direction-${size%x*}
  ab eval "$D.foot('取消').click()" >/dev/null
done
ab set viewport 1440 900 >/dev/null
no_page_errors "知识库：设置里的拆解方向"
