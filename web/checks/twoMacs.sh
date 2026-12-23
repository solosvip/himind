# 网页检查：两台 Mac 往同一份备份里写（browserCheck.sh 拼进来跑，备份整理第 02 张，照用户点过头的小样；假后台见 fakeBackup.ts、fakeRestore.ts）。
# 看：另一台也在写时「备份状态」里一行问它还用不用，写着它叫什么、也在备份到哪几个位置、清理停着；「已不用」先问一句再送，「还在用」直接送，
# 送完这一行没了、说恢复清理了；没成说为什么、这一行还在。还原时那里有两台的：说找到几台，多一行「Mac」一台一行、默认最近的那台，
# 选了哪台送哪台；只有一台的不多这一行。「Mac」那一行逐像素量。每个 ✓ 后面写着它防什么问题。
# 那台多存了的（第 11 张）：先读它的备份、按钮转着，确认框列出前几条、确认就并入；
# 读不到说为什么、焦点在取消上；后台连不上不弹框。几条的对齐逐像素量。
ab set viewport 1440 900 >/dev/null
open_settings_page
B="window.__fakeShell.backup"
R="$B.restore"
macs_row="$T.row('两台')"
macs_label="($macs_row?.querySelector('.set-label')?.textContent ?? '')"
macs_desc="($macs_row?.querySelector('.set-desc')?.textContent ?? '')"
macs_button="(label) => [...($macs_row?.querySelectorAll('.set-end button') ?? [])].find((b) => b.textContent === label)"
toast="[...document.querySelectorAll('.toast')].map((t) => t.textContent).join('|')"
dialog="document.querySelector('.confirm')"
at=$(ab eval "new Date(Date.now() - 3_600_000).toISOString()")

ab eval "Object.assign($B, { password: true, destinations: [
  { id: 't7', kind: 'folder', name: 'Samsung T7', location: '/Volumes/Samsung T7/himind备份', reachable: true, other: { name: 'MacBook Pro', at: $at } },
  { id: 'nas', kind: 'sftp', name: 'NAS', location: 'me@nas.local:himind', reachable: true },
] })" >/dev/null
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "打开设置" "!!$T.tab('备份')"
ab eval "$T.tab('备份').click()" >/dev/null
expect "另一台也在写：备份状态里一行问它还用不用，写着它叫什么、在哪、清理停着，标黄（防：两台互相当成对方删掉的，用户不知道）" \
  "$macs_label === '「MacBook Pro」还在用吗？' && $macs_desc === '它也在备份到「Samsung T7」，清理已暂停' && \
  $macs_row.querySelector('.set-desc [data-tone]')?.dataset.tone === 'warn' && \
  [...$macs_row.querySelectorAll('.set-end button')].map((b) => b.textContent).join('|') === '已不用|还在用'"
check "这一行排在备份状态那一组里、立即备份下面" "$macs_row?.closest('[data-group]')?.dataset.group === '备份状态'"

# —— 已不用：先问一句
ab eval "($macs_button)('已不用').click()" >/dev/null
expect "点「已不用」：先问一句，说以后只按这台清理（防：点错了就把那台的备份当旧版本清掉）" \
  "($dialog)?.textContent.includes('「MacBook Pro」已不再使用？') && ($dialog)?.textContent.includes('以后「Samsung T7」只按这台的收藏清理。')"
check "问的时候还没送" "$B.chose === null"
ab eval "[...($dialog).querySelectorAll('button')].find((b) => b.textContent === '取消').click()" >/dev/null
expect "点取消：什么都不送，这一行还在" "!($dialog) && $B.chose === null && $macs_label === '「MacBook Pro」还在用吗？'"
ab eval "($macs_button)('已不用').click()" >/dev/null
expect "再点「已不用」" "!!($dialog)"
ab eval "[...($dialog).querySelectorAll('button')].find((b) => b.textContent === '已不再使用').click()" >/dev/null
expect "点「已不再使用」：送了 retired、不带并入（那台没有多存的），这一行没了，说恢复清理了" \
  "$B.chose === 'retired' && $B.merged === false && !$macs_row && $toast.includes('已恢复清理')"

