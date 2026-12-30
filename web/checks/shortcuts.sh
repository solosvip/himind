# 网页检查：设置「快捷键」（browserCheck.sh 拼进来跑，待定第 40 张）。
# 「?」打开这一页、打字时不认；有哪几组；点一颗键再按一组键就换上、马上管用、悬停说明和菜单栏跟着写、存进后台；
# 撞了先问、替换能撤销；系统占着的、固定的、打字会误触的不给用；恢复默认；没存上退回；输入框里 ⌘Z 永远归输入框；
# 几种窗口宽度里，走完每一步下面的行一像素都不动。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "localStorage.removeItem('himind.shortcuts'); $(cat $here/settingsHelpers.js); $(cat $here/shortcutsHelpers.js)" >/dev/null
T=window.__set
K=window.__keys
expect "X 的列表开着一条" "!!$K.\$('.item-row[data-selected]')"
# 按「?」到快捷键页（检查自己的准备）
to_keys() {
  ab eval "$K.press('shift+Slash')" >/dev/null
  expect "到快捷键页（检查自己的准备）" "$T.title() === '快捷键' && $K.\$\$('.key-row').length > 0"
}
# 把「$1」的键换成 $2，换好以后格子里写着 $3（检查自己的准备）
rekey() {
  ab eval "$K.open('$1')" >/dev/null
  expect "点开「$1」（检查自己的准备）" "$K.step('$1') === 'recording'"
  ab eval "$K.press('$2')" >/dev/null
  expect "「$1」换成 $3（检查自己的准备）" "$K.keys('$1') === '$3'"
}

if section 1 打开、有哪些; then
check "没改过：行上的星星写着 S，菜单栏照默认的键" "$K.starTip() === 'S' && $K.menuKey('find') === 'cmd+KeyF' && $K.menuKey('toggleSidebar') === 'alt+cmd+KeyS'"

# —— 「?」打开
ab eval "const box = document.createElement('input'); box.id = 'typing'; document.body.append(box); box.focus(); $K.press('shift+Slash', box); box.remove(); true" >/dev/null
check "在输入框里打问号：不打开快捷键页（防：写搜索词写到一半跳走）" "$T.title() !== '快捷键'"
ab eval "$K.press('shift+Slash')" >/dev/null
expect "按「?」：打开设置的「快捷键」" "$T.title() === '快捷键' && $T.tab('快捷键').getAttribute('aria-current') === 'page'"
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "「返回」：回到原来的列表，原来那条还开着" "!!$K.\$('.item-row[data-selected]')"
ab eval "$K.press('shift+Slash')" >/dev/null
expect "再按「?」" "$T.title() === '快捷键'"

# —— 有哪些
check "从上到下是浏览、整理、搜索、窗口、鼠标和触控板、视频、图片、恢复默认" "JSON.stringify($K.\$\$('.settings > .set-group').map((g) => g.dataset.group)) === JSON.stringify(['浏览', '整理', '搜索', '窗口', '鼠标和触控板', '视频', '图片', '恢复默认'])"
check "「存到知识库」平时按 L，能改" "$K.keys('存到知识库') === 'L'"
check "能改的都写着键，没有一行是空的" "$K.\$\$('.key-row:not([data-fixed])').length === 23
  && $K.\$\$('.key-row:not([data-fixed])').every((one) => $K.keys(one.dataset.row) !== '')"
check "「上一条」两种写法：↑ 固定，K 能改；「查看快捷键」写「?」" "$K.row('上一条').textContent === '上一条↑或K' && $K.keys('上一条') === 'K' && $K.keys('查看快捷键') === '?'"
check "没改过：没有「恢复默认」的小按钮，「全部恢复默认」点不了" "!$K.\$('.key-row .row-button') && $K.button('恢复所有快捷键', '全部恢复默认').disabled && $K.row('恢复所有快捷键').textContent.includes('当前均为默认设置')"
ab eval "$T.search('键盘')" >/dev/null
expect "搜「键盘」：只剩快捷键" "JSON.stringify($T.\$\$('.set-nav [data-tab]').map((r) => r.dataset.tab)) === '[\"快捷键\"]'"
ab eval "$T.search('')" >/dev/null

