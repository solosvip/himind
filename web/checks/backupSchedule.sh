# 网页检查：设置「备份」里的「备份方式」和历史版本（browserCheck.sh 拼进来跑，第 1 段第 29 张工单；接在 backupRemote.sh 后面：密码设好了、还剩服务器那一行，
# 用 backup.sh 的 $B、$desc、$now_button、$menu_item、add_folder，backupRemote.sh 的 $sheet_button、$sheet_title）。
# 看：备份方式排在备份到哪下面；默认每小时、下面写下次大约几点；换每天一次多出每天几点、换回去几点还记着，都存给后台；只手动说不自动备份；
# 只在插电时：用着电池时标黄说插上电再备份；后台不收时下拉回到原来的、说为什么；3 天没备份成那一行和最上面标黄；
# 历史版本：「管理」里和「历史版本」那一行都能开，先说正在读，读到了新的在前、写几点、多少文件多大，读不到说为什么、能再试一次，还没备份过说点立即备份；
# 好几个地方时先问看哪一个；后台没开整组点不了。每个 ✓ 后面写着它防什么问题。
when_select="$T.row('什么时候备份')?.querySelector('.select')"
hour_select="$T.row('每天几点')?.querySelector('.select')"
power_switch="$T.row('插电')?.querySelector('[role=switch]')"
history_button="$T.row('历史版本')?.querySelector('button')"
radio="(text) => [...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitemradio]')].find((m) => m.textContent.trim() === text)"
when_tone="$T.row('什么时候备份')?.querySelector('.set-desc [data-tone]')?.dataset.tone"
rows="[...document.querySelectorAll('.sheet [data-versions] .set-row')]"
toasted="(text) => [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes(text))"
server="$B.destinations.find((d) => d.kind === 'sftp')"
# 点开下拉 $1，挑写着 $2 的那一项。
# 先等下拉能点：假后台一收到就记下，网页还在等回话、下拉还灰着，这时点不开；
# 菜单只找没在淡出的：刚关的那个还在淡出、排在前面，点中它存的是它打开时的旧样子（2026-11-20 PR #108 的 CI：挑完 3 点马上换每 6 小时，存成了 12 点）
pick() {
  expect "下拉能点（上一回存完了）" "$1?.disabled === false"
  ab eval "$1.click()" >/dev/null
  expect "点开下拉，有「$2」" "!!($radio)('$2')"
  ab eval "($radio)('$2').click()" >/dev/null
}
close_sheet() {
  ab eval "($sheet_button)('关闭').click()" >/dev/null
  expect "点「关闭」：窗口收起" "!document.querySelector('.sheet')"
}

check "设好密码以后：备份方式排在备份到哪下面，能点；密码挪到最后" \
  "$T.\$\$('.settings > .set-group').map((g) => g.dataset.group).join('|') === '备份状态|备份到哪|备份方式|从备份还原|备份密码' && \
  $T.group('备份方式').dataset.off === undefined"
ab eval "$B.next_at = new Date(Date.now() + 40 * 60000).toISOString()" >/dev/null
expect "默认每小时，下面写下次大约几点（防：不知道多久备份一回、到底会不会自己备份）" "$when_select.textContent === '每小时' && /^预计下次备份：(明天 )?\\d+:\\d\\d$/.test(($desc)('什么时候备份'))"
check "留多少历史版本：写着最近 24 小时、30 天、12 周、24 个月的都留着" "($desc)('历史版本') === '保留最近 24 小时、30 天、12 周和 24 个月的版本'"
pick "$when_select" '每天一次'
expect "换成每天一次：多出「每天几点」、默认 12:00，存给后台了（防：选了没存上）" "$B.schedule.mode === 'daily' && $B.schedule.hour === 12 && $hour_select?.textContent === '12:00' && $when_select.textContent === '每天一次'"
pick "$hour_select" '3:00'
expect "挑 3 点：存给后台" "$B.schedule.hour === 3 && $hour_select.textContent === '3:00'"
pick "$when_select" '每 6 小时'
expect "换成每 6 小时：每天几点那一行收起，几点还记着（防：换来换去把挑好的几点丢了）" "$B.schedule.mode === 'hours' && $B.schedule.hours === 6 && $B.schedule.hour === 3 && !$hour_select"
pick "$when_select" '仅手动'
expect "只手动：说只在点立即备份时备份（防：以为还会自己备份）" "$B.schedule.mode === 'manual' && ($desc)('什么时候备份') === '仅在点「立即备份」时备份'"
pick "$when_select" '每小时'
expect "换回每小时" "$B.schedule.mode === 'hours' && $B.schedule.hours === 1 && /^预计下次备份：/.test(($desc)('什么时候备份'))"
ab eval "$B.scheduleReject = '资料库写不进去'" >/dev/null
pick "$when_select" '每 2 小时'
expect "后台不收：下拉回到每小时，提示条说为什么（防：看着改了其实没改）" "($toasted)('保存失败：资料库写不进去') && $when_select.textContent === '每小时' && $B.schedule.hours === 1"
ab eval "$B.scheduleReject = null" >/dev/null

# —— 只在插电时
check "仅在接通电源时备份：默认不勾" "$power_switch.getAttribute('aria-checked') === 'false'"
ab eval "$power_switch.click(); $B.on_battery = true" >/dev/null
expect "勾上、这会儿用着电池：标黄说插上电再自动备份（防：拔了电一直不备份，不知道为什么）" \
  "$B.schedule.only_on_power === true && $power_switch.getAttribute('aria-checked') === 'true' && ($desc)('什么时候备份') === '正在使用电池，接通电源后自动备份' && \
  $when_tone === 'warn'"
