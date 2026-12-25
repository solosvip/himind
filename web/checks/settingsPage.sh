# 网页检查：设置（browserCheck.sh 拼进来跑，第 1 段第 21 张工单）。
# 新原型里这四条检查改写过来：设置纵向留白、设置的底子、设置侧栏分组、设置分组的写法（按「收进来、沉淀、发出去、himind」分组，界面整理第 07 张）。
# 还有：齿轮、⌘,、菜单栏「设置」打开设置；搜设置；空间数字；在访达中显示；后台没开；Tab 的顺序和读屏念的名字；
# 各种窗口宽度、侧栏收起和浮出、减少动态效果在 settingsWidths.sh，「收集」那一页在 collectPage.sh。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page

if section 1 打开设置、搜设置、藏着的高级; then
# —— 打开设置：侧栏底部的齿轮、⌘,、菜单栏「设置」
check "齿轮那颗按钮写着「设置」" "$T.\$('[data-foot=settings]').getAttribute('aria-label') === '设置'"
ab eval "window.__listBefore = $T.listLook(); window.__openBefore = $T.\$('.win').dataset.detail + '|' + $T.\$('.item-row[data-selected]')?.dataset.itemId; $T.\$('[data-foot=settings]').click()" >/dev/null
expect "点侧栏底部的齿轮：到设置的第一页「收集」，工具栏写页名" "$T.title() === '收集' && !!$T.\$('.settings[data-tab=\"收集\"]')"
expect "设置右边内容区的字比侧栏大一号（外接的 1 倍屏上 13、12 号太小）：行名、组标题比侧栏的行大，说明比别处的说明大" "((px) => px($T.\$('.set-label')) > px($T.\$('.nav-row')) && px($T.\$('.set-group-t')) > px($T.\$('.nav-row')) && px($T.\$('.set-desc')) > parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--type-caption').trim().split(' ')[1]))((el) => parseFloat(getComputedStyle(el).fontSize))"
# 设置是专门的一页（2026-11-18 用户定）
check "侧栏整个换成设置的：顶上「返回」，来源、废纸篓、底部的齿轮都不出现" "!!$T.\$('.sb [data-leave]') && $T.\$('.sb [data-leave]').textContent === '返回' && !$T.\$('.sb [data-source]') && !$T.\$('.sb [data-foot]') && $T.\$('.sb').getAttribute('aria-label') === '设置'"
check "侧栏开着时工具栏上不再多一个「‹」（返回只有一处）" "!$T.visible($T.\$('.tb-setback button'))"
# 设置侧栏分组（新原型的检查）
check "侧栏下半截按想干什么分组列：收进来、沉淀、发出去、himind，没有页的组不列（防：找一项设置要一页页翻）" \
  "JSON.stringify($T.navGroups()) === JSON.stringify([['收进来', ['收集']], ['沉淀', ['AI 功能', '知识库', 'GitHub', '模型', '资料库', '备份', '统计']], \
  ['发出去', ['给其他 AI 用']], ['himind', ['外观', '快捷键', '关于']]])"
check "第一组的组名紧接在搜索框下面，不多空一截" "$T.box($T.\$('.set-nav-list > :first-child')).top - $T.box($T.\$('.set-nav .search-field')).bottom <= $T.px('--sp-12') + 0.5"
check "侧栏里现在这一页那一行选着" "$T.tab('收集').getAttribute('aria-current') === 'page' && !$T.tab('资料库').hasAttribute('aria-current')"
ab eval "$T.search('清晰度')" >/dev/null
expect "搜设置「清晰度」：只列收集，不带组名" \
  "$T.\$\$('.set-nav-sec').length === 0 && JSON.stringify($T.\$\$('.set-nav [data-tab]').map((r) => r.dataset.tab)) === '[\"收集\"]'"