no_page_errors "快捷键：打开、有哪些"
fi

if section 2 换一组键; then
to_keys
# —— 换一组键
ab eval "$K.row('标星或取消标星').scrollIntoView({ block: 'center', behavior: 'instant' }); $K.keep(); $K.open('标星或取消标星')" >/dev/null
expect "点标星的 S：变成「请按下新的快捷键」，左边写怎么取消，下面的行不动" "$K.step('标星或取消标星') === 'recording' && $K.asking('标星或取消标星') === '请按下新的快捷键' && $K.hint('标星或取消标星') === '按 Esc 取消' && $K.still()"
ab eval "$K.hold()" >/dev/null
expect "按住 ⌘：格子里写 ⌘" "$K.asking('标星或取消标星') === '⌘'"
ab eval "$K.release()" >/dev/null
expect "松开：又是「请按下新的快捷键」（防：松开了还留着 ⌘）" "$K.asking('标星或取消标星') === '请按下新的快捷键'"
check "按 ⌘Q：网页接住（真窗口里不会退出 himind）" "$K.press('cmd+KeyQ')"
expect "⌘Q：红字说被系统占用，接着等按" "$K.wrong('标星或取消标星') && $K.hint('标星或取消标星') === '⌘Q 已被系统占用' && $K.step('标星或取消标星') === 'recording' && $K.still()"
ab eval "$K.press('cmd+Digit1')" >/dev/null
expect "⌘1：说固定用在哪，窗口不跳去别处（防：改着键，页面被 ⌘1 切走）" "$K.hint('标星或取消标星') === '⌘1 已固定用于「切换侧栏」' && $T.title() === '快捷键'"
ab eval "$K.press('Escape')" >/dev/null
expect "Esc：不改了，还是 S，还在这一页（防：Esc 连设置一起退出）" "$K.step('标星或取消标星') === 'idle' && $K.keys('标星或取消标星') === 'S' && $T.title() === '快捷键'"
ab eval "$K.open('标星或取消标星')" >/dev/null
expect "再点开" "$K.step('标星或取消标星') === 'recording'"
ab eval "$K.row('放进分类').click()" >/dev/null
expect "点别处：取消" "$K.step('标星或取消标星') === 'idle' && $K.changes().length === 0"
ab eval "$K.open('标星或取消标星')" >/dev/null
expect "再点开" "$K.step('标星或取消标星') === 'recording'"
ab eval "$K.press('KeyG')" >/dev/null
expect "按 G：换上，旁边多了「恢复默认」，行不动；存进后台的只有改过的这一个" "$K.keys('标星或取消标星') === 'G' && !!$K.button('标星或取消标星', '恢复默认') && $K.still() && $K.last() === '{\"star\":\"KeyG\"}'"
check "本机网页里也记一份（防：后台没起来时键全变回默认）" "localStorage.getItem('himind.shortcuts') === '{\"star\":\"KeyG\"}'"
check "「恢复默认」那一组写着改了几个" "$K.row('恢复所有快捷键').textContent.includes('已更改 1 个') && !$K.button('恢复所有快捷键', '全部恢复默认').disabled"
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "回到列表：行上的星星改写 G（防：写的和按的对不上）" "$K.starTip() === 'G'"
ab eval "window.__star = $K.starred(); $K.press('KeyG')" >/dev/null
expect "按 G 标星" "$K.starred() !== window.__star"
ab eval "window.__star = $K.starred(); $K.press('KeyS')" >/dev/null
sleep 0.3
check "按 S 不再标星" "$K.starred() === window.__star"
ab eval "$K.press('KeyG'); $K.press('shift+Slash')" >/dev/null
expect "再回到快捷键页" "$T.title() === '快捷键'"

no_page_errors "快捷键：换一组键"
fi