ab eval "$power_switch.click()" >/dev/null
expect "不勾：用着电池照样说几点" "$B.schedule.only_on_power === false && /^预计下次备份：/.test(($desc)('什么时候备份')) && $when_tone === undefined"
ab eval "$B.on_battery = false" >/dev/null

# —— 3 天没备份成
ab eval "Object.assign($server, { last_at: new Date(Date.now() - 4 * 86400000).toISOString(), last_result: 'ok', last_files: 3, last_added: 2048, stale: true })" >/dev/null
expect "3 天没备份成：那一行补一句、标黄，最上面也说（防：备份断了好几天没人发现）" \
  "$T.\$('.settings [data-kind=sftp] .set-flag')?.textContent.includes('已 3 天未成功备份') && ($desc)('立即备份') === '1 个备份位置已 3 天未成功备份，详见下方'"
ab eval "$server.stale = false" >/dev/null
expect "备份成了：不再标黄" "$T.\$('.settings [data-kind=sftp] .set-desc').dataset.tone === undefined"

# —— 历史版本
ab eval "$B.hold('/v1/backup/history'); $T.\$('.settings [data-kind=sftp] [aria-label^=管理]').click()" >/dev/null
expect "「管理」里第一项是「历史版本」，最后是「移除」" \
  "[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitem]')].map((m) => m.textContent.trim()).join('|') === '历史版本|恢复演练|移除'"
ab eval "($menu_item)('历史版本').click()" >/dev/null
expect "点「历史版本」：弹出窗口写着是哪个地方的，先说正在连它读（防：服务器要连几秒，空白一片像坏了）" \
  "$sheet_title === $server.name + ' 的历史版本' && document.querySelector('.sheet .set-form-status')?.textContent === '正在连接「' + $server.name + '」并读取'"
ab eval "$B.release('/v1/backup/history')" >/dev/null
expect "那里还没有备份：说点立即备份（防：一片空白）" "document.querySelector('.sheet .set-form-status')?.textContent === '尚无备份。点「立即备份」开始第一次备份'"
close_sheet
ab eval "$B.upload = 400; $now_button.click()" >/dev/null
expect "立即备份一次" "($toasted)('备份完成') && ($B.versions[$server.id] ?? []).length === 1"
ab eval "$B.versions[$server.id].push({ id: 'b7d3e8f0', time: new Date(Date.now() - 86400000).toISOString(), files: 3400, bytes: 1250000000 }, { id: 'c1c2c3c4', time: new Date(2025, 0, 5, 9, 30).toISOString() })" >/dev/null
ab eval "$history_button.click()" >/dev/null
expect "「留多少历史版本」那一行点「查看历史版本」：只有一个地方，直接打开它的（防：还要再选一回）" "$sheet_title === $server.name + ' 的历史版本' && $rows.length === 3"
check "新的在前：今天、昨天、往年的带年份；写几个文件多大，最新的那份标着（防：分不清哪份是哪天的）" "$rows.map((r) => r.querySelector('.set-label').textContent).every((t, i) => [/^今天 \\d+:\\d\\d$/, /^昨天 \\d+:\\d\\d$/, /^2025年1月5日 9:30$/][i].test(t)) && ${rows}[0].querySelector('.set-desc').textContent === '3,456 个文件 · 1.3 GB' && ${rows}[0].textContent.includes('最新版本') && !${rows}[1].textContent.includes('最新版本') && !${rows}[2].querySelector('.set-desc')"
check "上面写着有几份、每份只存和上一份不同的部分" \
  "document.querySelector('.sheet .set-sheet-lead').textContent === '共 3 个版本。每个版本仅保存与上一版本不同的部分，几乎不占用额外空间。'"
close_sheet
ab eval "$B.historyReject = '无法连接此服务器，请检查地址、端口和网络'; $history_button.click()" >/dev/null
expect "读不到：红字说为什么，多一个「再试一次」（防：打不开不知道为什么、只能关了重开）" "document.querySelector('.sheet .set-form-status[data-tone=error]')?.textContent === '读取失败：无法连接此服务器，请检查地址、端口和网络' && !!($sheet_button)('重试')"
ab eval "$B.historyReject = null; ($sheet_button)('重试').click()" >/dev/null
expect "点「再试一次」：读到了" "$rows.length === 3 && !($sheet_button)('重试')"
close_sheet

# —— 好几个地方：先问看哪一个
ab eval "$B.pick = '/Volumes/T7'" >/dev/null
add_folder "再加一个外接硬盘：点添加，菜单里选外接硬盘或文件夹"
expect "加好了 T7" "$B.destinations.length === 2"
ab eval "$history_button.click()" >/dev/null
expect "两个地方时点「查看历史版本」：先弹菜单问看哪一个" "[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitem]')].map((m) => m.textContent.trim()).join('|') === $B.destinations.map((d) => d.name).join('|')"
ab eval "($menu_item)('T7').click()" >/dev/null
expect "点 T7：打开 T7 的" "$sheet_title === 'T7 的历史版本'"
close_sheet

ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：备份方式整组变淡、点不了" "$T.group('备份方式').dataset.off !== undefined"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来：接上" "$T.group('备份方式').dataset.off === undefined"
no_page_errors "备份方式、历史版本"