# —— 两个位置都在写；还在用：直接送
ab eval "$B.destinations = $B.destinations.map((d) => ({ ...d, other: { name: 'MacBook Pro', at: $at } })); $B.chose = null" >/dev/null
ab eval "$T.tab('外观').click()" >/dev/null
ab eval "$T.tab('备份').click()" >/dev/null
expect "两个位置它都在写：一句里写两个位置（防：只写一个，以为另一个照常）" "$macs_desc === '它也在备份到「Samsung T7」「NAS」，清理已暂停'"
ab eval "$B.running = { phase: 'upload', destination: 't7', fraction: 0.3 }" >/dev/null
ab eval "($macs_button)('还在用').click()" >/dev/null
expect "正在备份时点「还在用」：说为什么没成，这一行还在（防：点了没反应）" \
  "$toast.includes('操作失败：正在备份，请在备份完成后再试') && $macs_label === '「MacBook Pro」还在用吗？' && $B.chose === null"
ab eval "$B.running = null" >/dev/null
ab eval "($macs_button)('还在用').click()" >/dev/null
expect "点「还在用」：不用再问，送了 separate，这一行没了，说这台改用单独的一份" \
  "$B.chose === 'separate' && !$macs_row && $toast.includes('这台改用单独的一份备份，已恢复清理')"
no_page_errors "两台 Mac：备份页"

# —— 已不用，那台多存了几条（备份整理第 11 张，照 12-16 发给用户的小样）：先读它的备份，确认框列出来，确认就一起并入
again="Object.assign($B, { chose: null, merged: null,
  destinations: $B.destinations.map((d) => d.id === 't7' ? { ...d, other: { name: 'MacBook Pro', at: $at } } : d) })"
long_title='独立开发者的第一年：从 0 到 1000 个付费用户，我做对和做错的几件事'
ab eval "$again; $pace.hold('/v1/backup/macs/extra'); Object.assign($B, { extra: [
  { source: 'x', title: '$long_title' }, { source: 'wechat', title: '一文看懂 Mac 上的本地大模型' }, { source: 'xhs', title: '一件大衣的五种搭法' },
  { source: 'x', title: '第四条' }, { source: 'x', title: '第五条' },
] })" >/dev/null
ab eval "$T.tab('外观').click()" >/dev/null
ab eval "$T.tab('备份').click()" >/dev/null
expect "又有一台在写" "$macs_label === '「MacBook Pro」还在用吗？'"
ab eval "($macs_button)('已不用').click()" >/dev/null
expect "点「已不用」：先读那台的备份，按钮转着、说正在读，还没弹框（防：服务器上的要读一会儿，点了像没反应）" \
  "$macs_desc === '正在读取「MacBook Pro」的备份' && ($macs_button)('已不用').getAttribute('aria-busy') === 'true' && \
  ($macs_button)('还在用').disabled && !($dialog)"
ab eval "$pace.release('/v1/backup/macs/extra')" >/dev/null
facts="($dialog)?.querySelector('.facts')"
items="[...(($dialog)?.querySelectorAll('.facts-item') ?? [])]"
expect "读完弹框：标题照旧，要点写那台多存了几条，下面一条一行列前三条、右边写来源，没列完的写还有几条，确认就是并入（防：点了以后那几条丢在旧 Mac 上）" \
  "($dialog)?.querySelector('h2')?.textContent === '「MacBook Pro」已不再使用？' && \
  [...$facts.querySelectorAll('.facts-row')].map((r) => r.textContent).join('|') === '仅在「MacBook Pro」中的收藏5 条' && \
  $items.map((r) => r.querySelector('dt').textContent + '/' + r.querySelector('dd').textContent).join('|') === \
    '$long_title/X|一文看懂 Mac 上的本地大模型/公众号|一件大衣的五种搭法/小红书' && \
  $facts.querySelector('.facts-more')?.textContent === '还有 2 条' && \
  ($dialog).textContent.includes('连同图片和视频并入这台 Mac，保留分类、星标和已读状态。') && \
  ($dialog).textContent.includes('以后「Samsung T7」只按这台的收藏清理。') && \
  [...($dialog).querySelectorAll('button')].some((b) => b.textContent === '并入这台 Mac') && $macs_desc === '它也在备份到「Samsung T7」，清理已暂停'"
# 量：几条和上面的要点左右对齐，一条只占一行，太长的截掉写「…」、悬停看全名，来源靠右和上面的数字对齐。
# 弹框是从小一点放大出来的，放大到一半时量出来的位置、高都乘着比例、带着小数，几条差一点点就判成不齐（2026-12-16 CI 碰到过）：放完再量
box="(el) => el.getBoundingClientRect()"
expect "弹框放大的动画放完了" "document.getAnimations().every((a) => a.playState !== 'running' || a.timeline !== document.timeline
  || a.effect?.getComputedTiming().iterations === Infinity)"