if section 3 撞键、误触; then
to_keys
rekey 标星或取消标星 KeyG G
# —— 撞了别的操作：先问
ab eval "$K.row('标星或取消标星').scrollIntoView({ block: 'center', behavior: 'instant' }); $K.keep(); $K.open('标星或取消标星')" >/dev/null
expect "点开标星" "$K.step('标星或取消标星') === 'recording'"
ab eval "$K.press('cmd+KeyF')" >/dev/null
expect "按 ⌘F：不打开搜索，说已用于「在此页中搜索」，「替换」「取消」在同一行，焦点在「替换」，行不动" "$K.step('标星或取消标星') === 'taken' && $K.hint('标星或取消标星') === '已用于「在此页中搜索」' && document.activeElement === $K.button('标星或取消标星', '替换') && !!$K.button('标星或取消标星', '取消') && $K.still() && !$K.\$('.search-panel')"
ab eval "$K.press('Escape')" >/dev/null
expect "Esc：两个都没变" "$K.keys('标星或取消标星') === 'G' && $K.keys('在此页中搜索') === '⌘ F'"
ab eval "$K.open('标星或取消标星')" >/dev/null
expect "再点开" "$K.step('标星或取消标星') === 'recording'"
ab eval "$K.press('cmd+KeyF')" >/dev/null
expect "再撞" "$K.step('标星或取消标星') === 'taken'"
ab eval "$K.button('标星或取消标星', '替换').click()" >/dev/null
expect "替换：标星是 ⌘F，搜索「未设置」，右下角说移除了谁的、能撤销" "$K.keys('标星或取消标星') === '⌘ F' && $K.keys('在此页中搜索') === '未设置' && $K.toast() === '已移除「在此页中搜索」的快捷键' && $K.last() === '{\"star\":\"cmd+KeyF\",\"find\":\"\"}'"
check "菜单栏的「在此页中搜索」也没有键了（防：菜单栏还写着 ⌘F，按了是标星）" "$K.menuKey('find') === ''"
ab eval "$K.toastAct('撤销').click()" >/dev/null
expect "撤销：两个都回来" "$K.keys('标星或取消标星') === 'G' && $K.keys('在此页中搜索') === '⌘ F' && $K.menuKey('find') === 'cmd+KeyF'"

# —— 恢复默认时，默认的键正被别人用着：也先问
ab eval "$K.open('放进分类')" >/dev/null
expect "点开放进分类" "$K.step('放进分类') === 'recording'"
ab eval "$K.press('KeyS')" >/dev/null
expect "S 空着：直接换上" "$K.keys('放进分类') === 'S'"
ab eval "$K.button('标星或取消标星', '恢复默认').click()" >/dev/null
expect "标星恢复默认：S 正被放进分类用着，先问（防：不声不响把别人的键拿走）" "$K.step('标星或取消标星') === 'taken' && $K.hint('标星或取消标星') === '已用于「放进分类」'"
ab eval "$K.button('标星或取消标星', '取消').click()" >/dev/null
expect "取消" "$K.keys('标星或取消标星') === 'G' && $K.keys('放进分类') === 'S'"

# —— 打字会误触的不给用
ab eval "$K.open('搜索全部内容')" >/dev/null
expect "点开搜索全部内容" "$K.step('搜索全部内容') === 'recording'"
ab eval "$K.press('alt+KeyG')" >/dev/null
expect "不带 ⌘ ⌃：不给用（防：在搜索框里打字就又开一回搜索）" "$K.hint('搜索全部内容') === '此操作的快捷键需包含 ⌘ 或 ⌃' && $K.wrong('搜索全部内容')"
ab eval "$K.press('ctrl+KeyG')" >/dev/null
expect "⌃G：换上" "$K.keys('搜索全部内容') === '⌃ G' && $K.menuKey('findAll') === 'ctrl+KeyG'"
ab eval "$K.press('ctrl+KeyG')" >/dev/null
expect "按 ⌃G：打开底下的框" "!!$K.\$('.askbar[data-on]')"
ab eval "$K.press('Escape')" >/dev/null
expect "（收起来）" "!$K.\$('.askbar[data-on]')"

no_page_errors "快捷键：撞键、误触"
fi

