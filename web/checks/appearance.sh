# 网页检查：设置「外观」（browserCheck.sh 拼进来跑，第 1 段第 37 张工单）。新原型的 检查/纸的不透明度.js 改写过来：
# 有哪几种纸、每种各记各的不透明度、纸透了次要小字在每种纸最透的时候（前台后台、窗口后面白和黑、选中的那一行）都过 4.5:1；
# 再加正式版的：没选过是白纸拉满、改了马上画上并存进后台（拖着不存、松手才存）、没存上退回去、纸样用键盘换、
# 纸透出玻璃时次要小字加深一档、吸顶的条把底下的字糊掉、详情盖在列表上时底下的列表藏起来。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
ab open "http://127.0.0.1:$port/web/index.html" >/dev/null
browser_open=1
ab wait --fn "window.__fakeShell?.loaded === true && !!document.querySelector('.item-row')" >/dev/null 2>&1 || true
ab eval "$(cat $here/settingsHelpers.js); $(cat $here/appearanceHelpers.js)" >/dev/null
T=window.__set
P=window.__look

# —— 没选过：白纸拉满，和改纸以前一模一样
check "没选过是白纸拉满：窗口铺的是不透的白，纸不透出玻璃（防：默认样子跟着这张票变了）" "$P.isPaper($P.win(), '--paper-white', 1) && !$P.see()"
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "打开设置（第一页是收集）" "$T.title() === '收集'"
check "设置侧栏的「himind」里有「外观」，在「快捷键」前面" "JSON.stringify($T.navGroups().find(([g]) => g === 'himind')) === JSON.stringify(['himind', ['外观', '快捷键', '关于']])"
ab eval "$T.search('不透明度')" >/dev/null
expect "搜设置「不透明度」：找到外观" "JSON.stringify($T.\$\$('.set-nav [data-tab]').map((r) => r.dataset.tab)) === '[\"外观\"]'"
ab eval "$T.search(''); $T.tab('外观').click()" >/dev/null
expect "到外观：上面「窗口背景」一组，里面上面是「纸」、下面是「不透明度」，再下面是「公众号列表」（wechatLook.sh 查它），没有「菜单栏」（待定 33；防：设置里还留着能把后台图标关掉、开不回来的开关）" \
  "$T.title() === '外观' && JSON.stringify($P.\$\$('.settings > .set-group').map((g) => g.dataset.group)) === '[\"纸\",\"公众号列表\"]' && \
  JSON.stringify($P.\$\$('.settings [data-group=\"纸\"] .set-row').map((r) => r.dataset.row)) === '[\"纸\",\"不透明度\"]'"
check "纸有白、米灰、淡蓝，白排第一、选着的就是第一块（待定第 45 张；防：没选过的人一打开选着的是第二块）" "JSON.stringify($P.names()) === '[\"白\",\"米灰\",\"淡蓝\"]' && $P.on() === '白' && $P.papers()[0].getAttribute('aria-checked') === 'true'"
check "白第一次用：不透明度是拉满的 100%" "$P.shown() === '100%'"
ab eval "window.__gray = $P.text('--c-text-2-glass'); true" >/dev/null
check "最透只能拉到 75%（再透纸上的小字就看不清），两头写着「75% · 最透」「100% · 不透」" \
  "+$P.slider().min === 75 && +$P.slider().max === 100 && $P.\$('.settings .set-slider .slider').textContent.includes('75% · 最透') && \
  $P.\$('.settings .set-slider .slider').textContent.includes('100% · 不透')"
check "每块纸样照它自己那种纸画（防：纸样都是一个颜色，看不出选的是什么）" "$P.isPaper($P.\$('.set-paper[data-paper=mi] i'), '--paper-mi', 1) && $P.isPaper($P.\$('.set-paper[data-paper=white] i'), '--paper-white', 1) && $P.isPaper($P.\$('.set-paper[data-paper=blue] i'), '--paper-blue-top', 1)"
ab eval "window.__n = $P.changes().length; $P.pick('淡蓝')" >/dev/null
expect "点淡蓝：窗口顶上是淡蓝、往下淡成白，纸不透出玻璃（拉满的渐变也是整张纸）" "$P.on() === '淡蓝' && $P.isPaper($P.win(), '--paper-blue-top', 1) && $P.near($P.colorsOf($P.win())[1], $P.tok('--paper-white')) && !$P.see()"
ab eval "$P.pick('白')" >/dev/null
expect "换回白" "$P.on() === '白'"