check "几条的左边和要点的左边对齐、右边和数字的右边对齐（防：差一两个像素看着歪）" \
  "(() => { const row = $facts.querySelector('.facts-row'), left = ($box)(row.querySelector('dt')).left, right = ($box)(row.querySelector('dd')).right; \
    return $items.every((r) => ($box)(r.querySelector('dt')).left === left && ($box)(r.querySelector('dd')).right === right) && \
    ($box)($facts.querySelector('.facts-more')).left === left; })()"
check "一条只占一行、几条一样高（防：长标题折成两行，这一条比别的高）" \
  "new Set($items.map((r) => r.offsetHeight)).size === 1 && ${items}[0].offsetHeight < 2 * parseFloat(getComputedStyle(${items}[0]).lineHeight)"
check "太长的截掉写「…」，悬停看全名，来源照样看得全（防：来源被挤没了）" \
  "(() => { const dt = ${items}[0].querySelector('dt'), dd = ${items}[0].querySelector('dd'); \
    return dt.scrollWidth > dt.clientWidth && getComputedStyle(dt).textOverflow === 'ellipsis' && dt.title === '$long_title' && \
      dd.scrollWidth === dd.clientWidth; })()"
ab eval "[...($dialog).querySelectorAll('button')].find((b) => b.textContent === '取消').click()" >/dev/null
expect "点取消：什么都不送，这一行还在、照旧标黄" "!($dialog) && $B.chose === null && $macs_desc === '它也在备份到「Samsung T7」，清理已暂停'"
ab eval "($macs_button)('已不用').click()" >/dev/null
expect "再点「已不用」" "[...(($dialog)?.querySelectorAll('button') ?? [])].some((b) => b.textContent === '并入这台 Mac')"
ab eval "[...($dialog).querySelectorAll('button')].find((b) => b.textContent === '并入这台 Mac').click()" >/dev/null
expect "点「并入这台 Mac」：送了 retired 带并入，这一行没了，说正在并入几条（防：答了却没并）" \
  "$B.chose === 'retired' && $B.merged === true && !$macs_row && $toast.includes('正在将 5 条收藏并入这台 Mac')"

# —— 读不到那台的备份：说为什么，焦点停在取消上，仍然标为不再使用就不并
ab eval "$again; Object.assign($B, { extra: [{ source: 'x', title: '一条' }], extraReject: '「Samsung T7」未连接' })" >/dev/null
ab eval "$T.tab('外观').click()" >/dev/null
ab eval "$T.tab('备份').click()" >/dev/null
ab eval "($macs_button)('已不用').click()" >/dev/null
expect "读不到：标题说读不了，写原因和连接后再点，没有要点块，焦点在取消上（防：一按回车就把那几条丢下）" \
  "($dialog)?.querySelector('h2')?.textContent === '无法读取「MacBook Pro」的备份' && \
  ($dialog).textContent.includes('「Samsung T7」未连接。连接后再点「已不用」。') && \
  ($dialog).textContent.includes('如仍标为不再使用，仅在该 Mac 中的收藏不会并入。') && !($dialog).querySelector('.facts') && \
  document.activeElement?.textContent === '取消'"
ab eval "[...($dialog).querySelectorAll('button')].find((b) => b.textContent === '仍然标为不再使用').click()" >/dev/null
expect "点「仍然标为不再使用」：送了 retired、不带并入，说恢复清理了" "$B.chose === 'retired' && $B.merged === false && !$macs_row && $toast.includes('已恢复清理')"

# —— 后台连不上：说没完成，不弹框，这一行还在
ab eval "$again; Object.assign($B, { extraReject: null })" >/dev/null
ab eval "$T.tab('外观').click()" >/dev/null
ab eval "$T.tab('备份').click()" >/dev/null
expect "又有一台在写" "$macs_label === '「MacBook Pro」还在用吗？'"
ab eval "window.__fakeShell.online = false; ($macs_button)('已不用').click()" >/dev/null
expect "后台连不上：说操作没完成，不弹框，什么都没送，这一行还在（防：点了没反应）" \
  "$toast.includes('无法连接后台，操作未完成') && !($dialog) && $B.chose === null && $macs_label === '「MacBook Pro」还在用吗？'"