ab eval "$T.search('手机收集')" >/dev/null
expect "照以前的页名搜「手机收集」：找到收集（防：换了名字，记着旧名字的搜不到）" "JSON.stringify($T.\$\$('.set-nav [data-tab]').map((r) => r.dataset.tab)) === '[\"收集\"]'"
ab eval "$T.search('开源')" >/dev/null
expect "搜「开源」：找到关于" "JSON.stringify($T.\$\$('.set-nav [data-tab]').map((r) => r.dataset.tab)) === '[\"关于\"]'"
ab eval "$T.\$('.set-nav input').focus()" >/dev/null
ab press Enter >/dev/null
expect "在搜索框里按回车：到找到的第一页" "$T.title() === '关于'"
ab eval "$T.search('找不到的设置')" >/dev/null
expect "搜不到：说一句没有和它有关的设置" "$T.\$('.set-nav-empty')?.textContent === '没有与「找不到的设置」相关的设置'"
ab eval "$T.\$('.set-nav input').focus()" >/dev/null
ab press Escape >/dev/null
expect "按 Esc：字清掉，分组又列回来" "$T.\$('.set-nav input').value === '' && $T.navGroups().length === 4"
ab eval "$T.tab('资料库').click(); $T.tab('模型').click(); $T.tab('关于').click()" >/dev/null
expect "在设置里换着看几页" "$T.title() === '关于'"
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "点侧栏顶上的「返回」：一下就回到全部推文（设置里换页不记步）" "$T.title() === '全部推文' && !$T.\$('.settings')"
check "回来时进设置之前开着的那条还开着、还选着" "$T.\$('.win').dataset.detail + '|' + $T.\$('.item-row[data-selected]')?.dataset.itemId === window.__openBefore"
expect "离开设置：列表那一栏和进设置之前一样宽、一样的底子（设置的样式不带坏列表）" "$T.listLook() === window.__listBefore"
ab eval "$T.key('Comma', ',')" >/dev/null
expect "按 ⌘,：回到设置，还是上次看的那一页" "$T.title() === '关于'"
ab eval "$T.key('BracketLeft', '[')" >/dev/null
expect "⌘[ 和「返回」一样退回全部推文" "$T.title() === '全部推文'"
ab eval "$T.key('Comma', ',')" >/dev/null
expect "再按 ⌘," "$T.title() === '关于'"
# 不用 ab press：后台浏览器里没人接的 Esc 会让整页变成「藏着」，之后设置页就不再隔几秒问后台（2026-11-18 碰到）
ab eval "$T.key('Escape', 'Escape', { metaKey: false })" >/dev/null
expect "在设置里按 Esc：也回到全部推文" "$T.title() === '全部推文'"
ab eval "$T.fake().command('openSettings')" >/dev/null
expect "菜单栏里点「设置」（外框说 openSettings）：到设置" "$T.title() === '关于'"

# —— 藏着的「高级」（待定第 37 张）：⌥⌘, 才露出来、记在后台；「隐藏高级设置」收回去
check "平常设置里没有「高级」（防：只给少数人用的导入旧推文摆在每个人的设置里）" "!$T.tab('高级') && $T.settings().advanced === false"
ab eval "$T.key('Comma', '≤', { altKey: true })" >/dev/null
expect "按 ⌥⌘,：侧栏最下面多出「高级」并直接打开它，后台记下了（防：开过一次，下回又藏回去）" "$T.title() === '高级' && $T.\$\$('.sb [data-tab]').at(-1)?.dataset.tab === '高级' && $T.settings().advanced === true"
ab eval "$T.row('隐藏高级设置').querySelector('button').click()" >/dev/null
expect "点最下面的「隐藏高级设置」：「高级」没了，回到设置的第一页，后台也记下了" "!$T.tab('高级') && $T.title() === '收集' && $T.settings().advanced === false"
ab eval "$T.fake().command('openAdvanced')" >/dev/null
expect "菜单栏里按住 ⌥ 点「高级设置」（外框说 openAdvanced）：一样到「高级」" "$T.title() === '高级' && $T.settings().advanced === true"
ab eval "$T.row('隐藏高级设置').querySelector('button').click()" >/dev/null
expect "再收回去" "!$T.tab('高级')"
ab eval "$T.settings().advanced = true; $T.fake().setOnline(false); $T.fake().setOnline(true)" >/dev/null
expect "后台记着露出来（比如别的窗口打开过）：后台又在了时再问一回，侧栏跟着有「高级」（开窗口时也这样问）" "!!$T.tab('高级')"
ab eval "$T.settings().advanced = false; $T.fake().setOnline(false); $T.fake().setOnline(true)" >/dev/null
expect "后台记着藏着：又没了" "!$T.tab('高级')"
ab eval "$T.tab('关于').click()" >/dev/null
expect "回到「关于」" "$T.title() === '关于'"
ab eval "$T.tab('资料库').click()" >/dev/null
expect "点侧栏的「资料库」：换到资料库" "$T.title() === '资料库' && !!$T.\$('.settings .set-store-legend')"

