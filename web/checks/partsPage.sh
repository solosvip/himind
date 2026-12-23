# 网页检查的设计规范页（browserCheck.sh 拼进来跑，第 1 段第 07 张工单）：design.html 摆着每个公用零件，
# 这里用真鼠标、真键盘按一遍：按下就有反馈、分隔线画得出来、开关和分段切换键盘能用、能点的地方够大。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null  # 自己设窗口大小：分几路跑时，前一个脚本可能改过（原来进来时是 1440×900）
ab open "http://127.0.0.1:$port/web/design.html" >/dev/null
browser_open=1
ab wait --fn "!!document.querySelector('[data-part=\"list-row\"]')" >/dev/null 2>&1 || true
ab eval "$(cat $here/partsHelpers.js)" >/dev/null
P=window.__parts

# 真鼠标：挪开（左上角是页面留白，什么都没碰到）、挪到某个零件正中
mouse_away() { ab mouse move 4 4 >/dev/null; sleep 0.2; }
mouse_to() {
  local xy
  xy=$(ab eval "$P.center($1)")
  xy=${xy//\"/}
  ab mouse move ${=xy} >/dev/null
  sleep 0.2
}
look() { ab eval "$P.look($1)"; }
# 量到停稳为止，不固定等：机器挤时颜色过渡走得慢，固定等 0.2 秒量到的可能还是半路上、甚至还没动的颜色（待定 93）。
# 每回隔 0.1 秒，最多量 30 回（约 3 秒）；到点还不对就交出最后量到的，照样报出来
look_settled() {  # 连着两回一样
  local now before=""
  for _ in {1..30}; do now=$(look $1); [[ -n $before && $now == $before ]] && break; before=$now; sleep 0.1; done
  print -r -- $now
}
look_changed() {  # 和 $2 不一样了、又停稳了
  local now before=$2
  for _ in {1..30}; do now=$(look $1); [[ $now != $2 && $now == $before ]] && break; before=$now; sleep 0.1; done
  print -r -- $now
}
look_back() {  # 回到 $2 了
  local now
  for _ in {1..30}; do now=$(look $1); [[ $now == $2 ]] && break; sleep 0.1; done
  print -r -- $now
}
# 按钮按下就有反馈：悬停和平时不一样，按下去又和悬停不一样，松开回到悬停的样子
feels() {
  local name=$1 el=$2 rest hover down up
  mouse_away; rest=$(look_settled $el)
  mouse_to $el; hover=$(look_changed $el $rest)
  # 按下、松开都等过渡（dur-fast）走完再看：只变字色的按钮，字色是慢慢过去的，马上看还是原来的色
  ab mouse down >/dev/null; down=$(look_changed $el $hover)
  ab mouse up >/dev/null; up=$(look_back $el $hover)
  [[ $hover != $rest && $down != $hover && $up == $hover ]] || { print -r -- "✗ $name：平时 $rest；悬停 $hover；按下 $down；松开 $up"; return 1; }
  print -r -- "✓ $name"
}
# 不能点的：悬停、按下都和平时一样
still() {
  local name=$1 el=$2 rest hover down
  mouse_away; rest=$(look $el)
  mouse_to $el; hover=$(look $el)
  ab mouse down >/dev/null; sleep 0.2; down=$(look $el); ab mouse up >/dev/null
  [[ $hover == $rest && $down == $rest ]] || { print -r -- "✗ $name：平时 $rest；悬停 $hover；按下 $down"; return 1; }
  print -r -- "✓ $name"
}

check "设计规范页打开了：按钮、玻璃上的按钮、小零件、输入框和开关、列表的行、图标都在" "['buttons', 'capsules', 'small', 'fields', 'rows', 'icons'].every((id) => !!document.getElementById('ds-' + id))"

# —— 按下就有反馈（原型的「按下就有反馈」检查改写过来）
feels "主要按钮：悬停盖一层灰，按下换深一档的强调色" "$P.part('button-primary')"
feels "次要按钮：悬停深一点，按下再盖一层灰" "$P.part('button-secondary')"
feels "危险按钮：悬停、按下各盖一层灰" "$P.part('button-danger')"
feels "一段字的按钮：悬停加下划线，按下字变深" "$P.part('button-plain')"
# 一段字的链接：真鼠标点下去松手就是点了链接，检查里拦住、不让设计规范页跳走（正式版里外框交给浏览器打开）
ab eval "window.addEventListener('click', (e) => { if (e.target.closest('[data-part=text-link]')) e.preventDefault(); }, true); true" >/dev/null
feels "一段字的链接：和一段字的按钮一样，悬停加下划线，按下字变深" "$P.part('text-link')"
check "一段字的链接和一段字的按钮同一种字色、同一种字" "getComputedStyle($P.part('text-link')).color === getComputedStyle($P.part('button-plain')).color && getComputedStyle($P.part('text-link')).font === getComputedStyle($P.part('button-plain')).font && location.pathname.endsWith('/design.html')"
feels "玻璃上的圆按钮：悬停出浅灰圆，按住再深一点" "$P.part('cap-button')"
feels "行里的小按钮：悬停出浅灰圆，按住再深一点" "$P.part('row-button')"
feels "整颗能点的标签胶囊：悬停、按下都有反馈" "$P.tagButton('整颗能点')"
still "不能点的主要按钮：鼠标碰它不变" "$P.part('button-primary-disabled')"
still "不能点的次要按钮：鼠标碰它不变" "$P.part('button-secondary-disabled')"
still "在做的主要按钮：鼠标碰它不变" "$P.part('button-primary-busy')"
still "在做的玻璃上的圆按钮：鼠标碰它不变" "$P.part('cap-button-busy')"
still "在做的行里小按钮：鼠标碰它不变" "$P.part('row-button-busy')"
check "在做的圆按钮、行里小按钮：图标换成呼吸的小点，读屏念「在忙」，焦点还能停上去" "['cap-button-busy', 'row-button-busy'].every((n) => !!$P.part(n).querySelector('.status-dot[data-state=running]') && !$P.part(n).querySelector('svg') && $P.part(n).getAttribute('aria-busy') === 'true' && !$P.part(n).disabled)"

ab eval "window.__clicksBefore = $P.clicks()" >/dev/null
mouse_to "$P.part('button-primary-busy')"; ab mouse down >/dev/null; ab mouse up >/dev/null
check "在做的按钮点了不算（换成呼吸的小点）" "$P.clicks() === window.__clicksBefore && !!$P.part('button-primary-busy').querySelector('.status-dot[data-state=running]')"
mouse_to "$P.part('button-primary')"; ab mouse down >/dev/null; ab mouse up >/dev/null
check "别的按钮照常点得动" "$P.clicks() === window.__clicksBefore + 1"

mouse_to "$P.row(2)"; ab mouse down >/dev/null
check "列表的行：按下的那一刻就是选中的灰，不等松手" "$P.row(2).hasAttribute('data-pressed') && $P.rowBg(2) === $P.token('--c-select')"
ab mouse up >/dev/null; sleep 0.1
check "列表的行：松手以后按下的样子收掉，这一行选中了" "!$P.row(2).hasAttribute('data-pressed') && $P.row(2).hasAttribute('data-selected')"
mouse_to "$P.row(3).querySelector('button')"; ab mouse down >/dev/null
check "按的是行里的小按钮：这一行不算按下" "!$P.row(3).hasAttribute('data-pressed')"
ab mouse up >/dev/null
mouse_to "$P.row(3)"; ab mouse down right >/dev/null
check "右键按下：是叫菜单，不算按下" "!$P.row(3).hasAttribute('data-pressed')"
ab mouse up right >/dev/null
mouse_to "$P.row(0)"; ab mouse down >/dev/null
ab eval "$P.row(0).dispatchEvent(new Event('dragstart', { bubbles: true }))" >/dev/null
check "按下以后拖走：按下的样子收掉" "!$P.row(0).hasAttribute('data-pressed')"
ab mouse up >/dev/null
mouse_to "$P.row(2)"; ab mouse down >/dev/null; ab mouse up >/dev/null
mouse_away
check "第 5 行：选中但焦点在别的栏，灰块淡一档" "$P.rowBg(4) === $P.token('--c-select-quiet') && $P.rowBg(2) === $P.token('--c-select')"

# —— 分隔线画得出来（原型的同名检查改写过来）：线是 1 高的背景条，直接写 0.5 高时，行的下边落在整数位置上浏览器就不画
check "列表的行：没挨着选中的那几行，分隔线的背景条至少 1 高" "[0, 5].every((i) => $P.lineHeight($P.row(i)) >= 1)"
check "选中的那一行和它上面一行：上下两条线藏掉，不出现「灰块、一条缝、一条线」" "$P.lineHeight($P.row(2)) === 0 && $P.lineHeight($P.row(1)) === 0 && $P.lineHeight($P.row(4)) === 0 && $P.lineHeight($P.row(3)) === 0"
mouse_to "$P.row(0)"
check "悬停的那一行：上下两条线也藏掉" "$P.lineHeight($P.row(0)) === 0 && $P.rowBg(0) === $P.token('--c-hover')"
mouse_away

# —— 开关、分段切换：鼠标、键盘都能用
mouse_to "$P.switchNamed('开着的开关')"; ab mouse down >/dev/null; ab mouse up >/dev/null; sleep 0.4
check "开关：点一下关掉，白圆点滑回左边" "$P.switchNamed('开着的开关').getAttribute('aria-checked') === 'false' && $P.switchNamed('开着的开关').firstChild.offsetLeft === $P.px('--sp-2')"
ab press Space >/dev/null; sleep 0.4
check "开关：按空格又打开，白圆点滑到右边" "$P.switchNamed('开着的开关').getAttribute('aria-checked') === 'true' && $P.switchNamed('开着的开关').firstChild.offsetLeft === $P.px('--switch-w') - $P.px('--switch-knob') - $P.px('--sp-2')"
mouse_to "$P.switchNamed('不能拨（关着）')"; ab mouse down >/dev/null; ab mouse up >/dev/null
check "不能拨的开关：点了不变" "$P.switchNamed('不能拨（关着）').getAttribute('aria-checked') === 'false'"

# —— 滑块（第 21 张工单）：键盘挪一格就算定下来；不能拖的变淡
ab eval "$P.\$('[data-part=slider] input').focus()" >/dev/null
ab press ArrowRight >/dev/null
check "滑块：键盘 → 挪一格就算定下来（存的那一档跟着变）" "$P.\$('[data-part=slider] input').value === '81' && $P.\$('[data-part=slider] .slider-ends').textContent.includes('存的是 81')"
check "不能拖的滑块：点不了、整条变淡" "(() => { const off = document.querySelectorAll('.slider-input')[1]; return off.disabled && getComputedStyle(off).opacity === '0.45'; })()"
lens="$P.\$('[aria-label=\"看哪些\"] .segmented-lens').getBoundingClientRect()"
mouse_to "$P.radio('看哪些', '未读')"; ab mouse down >/dev/null; ab mouse up >/dev/null; sleep 0.5
check "分段切换：点「未读」选中它，灰色小胶囊滑到它底下" "$P.radio('看哪些', '未读').getAttribute('aria-checked') === 'true' && Math.abs($lens.left - $P.radio('看哪些', '未读').getBoundingClientRect().left) < 0.5 && Math.abs($lens.width - $P.radio('看哪些', '未读').getBoundingClientRect().width) < 0.5"
ab press ArrowRight >/dev/null
check "分段切换：按 → 换到下一格，焦点跟着过去" "$P.radio('看哪些', '星标').getAttribute('aria-checked') === 'true' && document.activeElement === $P.radio('看哪些', '星标')"
ab press Home >/dev/null
check "分段切换：按 Home 回到第一格；Tab 进来只停在选中的那一格" "$P.radio('看哪些', '全部').getAttribute('aria-checked') === 'true' && $P.radio('看哪些', '全部').tabIndex === 0 && $P.radio('看哪些', '星标').tabIndex === -1"
mouse_to "$P.radio('不能换', '未读')"; ab mouse down >/dev/null; ab mouse up >/dev/null
check "不能换的分段切换：点了不变，字是灰的" "$P.radio('不能换', '全部').getAttribute('aria-checked') === 'true' && $P.radio('不能换', '未读').getAttribute('aria-checked') === 'false' && getComputedStyle($P.radio('不能换', '未读')).color === $P.token('--c-text-3')"
mouse_to "$P.radio('有一格不能选', '未读')"; ab mouse down >/dev/null; ab mouse up >/dev/null
ab eval "$P.radio('有一格不能选', '全部').focus()" >/dev/null
ab press ArrowRight >/dev/null
check "有一格不能选的分段切换：那一格字是灰的、点了不变；按 → 跳过它到「星标」，焦点跟着过去" "$P.radio('有一格不能选', '未读').disabled && getComputedStyle($P.radio('有一格不能选', '未读')).color === $P.token('--c-text-3') && $P.radio('有一格不能选', '星标').getAttribute('aria-checked') === 'true' && document.activeElement === $P.radio('有一格不能选', '星标')"
ab press ArrowLeft >/dev/null
check "有一格不能选：按 ← 又跳过它回到「全部」" "$P.radio('有一格不能选', '全部').getAttribute('aria-checked') === 'true' && $P.radio('有一格不能选', '未读').getAttribute('aria-checked') === 'false'"

# —— 键盘焦点看得见；鼠标点的不画
ab eval "$P.part('button-primary').focus()" >/dev/null
ab press Tab >/dev/null
check "用 Tab 挪到的按钮：外面一圈强调色" "document.activeElement.matches('.button') && document.activeElement !== $P.part('button-primary') && getComputedStyle(document.activeElement).outlineStyle === 'solid' && getComputedStyle(document.activeElement).outlineColor === $P.token('--c-focus')"
mouse_to "$P.part('button-secondary')"; ab mouse down >/dev/null; ab mouse up >/dev/null
check "鼠标点的按钮：不画那一圈" "document.activeElement === $P.part('button-secondary') && getComputedStyle(document.activeElement).outlineStyle === 'none'"

# —— 搜索框：聚焦白底细边、有字出清除、Esc 清空
mouse_to "$P.part('search')"; ab mouse down >/dev/null; ab mouse up >/dev/null
ab keyboard type "推特" >/dev/null; sleep 0.2
check "搜索框聚焦：白底加一条细边，快捷键提示藏起来，有字时右边出清除" "getComputedStyle($P.searchField()).backgroundColor === $P.token('--c-block') && getComputedStyle($P.searchField()).boxShadow !== 'none' && !$P.searchField().querySelector('kbd') && !!$P.searchField().querySelector('.search-field-clear') && $P.part('search').value === '推特'"
mouse_to "$P.searchField().querySelector('.search-field-clear')"; ab mouse down >/dev/null; ab mouse up >/dev/null
check "点清除：字没了，焦点还在搜索框里" "$P.part('search').value === '' && document.activeElement === $P.part('search')"
ab keyboard type "x" >/dev/null; ab press Escape >/dev/null
check "搜索框里按 Esc：有字先清空" "$P.part('search').value === ''"
mouse_away

# —— 能点的地方够大（DESIGN.md hit-min）
check "页面上能点的东西都不小于 hit-min（看着小的按钮，点的范围也撑到它）" "$P.tooSmall().length === 0 || $P.tooSmall()"

# —— 图标：全部画得出来，四档大小照令牌
check "全部图标都画出来了（$(ab eval "document.querySelectorAll('.ds-icon').length") 个），每个都有宽有高" "$P.\$\$('.ds-icon svg').length > 80 && $P.\$\$('.ds-icon svg').every((svg) => svg.getBoundingClientRect().width > 0 && svg.getBoundingClientRect().height > 0)"
check "同一个图标的四档大小：画出来的高和这一档的点号成正比（令牌 icon-sm、md、lg、xl）" "(() => { const r = ['sm', 'md', 'lg', 'xl'].map((s) => $P.\$('[data-icon-size=' + s + '] svg').getBoundingClientRect().height / $P.px('--icon-' + s)); return r.every((x) => Math.abs(x - r[0]) < 0.01); })()"