ab eval "window.__fakeShell.online = true; Object.assign($B, { extra: [], destinations: [] })" >/dev/null
no_page_errors "两台 Mac：并入"

# —— 还原：那里有两台的
sheet_button="(label) => [...document.querySelectorAll('.sheet button')].find((b) => b.textContent === label)"
field="(name) => document.querySelector('.sheet [data-field=' + name + ']')"
form_status="(document.querySelector('.sheet .set-form-status')?.textContent ?? '')"
mac_rows="[...document.querySelectorAll('.sheet .set-mac')]"
checked="$mac_rows.map((r) => r.getAttribute('aria-checked')).join('|')"
# 在备份密码框里输密码（照 React 认的那样改值、发 input）
type_password() {
  ab eval "(() => { const input = ($field)('backup_password').querySelector('input'); \
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, 'correct horse battery'); \
    input.dispatchEvent(new Event('input', { bubbles: true })); })()" >/dev/null
}
yesterday=$(ab eval "new Date(Date.now() - 86_400_000).toISOString()")
older=$(ab eval "new Date(2026, 11, 3, 21, 40).toISOString()")
ab eval "Object.assign($R, { blocked: null, checked: { ok: true, time: $yesterday, files: 3456, bytes: 1288490188, macs: [
  { library: 'pro', name: 'MacBook Pro', time: $yesterday, files: 3456, bytes: 1288490188 },
  { library: 'mini', name: 'Mac mini', time: $older, files: 2101, bytes: 734003200 },
] } }); Object.assign($B, { password: false, destinations: [], pick: '/Volumes/Samsung T7' })" >/dev/null
ab eval "$T.tab('外观').click()" >/dev/null
ab eval "$T.tab('备份').click()" >/dev/null
expect "空的资料库：从备份还原能点" "$T.row('从备份还原')?.querySelector('.set-end button')?.disabled === false"
ab eval "$T.row('从备份还原').querySelector('.set-end button').click()" >/dev/null
expect "弹出还原窗口" "!!($field)('path')"
ab eval "($field)('path').querySelector('button').click()" >/dev/null
expect "选了文件夹" "($field)('path').querySelector('button').textContent === '「Samsung T7」'"
type_password
expect "输了密码" "($sheet_button)('查找备份')?.disabled === false"
check "还没找：没有「Mac」那一行" "!($field)('mac')"
ab eval "($sheet_button)('查找备份').click()" >/dev/null
expect "那里有两台的：说找到 2 台，多一行「Mac」，一台一行写名字、什么时候、多少文件多大，默认最近备份的那台（防：拿到另一台的资料库）" \
  "$form_status === '已找到 2 台 Mac 的备份' && ($field)('mac')?.querySelector(':scope > span')?.textContent === 'Mac' && \
  $mac_rows.map((r) => r.querySelector('.set-mac-name').textContent).join('|') === 'MacBook Pro|Mac mini' && \
  /^昨天 \\d+:\\d\\d · 3,456 个文件 · 1.3 GB$/.test(${mac_rows}[0].querySelector('.set-mac-desc').textContent) && \
  ${mac_rows}[1].querySelector('.set-mac-desc').textContent === '12月3日 21:40 · 2,101 个文件 · 734 MB' && \
  $checked === 'true|false' && !!${mac_rows}[0].querySelector('.set-mac-check svg') && !${mac_rows}[1].querySelector('.set-mac-check svg')"

