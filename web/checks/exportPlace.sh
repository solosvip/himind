# 网页检查：设置「资料库」里的「导出」一组（下载与导出「导出放哪」，2026-12-05 用户看过小样；browserCheck.sh 拼进来跑，接在 backfill.sh 后面，用 settingsPage.sh 的 $T）。
# 照 Safari 设置里「文件下载位置」：一个下拉框「导出到」，默认「下载」；能换成每次询问、其他文件夹（弹面板选文件夹，选了排在最前面、下面写路径）。
# 改了马上存进后台；没存上退回去、说为什么。导整条、导一张图照它走的样子在 export.sh、exportImage.sh 里看。假外框见 fakeExport.ts。每个 ✓ 后面写着它防什么问题。
ep_row="$T.row('导出到')"
ep_value="$ep_row?.querySelector('.select-value')?.textContent"
ep_desc="$ep_row?.querySelector('.set-desc')?.textContent"
ep_items="[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitemradio]')]"
ep_names="$ep_items.map((m) => m.querySelector('.menu-name').textContent)"
ep_saves="$T.sent('request').filter((m) => m.path === '/v1/settings' && m.method === 'PUT' && m.body.includes('export_'))"
ep_choose() {
  ab eval "$ep_row.querySelector('button.select').click(); true" >/dev/null
  expect "点开「导出到」的下拉，有「$1」（检查自己的准备）" "$ep_names.includes('$1')"
  ab eval "$ep_items.find((m) => m.querySelector('.menu-name').textContent === '$1').click(); true" >/dev/null
}

ab eval "$T.tab('资料库').click(); true" >/dev/null
groups="$T.\$\$('.settings > .set-group').map((g) => g.dataset.group)"
expect "「导出」一组排在「资料库文件夹」下面，这一页没有下载那几组（防：和存进资料库的搅在一起，分不清下载和导出）" \
  "JSON.stringify($groups) === JSON.stringify(['资料库文件夹', '导出'])"
check "说明（标题后面的 ⓘ）写清导出是另存到别处、资料库不变（防：以为导出会把收藏挪走）" \
  "$T.group('导出').querySelector('.set-info').getAttribute('aria-label') === '导出是把图片、视频、文档另存到电脑上的其他位置，资料库不变。'"
check "默认：导出到「下载」，下面写直接存进「下载」文件夹" "$ep_value === '下载' && $ep_desc === '导出的文件直接存进「下载」文件夹'"
check "下拉框和别的设置里的一样宽（防：右边一列参差不齐）" "Math.round($ep_row.querySelector('button.select').getBoundingClientRect().width) === $T.px('--set-pick-w')"
ab eval "$ep_row.querySelector('button.select').click(); true" >/dev/null
expect "点开：下载、每次询问、其他文件夹，现在选的那个打勾，字不带省略号（防：选项里混进别的、看不出现在是哪个）" \
  "JSON.stringify($ep_names) === JSON.stringify(['下载', '每次询问', '其他文件夹']) && ${ep_items}[0].getAttribute('aria-checked') === 'true'"
ab eval "(document.activeElement ?? document.body).dispatchEvent(
  new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true })); true" >/dev/null
expect "按 Esc 收起（检查自己的准备）" "!$ep_items.length"

# —— 每次询问
ep_choose 每次询问
expect "选每次询问：马上存进后台，下面改说每次导出时选（防：选了没存上，下回打开又变回去）" \
  "$T.settings().exportAsk === true && $T.settings().exportFolder === '' && $ep_value === '每次询问' && $ep_desc === '每次导出时选择存放的位置'"
check "只写导出那两项（防：顺手把别的设置一起改了）" "JSON.stringify(Object.keys(JSON.parse($ep_saves.at(-1).body)).sort()) === JSON.stringify(['export_ask', 'export_folder'])"

# —— 其他文件夹：弹面板（设置里换文件夹，一定弹），点了取消照旧
ab eval "$T.settings().exports.pick = null; window.__epPanels = $T.settings().exports.panels.length; true" >/dev/null
ep_choose 其他文件夹
expect "选「其他文件夹」：弹选文件夹的面板，从「下载」打开" \
  "$T.settings().exports.panels.length === window.__epPanels + 1 && \
  JSON.stringify($T.settings().exports.panels.at(-1)) === JSON.stringify({ purpose: 'setting', from: '/Users/me/Downloads' })"
check "面板里点了取消：照旧是每次询问，不存（防：取消了也变成别的）" "$ep_value === '每次询问' && $T.settings().exportAsk === true && $T.settings().exportFolder === ''"
ab eval "$T.settings().exports.pick = '/Users/me/Pictures/图片 导出'; true" >/dev/null
ep_choose 其他文件夹
expect "选了文件夹：存进后台（不再询问），下拉框写它的名字，下面写名字和路径（家目录写成 ~）" \
  "$T.settings().exportAsk === false && $T.settings().exportFolder === '/Users/me/Pictures/图片 导出' && $ep_value === '图片 导出' && \
  $ep_desc === '导出的文件直接存进「图片 导出」（~/Pictures/图片 导出）'"
ab eval "$ep_row.querySelector('button.select').click(); true" >/dev/null
expect "再点开：选的文件夹排在最前面、打着勾，后面照旧是下载、每次询问、其他文件夹" \
  "JSON.stringify($ep_names) === JSON.stringify(['图片 导出', '下载', '每次询问', '其他文件夹']) && ${ep_items}[0].getAttribute('aria-checked') === 'true'"
ab eval "$ep_items.find((m) => m.querySelector('.menu-name').textContent === '每次询问').click(); true" >/dev/null
expect "换成每次询问：记着的文件夹不丢（面板从它打开）" "$T.settings().exportAsk === true && $T.settings().exportFolder === '/Users/me/Pictures/图片 导出'"
ep_choose "图片 导出"
expect "换回那个文件夹：不再询问" "$T.settings().exportAsk === false && $ep_value === '图片 导出'"

# —— 没存上：退回去，说为什么
ab eval "$T.settings().rejectChange = '磁盘空间不足'; true" >/dev/null
ep_choose 下载
expect "没存上：下拉框退回原来的，右下角说为什么（防：以为改了，导出还往原来的地方存）" \
  "$ep_value === '图片 导出' && [...document.querySelectorAll('.toast:not([data-leaving]) .toast-message')].some((t) => t.textContent === '导出位置未能保存：磁盘空间不足')"
ab eval "$T.settings().rejectChange = null; true" >/dev/null
ep_choose 下载
expect "选回「下载」：记成空字，下拉框里那个文件夹没了" "$T.settings().exportFolder === '' && $T.settings().exportAsk === false && $ep_value === '下载'"
no_page_errors "导出放哪"