# —— 选纸：马上画上，存进后台
ab eval "window.__n = $P.changes().length; $P.pick('米灰')" >/dev/null
expect "点米灰：窗口马上换成米灰的纸；没有另一块预览（待定第 62 张：选了纸窗口自己就变，防：多一块看不懂的）" "$P.on() === '米灰' && $P.isPaper($P.win(), '--paper-mi', 1) && !$P.\$('.set-paper-demo')"
expect "存进后台：只写选了哪种纸（防：换了纸没存，关掉再开又是白纸）" "JSON.stringify($P.changes().slice(window.__n)) === '[{\"paper\":\"mi\"}]'"
check "米灰也是第一次用：100%" "$P.shown() === '100%'"

# —— 拖不透明度：每一帧都跟着变，松手才存
ab eval "window.__n = $P.changes().length; $P.drag(90); $P.drag(80)" >/dev/null
expect "拖到 80%：右边写 80%，窗口、米灰那块纸样都变透" "$P.shown() === '80%' && $P.isPaper($P.win(), '--paper-mi', 0.8) && $P.isPaper($P.\$('.set-paper[data-paper=mi] i'), '--paper-mi', 0.8)"
check "拖着的时候不存（防：一次拖动往后台写几十回）" "$P.changes().length === window.__n"
ab eval "$P.commit(80)" >/dev/null
expect "松手：存这一种纸的不透明度" "JSON.stringify($P.changes().slice(window.__n)) === '[{\"paper_alpha\":{\"mi\":80}}]'"
check "纸透出玻璃：窗口标着 data-paper-see，纸上的次要小字再深一档（防：小字在透的纸上看不清）" \
  "$P.see() && $P.near($P.rgba($P.css($P.\$('.settings .set-desc'), 'color')), $P.text('--c-text-2-glass')) && \
  $P.darker($P.text('--c-text-2-glass'), window.__gray)"
ab eval "$P.pick('白')" >/dev/null
expect "换成白：白没调过，还是 100%，不跟着米灰的 80%；窗口不再标纸透，纸上的次要小字照旧是玻璃上那一档灰（列表、详情、设置一直用它），纸拉满时回到原来那档" \
  "$P.on() === '白' && $P.shown() === '100%' && !$P.see() && $P.near($P.rgba($P.css($P.\$('.settings .set-desc'), 'color')), $P.text('--c-text-2-glass')) && \
  $P.near($P.text('--c-text-2-glass'), window.__gray)"
ab eval "$P.pick('米灰')" >/dev/null
expect "换回米灰：还是刚才调的 80%，每种纸各记各的" "$P.on() === '米灰' && $P.shown() === '80%' && $P.isPaper($P.win(), '--paper-mi', 0.8)"
check "记在本机网页里一份（下回打开先照它画，不闪一下白纸）" "JSON.parse(localStorage.getItem('himind.paper')).paper === 'mi' && JSON.parse(localStorage.getItem('himind.paper')).alphas.mi === 80"

# —— 纸样是一组单选：←→ 换一种
ab eval "$P.\$('.set-paper[aria-checked=true]').focus(); $P.\$('.set-paper[aria-checked=true]').dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight', bubbles: true }))" >/dev/null
expect "在纸样上按 →：换成下一种（淡蓝），焦点跟过去" "$P.on() === '淡蓝' && document.activeElement === $P.\$('.set-paper[data-paper=blue]')"
check "Tab 只停在选着的那一块上（其余的 tabindex 是 -1）" "$P.papers().filter((b) => b.tabIndex === 0).length === 1 && $P.\$('.set-paper[data-paper=blue]').tabIndex === 0"
ab eval "$P.\$('.set-paper[data-paper=blue]').dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft', bubbles: true }))" >/dev/null
expect "按 ←：回到米灰" "$P.on() === '米灰' && document.activeElement === $P.\$('.set-paper[data-paper=mi]')"