no_page_errors "设置：打开、搜设置、藏着的高级"
fi

# —— 设置纵向留白、设置的底子、设置分组的写法（新原型的检查），每一页都看
if section 2 每一页的样子; then
enter_settings 收集
expect "进了设置（检查自己的准备）" "$T.title() === '收集'"
# 右边比一行还高的（外观的纸样）照它撑开，上下留白照这一行的
set_h="((r) => $T.px(r.dataset.two === undefined ? '--h-set-row' : '--h-set-row-2'))"
out_h="((c) => $T.box(c).height + parseFloat($T.css(c, 'marginTop')) + parseFloat($T.css(c, 'marginBottom')))"
end_h="((r) => Math.max(0, ...[...(r.querySelector('.set-end')?.children ?? [])].map((c) => Math.round(($out_h)(c)))))"
pad_h="((r) => parseFloat($T.css(r, 'paddingTop')) + parseFloat($T.css(r, 'paddingBottom')))"
row_h="((r) => Math.max(($set_h)(r), ($end_h)(r) + ($pad_h)(r)))"
bad_rows="$T.\$\$('.settings .set-row').filter((r) => Math.round($T.box(r).height) !== ($row_h)(r)) \
  .map((r) => [r.dataset.row, $T.box(r).height, ($row_h)(r)])"
# 防：说明里有小一号的字（路径）把那一行撑高 1 像素，名字跟着偏半像素
plain_rows="$T.\$\$('.settings .set-row[data-two]').filter((r) => Math.round($T.box(r).height) === ($set_h)(r))"
label_top="$plain_rows.map((r) => $T.box(r.querySelector('.set-label')).top - $T.box(r).top)"
drawn="$T.\$\$('.settings .set-card').length > 0 && !$T.\$('.settings').textContent.includes('正在')"
for page in 收集 浏览器插件 iPhone Telegram 'GitHub 星标' 'AI 功能' 模型 资料库 '给其他 AI 用' 外观 关于; do
  checks "await $T.goPage('$page'); await $T.until(() => $drawn)" \
    "$page：画出来了" "$drawn" \
    "$page：每个分组块里第一行、最后一行的字离块边至少 12（块不另加边距，留白是行自己的，和行与行之间一样）" \
    "$T.tight().length === 0 || JSON.stringify($T.tight())" \
    "$page：组与组隔 32，组标题的字到分组块 12" \
    "$T.groupGaps().every((x) => x === 32) && $T.headToCard().every((x) => x === 12)" \
    "$page：组标题半粗深色（设置页的字那档，比别处大一号），和行里的字对齐；整组的说明收在标题后面的 ⓘ 里，和标题在一条线上" \
    "$T.headProblems().length === 0 || JSON.stringify($T.headProblems())" \
    "$page：组下面没有小字（说明都在标题下面；这几页没有要提醒的话）" \
    "$T.\$\$('.settings .set-foot').length === 0" \
    "$page：分组块是浅灰、没有阴影，直接放在纸上（中间不垫白板）" \
    "$T.\$\$('.settings .set-card').every((c) => $T.css(c, 'backgroundColor') === $T.bg('--c-group') \
      && $T.css(c, 'boxShadow') === 'none') \
      && $T.css($T.\$('.settings'), 'backgroundColor') === 'rgba(0, 0, 0, 0)' \
      && $T.css($T.\$('.list-pane .scroller'), 'backgroundColor') === 'rgba(0, 0, 0, 0)'" \
    "$page：纸上的次要小字都用玻璃上那档灰" \
    "$T.glassText().every((x) => $T.css(x, 'color') === $T.color('--c-text-2-glass'))" \
    "$page：窗口 1440 宽时分组块 800 宽（新原型量的），居中在列表那一栏里" \
    "$T.\$\$('.settings .set-card').every((c) => Math.round($T.box(c).width) === 800)" \
    "$page：一行 48 高、带说明的 68（令牌 h-set-row、h-set-row-2）" \
    "$bad_rows.length === 0 || JSON.stringify($bad_rows)" \
    "$page：带说明的每一行（没被右边撑高的），名字离行顶一样远，不差半像素" \
    "new Set($label_top).size <= 1 || JSON.stringify($label_top)"