if section 4 输入框里的撤销、没存上、全部恢复; then
to_keys
rekey 标星或取消标星 KeyG G
rekey 放进分类 KeyS S
rekey 搜索全部内容 ctrl+KeyG '⌃ G'
# —— 输入框里 ⌘Z 永远归输入框
ab eval "$K.open('撤销')" >/dev/null
expect "点开撤销" "$K.step('撤销') === 'recording'"
ab eval "$K.press('cmd+KeyG')" >/dev/null
expect "撤销改成 ⌘G" "$K.keys('撤销') === '⌘ G'"
ab eval "$K.open('标星或取消标星')" >/dev/null
expect "点开标星" "$K.step('标星或取消标星') === 'recording'"
ab eval "$K.press('cmd+KeyZ')" >/dev/null
expect "标星改成 ⌘Z" "$K.keys('标星或取消标星') === '⌘ Z'"
ab eval "$T.\$('.set-nav input').focus(); $T.\$('.set-nav input').select(); document.execCommand('insertText', false, '外观')" >/dev/null
expect "在搜索框里打字" "$T.\$('.set-nav input').value === '外观'"
ab eval "$K.press('cmd+KeyZ', $T.\$('.set-nav input'))" >/dev/null
expect "⌘Z：撤的是打的字（防：⌘Z 给了标星，在输入框里就撤不了字）" "$T.\$('.set-nav input').value === ''"
ab eval "$T.\$('.set-nav input').blur()" >/dev/null

# —— 没存上：退回，说为什么
ab eval "$T.settings().rejectChange = '磁盘空间不足'; $K.open('标为已读或未读')" >/dev/null
expect "点开标为已读" "$K.step('标为已读或未读') === 'recording'"
ab eval "$K.press('KeyH')" >/dev/null
expect "没存上：退回原来的 U，右下角说为什么（防：看着改好了，关掉再开又变回去）" "$K.keys('标为已读或未读') === 'U' && $K.toast() === '快捷键保存失败：磁盘空间不足'"
ab eval "$T.settings().rejectChange = null" >/dev/null

# —— 全部恢复默认
check "改了四个" "$K.row('恢复所有快捷键').textContent.includes('已更改 4 个')"
ab eval "window.__before = $K.last(); $K.button('恢复所有快捷键', '全部恢复默认').click()" >/dev/null
expect "全部恢复默认：都回来，存进后台的是空的，能撤销" "$K.keys('标星或取消标星') === 'S' && $K.keys('撤销') === '⌘ Z' && $K.keys('搜索全部内容') === '⇧ ⌘ F' && $K.last() === '{}' && $K.toast() === '已恢复 4 个快捷键'"
ab eval "$K.toastAct('撤销').click()" >/dev/null
expect "撤销：四个又是改过的" "$K.keys('标星或取消标星') === '⌘ Z' && $K.keys('放进分类') === 'S' && $K.row('恢复所有快捷键').textContent.includes('已更改 4 个')"
ab eval "$K.button('恢复所有快捷键', '全部恢复默认').click()" >/dev/null
expect "再全部恢复默认" "$K.last() === '{}' && $K.button('恢复所有快捷键', '全部恢复默认').disabled"

no_page_errors "快捷键：输入框里的撤销、没存上、全部恢复"
fi

# —— 哪一步都不跳：几种窗口宽度各走一遍（2026-11-30 用户定）
walk_at() {
  local w name
  for w in "$@"; do
    ab set viewport $w 900 >/dev/null
    for name in 标星或取消标星 在浏览器中打开原帖 上一条; do
      check "窗口宽 $w，改「$name」走完每一步：下面的行一像素都不动，键、按钮都在一条线上、不压着不伸出去" \
        "$K.walk('$name').then((one) => one === 'ok' || one)"
    done
  done
}
if section 5 宽窗口里哪一步都不跳; then
to_keys
walk_at 1600 1280
no_page_errors "快捷键：宽窗口里哪一步都不跳"
fi

if section 6 窄窗口里哪一步都不跳; then
to_keys
walk_at 1000 800
no_page_errors "快捷键：窄窗口里哪一步都不跳"
fi

if section 7 最窄的窗口里哪一步都不跳; then
to_keys
walk_at 700
no_page_errors "快捷键：最窄的窗口里哪一步都不跳"
fi