# —— 没存上：退回后台记着的，说为什么
ab eval "window.__fakeShell.settings.rejectChange = '资料库写不进去'; $P.pick('白')" >/dev/null
expect "后台没存上：退回原来的米灰，「纸」那一组下面写着为什么（防：看着换了，关掉再开又不是）" "$P.on() === '米灰' && $P.group('纸').querySelector('.set-foot')?.textContent === '保存失败：资料库写不进去'"
ab eval "window.__fakeShell.settings.rejectChange = null; $P.pick('白')" >/dev/null
expect "再换一次存上了：那句话去掉" "$P.on() === '白' && !$P.group('纸').querySelector('.set-foot')"

# —— 对比度：次要小字在每种纸上——拉满和最透两头、窗口在前台和后台、窗口后面白和黑、选中的那一行——都过 4.5:1
for name in 米灰 白 淡蓝; do
  ab eval "$P.pick('$name')" >/dev/null
  expect "对比度：换成$name" "$P.on() === '$name'"
  for a in 75 100; do
    ab eval "$P.commit($a)" >/dev/null
    expect "对比度：$name 拉到 $a%" "$P.shown() === '$a%' && $P.see() === ($a < 100)"
    ab eval "$P.measure()" >/dev/null
  done
done
check "小字、红字在每种纸上（拉满和最透、前台和后台、窗口后面白和黑，选中的行、分组块、淡红底的按钮上）对比度都过 4.5:1（防：纸往回拉以后看不清）" "$P.count() > 0 && $P.bad.length === 0 || (console.log($P.bad), false)"

# —— 纸透出玻璃时：吸顶的条把底下的字糊掉；详情盖在列表上时，底下的列表藏起来
ab eval "$P.pick('米灰')" >/dev/null
expect "换回米灰" "$P.on() === '米灰'"
ab eval "$P.commit(75)" >/dev/null
expect "米灰拉到最透（75%）：纸透出玻璃" "$P.shown() === '75%' && $P.see()"
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "回到 X 的列表，第一条开着" "!!document.querySelector('.list-pane .item-row') && !!document.querySelector('.detail-pane .replies-bar')"
check "推文吸顶的评论区那一条：纸透着时把滚到底下的字糊掉（防：底下滚过去的评论透出来）" "$P.css($P.\$('.replies-bar'), 'backdropFilter').includes('blur')"
ab set viewport 760 800 >/dev/null
expect "窗口窄到一次只显示一栏：详情盖在列表上，滑完底下的列表藏起来（防：纸透着，详情底下透出列表的字）" "$P.win().dataset.detail === 'overlay' && $P.still() && $P.listHidden()"
check "详情还是垫同一份纸面" "$P.css($P.\$('.detail-pane'), 'backgroundImage') === $P.css($P.win(), 'backgroundImage')"
ab eval "$P.\$('.scrim').click()" >/dev/null
expect "点旁边关上详情：列表露出来" "$P.win().dataset.detail !== 'overlay' && !$P.listHidden()"

# —— 纸不透（白纸拉满）时什么都不变：列表不藏、吸顶的条不糊
ab set viewport 1440 900 >/dev/null
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "再打开设置，还在外观" "$T.title() === '外观'"
ab eval "$P.pick('白')" >/dev/null
expect "换成白纸拉满" "$P.on() === '白' && !$P.see()"
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "回到列表，开着的那条还在" "!!document.querySelector('.detail-pane .replies-bar') || !!document.querySelector('.list-pane .item-row')"
ab eval "document.querySelector('.list-pane .item-row')?.click()" >/dev/null
expect "打开一条" "!!document.querySelector('.detail-pane .replies-bar') || !!document.querySelector('.detail-pane .tweet-detail-text')"
check "纸不透：吸顶的条不糊（不白费力气）" "!document.querySelector('.replies-bar') || $P.css($P.\$('.replies-bar'), 'backdropFilter') === 'none'"
ab set viewport 760 800 >/dev/null
expect "纸不透：详情盖在列表上时列表照旧留着（和改纸以前一样）" "$P.win().dataset.detail === 'overlay' && $P.still() && !$P.listHidden()"
ab set viewport 1440 900 >/dev/null

# 别的检查从白纸开始：本机网页里记的那份清掉
ab eval "localStorage.removeItem('himind.paper'); true" >/dev/null