done
check "次要小字在白纸上的分组块里过 4.5:1" "$T.ratio($T.rgba($T.color('--c-text-2-glass')), $T.over($T.rgba($T.bg('--c-group')), [255, 255, 255])) >= 4.5"
no_page_errors "设置的每一页"

fi

if section 3 资料库、后台没开、关于、Tab 的顺序; then
enter_settings 关于
expect "进了设置（检查自己的准备）" "$T.title() === '关于'"
# —— 资料库：位置、在访达中显示、空间
ab eval "$T.tab('资料库').click()" >/dev/null
expect "位置写着资料库文件夹的完整路径" "$T.row('位置').querySelector('.set-mono').textContent === $T.settings().libraryPath"
check "灰块里的「在访达中显示」是白底带轻影（灰上不叠灰）" "(() => { const b = $T.row('位置').querySelector('.button'); return $T.css(b, 'backgroundColor') === $T.bg('--c-block') && $T.css(b, 'boxShadow') !== 'none'; })()"
check "已用空间和各部分的数和后台说的一样（按 1000 进位，和访达一样）" "$T.row('已用空间').querySelector('.set-val').textContent === '2.1 GB' && JSON.stringify($T.\$\$('.set-store-legend li').map((li) => li.textContent)) === JSON.stringify(['收藏（正文、图片、视频）1.7 GB', '数据库90 MB', '缓存224 MB', '本地模型未下载', '其他2.1 MB'])"
check "分段条：占了空间的才画一段，读屏念得出各部分" "$T.\$\$('.set-store-bar > i').length === 4 && $T.\$('.set-store-bar').getAttribute('aria-label').startsWith('收藏（正文、图片、视频） 1.7 GB')"
# 已用空间（第 1 段第 46 张）：大的资料库数一遍要几分钟，后台先给上回数的、在后台重数
reopen_library="$T.tab('关于').click(); setTimeout(() => $T.tab('资料库').click(), 50)"
storage_asked="$T.sent('request').filter((m) => m.path === '/v1/library/storage').length"
check "数完了：「已用空间」下面不写什么时候数的" "!$T.row('已用空间').querySelector('[data-note=重数]')"
ab eval "Object.assign($T.settings().storageCount, { measuring: true, measuredAt: new Date(Date.now() - 3 * 60_000).toISOString() }); $reopen_library" >/dev/null
expect "后台在重数：先显示上回数的，下面写「3分钟前的结果，正在重新计算」（防：打开设置要等几分钟数完才有数）" "$T.row('已用空间')?.querySelector('[data-note=重数]')?.textContent === '3分钟前的结果，正在重新计算' && $T.row('已用空间').querySelector('.set-val').textContent === '2.1 GB'"
ab eval "window.__asked = $storage_asked; $T.settings().storage.items += 1e9; Object.assign($T.settings().storageCount, { measuring: false, measuredAt: new Date().toISOString() })" >/dev/null
expect "重数完了：隔一会儿自己再要，换成新的数，那一句不见了（防：一直显示几分钟前的数）" "$storage_asked > window.__asked && !$T.row('已用空间').querySelector('[data-note=重数]') && $T.row('已用空间').querySelector('.set-val').textContent === '3.1 GB'"
ab eval "window.__asked = $storage_asked" >/dev/null
ab wait 800 >/dev/null  # 检查里隔 0.2 秒问一次（假后台的 quickPolls.ts），这么久够它问四回
check "数完了就不再隔一会儿要（防：设置页开着一直叫后台数）" "$storage_asked === window.__asked"
ab eval "Object.assign($T.settings().storageCount, { measuring: true, measuredAt: null }); $reopen_library" >/dev/null
expect "一回都没数过、还没数完：写「正在计算」，不画分段条" "$T.row('已用空间')?.querySelector('.set-val')?.textContent === '正在计算' && $T.\$\$('.set-store-bar > i').length === 0"
ab eval "$T.settings().storage.items -= 1e9; Object.assign($T.settings().storageCount, { measuring: false, measuredAt: new Date().toISOString() })" >/dev/null
expect "数完了：自己换成数好的" "$T.row('已用空间').querySelector('.set-val').textContent === '2.1 GB' && $T.\$\$('.set-store-bar > i').length === 4"
ab eval "$T.settings().hold('reveal'); $T.row('位置').querySelector('.button').click()" >/dev/null
expect "点「在访达中显示」：只叫外框显示资料库（网页给不了路径），按钮换成呼吸的小点" "$T.sent('reveal').length === 1 && $T.sent('reveal')[0].what === 'library' && !!$T.row('位置').querySelector('.button .status-dot')"
ab eval "$T.settings().release('reveal')" >/dev/null
expect "外框说显示好了：按钮恢复" "$T.settings().revealed === 1 && !$T.row('位置').querySelector('.button .status-dot')"
ab eval "$T.settings().hold('/v1/library/storage'); $T.tab('模型').click()" >/dev/null
expect "换一页" "$T.title() === '模型'"
ab eval "$T.tab('资料库').click()" >/dev/null
expect "再进来、后台还没回：先照上次读到的画，不闪成「正在计算」（待定第 76 张）" "$T.row('已用空间').querySelector('.set-val').textContent === '2.1 GB' && $T.\$\$('.set-store-bar > i').length === 4"
ab eval "$T.settings().storage.items = 3.4e9; $T.settings().release('/v1/library/storage')" >/dev/null
expect "数完了：数字和分段条出来" "$T.row('已用空间').querySelector('.set-val').textContent === '3.7 GB' && $T.\$\$('.set-store-bar > i').length === 4"