# 量：「Mac」两个字和第一行上下对齐；每行和输入框一样高；名字左边、勾的中线各行对齐，时间那一列右边对齐，不溢出；
# 整块和上面的输入框左右对齐（防：小样里量好的，搬进正式版走了样）
measure="(() => {
  const rows = $mac_rows.map((r) => r.getBoundingClientRect());
  // 「Mac」两个字那一行：去掉上面让它和灰底里第一行对齐的那点空
  const span = ($field)('mac').querySelector(':scope > span'), style = getComputedStyle(span), box = span.getBoundingClientRect();
  const label = { top: box.top + parseFloat(style.paddingTop), bottom: box.bottom - parseFloat(style.paddingBottom) };
  const list = ($field)('mac').querySelector('.set-macs').getBoundingClientRect();
  const input = ($field)('backup_password').querySelector('input').getBoundingClientRect();
  const field = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--h-field'));
  const name = $mac_rows.map((r) => r.querySelector('.set-mac-name').getBoundingClientRect().left);
  const desc = $mac_rows.map((r) => r.querySelector('.set-mac-desc'));
  const check = $mac_rows.map((r) => r.querySelector('.set-mac-check').getBoundingClientRect()).map((c) => (c.left + c.right) / 2);
  const middle = (r) => (r.top + r.bottom) / 2;
  const out = {
    label: +(middle(label) - middle(rows[0])).toFixed(2),
    heights: rows.map((r) => +r.height.toFixed(2)), field,
    names: name.map((x) => +(x - name[0]).toFixed(2)),
    descs: desc.map((d) => +(d.getBoundingClientRect().right - desc[0].getBoundingClientRect().right).toFixed(2)),
    clipped: desc.some((d) => d.scrollWidth > d.clientWidth),
    checks: check.map((x) => +(x - check[0]).toFixed(2)),
    edges: [+(list.left - input.left).toFixed(2), +(list.right - input.right).toFixed(2)],
  };
  const ok = Math.abs(out.label) < 0.5 && out.heights.every((h) => h === field) && out.names.every((x) => x === 0) && out.descs.every((x) => x === 0)
    && !out.clipped && out.checks.every((x) => x === 0) && out.edges.every((x) => Math.abs(x) < 0.5);
  return ok || JSON.stringify(out);
})()"
check "「Mac」那一行逐像素量：1440 宽" "$measure"
ab set viewport 1180 800 >/dev/null
expect "「Mac」那一行逐像素量：1180 宽" "$measure"
ab set viewport 1440 900 >/dev/null

ab eval "${mac_rows}[1].click()" >/dev/null
expect "点 Mac mini：勾挪过去" "$checked === 'false|true' && !!${mac_rows}[1].querySelector('.set-mac-check svg')"
# 停在还原的头一步再看送去了什么：接着走的话，还原到一半网页要整页重开，送过什么跟着没了
ab eval "window.__beforeReload = true; $pace.hold('restoreLibrary'); ($sheet_button)('开始还原').click()" >/dev/null
expect "开始还原：送去的是挑的那台的资料库，用的是它那一份（防：挑了旧的、还原的是新的）" \
  "$R.sent?.library === 'mini' && $R.snapshot_time === $older"
# 停下假还原、清掉它记的（不然整页重开后接着还原）。拨到「没成」，不拨到「没在还原」：后一样设置页会当成数据库换好了，
# 记下「回到备份页」再整页重开，正好和下面自己开页撞上，开出来的已经在设置里、没有齿轮可点（2026-12-23）
ab eval "$R.phase = 'failed'; sessionStorage.removeItem('himind.fake.restore')" >/dev/null

# —— 只有一台的：不多这一行
open_settings_page
ab eval "Object.assign(window.__fakeShell.backup.restore, { blocked: null, checked: null }); \
  Object.assign(window.__fakeShell.backup, { password: false, destinations: [], pick: '/Volumes/Samsung T7' })" >/dev/null
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "打开设置" "!!$T.tab('备份')"
ab eval "$T.tab('备份').click()" >/dev/null
expect "备份页" "$T.row('从备份还原')?.querySelector('.set-end button')?.disabled === false"
ab eval "$T.row('从备份还原').querySelector('.set-end button').click()" >/dev/null
expect "弹出还原窗口" "!!($field)('path')"
ab eval "($field)('path').querySelector('button').click()" >/dev/null
type_password
expect "输了密码" "($sheet_button)('查找备份')?.disabled === false"
ab eval "($sheet_button)('查找备份').click()" >/dev/null
expect "只有一台的：照旧说是哪一份，没有「Mac」那一行（防：一台也让挑）" "/^已找到：昨天 / .test($form_status) && !($field)('mac') && !!($sheet_button)('开始还原')"
ab eval "$pace.hold('restoreLibrary'); ($sheet_button)('开始还原').click()" >/dev/null
expect "开始还原：不送挑哪个" "!!window.__fakeShell.backup.restore.sent && !('library' in window.__fakeShell.backup.restore.sent)"
ab eval "window.__fakeShell.backup.restore.phase = 'failed'; sessionStorage.removeItem('himind.fake.restore')" >/dev/null
no_page_errors "两台 Mac：还原"