# —— 后台没开
ab eval "$T.fake().setOnline(false)" >/dev/null
expect "后台没开：顶上说一句，在访达中显示点不了" \
  "$T.\$('.settings .set-offline')?.textContent.includes('无法连接后台') === true && $T.row('位置').querySelector('.button').disabled \
  && !$T.\$('.list-pane .app-offline')"
check "后台没开时不画「列表先停在这里」那句（那是列表的）" "!$T.\$('.app-offline')"
ab eval "$T.fake().setOnline(true)" >/dev/null
expect "后台起来：自己接上，按钮又能点" "!$T.\$('.settings .set-offline') && !$T.row('位置').querySelector('.button').disabled"
no_page_errors "资料库页"

# —— 关于：开源软件
ab eval "$T.tab('关于').click()" >/dev/null
expect "关于：列着 himind 里带的开源软件、版本和许可，许可能点开" "JSON.stringify($T.\$\$('.settings [data-group=开源软件] .set-label').map((l) => l.textContent)) === JSON.stringify(['libwebp 1.6.0', 'React 19.3.1', 'React DOM 19.3.1', 'scheduler 0.28.0', 'Video.js 10.7.0', 'react-compiler-runtime 1.0.0', 'restic 0.19.1']) && $T.\$\$('.settings .set-link').every((a) => a.href.startsWith('https://') && !a.target)"

# —— Tab 的顺序、读屏念的名字
ab eval "$T.tab('资料库').click()" >/dev/null
expect "回到资料库" "$T.title() === '资料库' && !!$T.row('导出到')"
check "设置里能按的都有名字（读屏念得出来），都能用 Tab 挪到" "$T.\$\$('.settings :is(button, input, a)').every((el) => (el.getAttribute('aria-label') || el.textContent.trim()) && el.tabIndex >= 0)"
ab eval "$T.row('位置').querySelector('.button').focus()" >/dev/null
ab press Tab >/dev/null
check "Tab 从「在访达中显示」往下先到「导出」标题后面的 ⓘ（键盘也读得到说明）" "document.activeElement === $T.group('导出')?.querySelector('.set-info')"
ab press Tab >/dev/null
check "再按 Tab 到「导出到」的下拉框（照从上到下的顺序）" "document.activeElement === $T.row('导出到')?.querySelector('.select')"
ab eval "$T.\$('.set-nav input').focus()" >/dev/null
ab press Tab >/dev/null
check "侧栏里 Tab 从「搜索设置」挪到分页那几行（第一行收集）" "document.activeElement?.dataset.tab === '收集'"
no_page_errors "设置：资料库、关于、Tab 的顺序"
fi
