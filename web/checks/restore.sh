# 网页检查：设置「备份」里的「从备份还原」（browserCheck.sh 拼进来跑，第 1 段第 30 张工单；接在 backupSchedule.sh 后面，
# 用 backup.sh 的 $B、$desc，backupRemote.sh 的 $sheet_button、$field、$form_status、$form_tone、$sheet_title、$labels、fill）。
# 看：资料库不空时这一组排最下面、说为什么不能还原；像是刚换了新 Mac（空的资料库、还没设密码）时排最上面；窗口里选备份在哪、输备份密码，
# 一直写着还差什么，「找备份」先找、没找到说哪一项错了，找到了说是哪一份、按钮变「开始还原」；开始以后别的几组变淡；
# 拿回数据库、后台重开以后整页重开一次，还落在设置「备份」、接着显示下到几条；能暂停、接着下；断了标黄说为什么；做完说都核对过、排回最下面。
# 假还原的进度记在 sessionStorage（整页重开后接着），做完清掉。每个 ✓ 后面写着它防什么问题。
R="$B.restore"
restore_button="$T.row('从备份还原')?.querySelector('.set-end button')"
restore_label="($T.row('从备份还原')?.querySelector('.set-label')?.textContent ?? '')"
restore_desc="($T.row('从备份还原')?.querySelector('.set-desc')?.textContent ?? '')"
restore_tone="$T.row('从备份还原')?.querySelector('.set-desc')?.dataset.tone"
order="$T.\$\$('.settings > .set-group').map((g) => g.dataset.group).join('|')"

check "资料库里有收藏：从备份还原排在备份方式下面，说为什么不能，按钮点不了（防：把正在用的资料库换掉）" \
  "$order.includes('|备份方式|从备份还原') && $restore_desc === '仅适用于空资料库，如更换 Mac 时' && $restore_button?.disabled === true"

# —— 像是刚换了新 Mac
ab eval "Object.assign($R, { blocked: null, total: 40 }); Object.assign($B, { password: false, destinations: [], pick: '/Volumes/T7' })" >/dev/null
expect "空的资料库、还没设密码：从备份还原排最上面，问是不是换了新 Mac（防：换了新 Mac 先去设了个新密码、从头备份）" \
  "$order === '从备份还原|备份密码|备份状态|备份到哪|备份方式' && $restore_label === '更换 Mac 后还原' && $restore_button?.disabled === false"
ab eval "$restore_button.click()" >/dev/null
expect "点「从备份还原」：弹出窗口，先选外接硬盘或文件夹，灰字说先选在哪，「找备份」点不了（防：点了才知道少填了）" "$sheet_title === '从备份还原' && $labels === '备份位置|文件夹|备份密码' && $form_status === '请先选择备份位置：外接硬盘，或其中的「himind备份」文件夹' && ($sheet_button)('查找备份')?.disabled === true"
ab eval "($field)('path').querySelector('button').click()" >/dev/null
expect "选了 T7：按钮上写着「T7」，接着说输备份密码" "($field)('path').querySelector('button').textContent === '「T7」' && $form_status === '请输入创建此备份时设置的密码'"
fill backup_password 'not the password'
expect "输了密码：提示没了，「找备份」能点" "$form_status === '' && ($sheet_button)('查找备份')?.disabled === false"
ab eval "$R.checked = { ok: false, message: '备份密码错误，请输入创建此备份时设置的密码', field: 'backup_password' }; ($sheet_button)('查找备份').click()" >/dev/null
expect "密码不对：红字说为什么，密码那一项标红、光标在密码框里（防：只说不行，不知道改哪一项）" "$form_status === '备份密码错误，请输入创建此备份时设置的密码' && $form_tone === 'error' && ($field)('backup_password').dataset.invalid !== undefined && document.activeElement === ($field)('backup_password').querySelector('input')"
check "送去后台的是文件夹和备份密码（防：多送了别的、后台不收）" "JSON.stringify($R.sent) === JSON.stringify({ kind: 'folder', path: '/Volumes/T7', backup_password: 'not the password' })"
fill backup_password 'correct horse battery'
expect "改了密码：上回没找到的那句不算了" "$form_status === '' && ($field)('backup_password').dataset.invalid === undefined"
ab eval "$R.checked = null; ($sheet_button)('查找备份').click()" >/dev/null
expect "找到了：说是哪一份、多少文件多大，按钮变「开始还原」（防：不知道拿回来的是哪天的）" "/^已找到：昨天 \\d+:\\d\\d 的备份，3,456 个文件 · 1.3 GB$/.test($form_status) && $form_tone === 'success' && !!($sheet_button)('开始还原')"
ab eval "[...($field)('kind').querySelectorAll('[role=radio]')].find((b) => b.textContent === '服务器或 NAS').click()" >/dev/null
expect "换成服务器：摆出服务器那几项、不要名字，灰字说填地址，按钮回到「找备份」（防：换了地方还用上回找到的那一份）" "$labels === '备份位置|地址|端口|用户名|登录方式|文件夹|备份密码' && $form_status === '请填写服务器地址' && !!($sheet_button)('查找备份')"
ab eval "[...($field)('kind').querySelectorAll('[role=radio]')].find((b) => b.textContent === '外接硬盘或文件夹').click()" >/dev/null
expect "换回来：选的 T7 还在" "($field)('path').querySelector('button').textContent === '「T7」' && $form_status === ''"
ab eval "($sheet_button)('查找备份').click()" >/dev/null
expect "再找一次" "!!($sheet_button)('开始还原')"
ab eval "window.__beforeReload = true; $pace.hold('restoreLibrary'); ($sheet_button)('开始还原').click()" >/dev/null
expect "开始还原：窗口收起，这一组排到最上面说正在还原列表和设置、有进度条，别的几组变淡点不了（防：还原着又去备份）" "!document.querySelector('.sheet') && $order.startsWith('从备份还原|') && $restore_label === '正在还原列表和设置' && !!$T.row('从备份还原').querySelector('[role=progressbar]') && $T.group('备份到哪').dataset.off !== undefined && $T.group('备份密码').dataset.off !== undefined"

# —— 后台换上拿回来的数据库：整页重开，还落在设置「备份」。放过去六步（拿回数据库四步、后台重开、下好第 1 条），重开以后照旧停着
ab eval "for (let n = 0; n < 6; n++) $pace.step('restoreLibrary')" >/dev/null
expect "拿回数据库、后台重开以后：整页重开一次（防：列表、侧栏还是空的资料库的）" "window.__beforeReload === undefined && window.__fakeShell?.loaded === true && !!document.querySelector('.settings [data-row=\"从备份还原\"]')"
ab eval "$(cat $here/settingsHelpers.js)" >/dev/null
expect "重开以后还在设置「备份」：接着说下到第几条、有进度条，备份密码、T7 跟着回来了（防：重开以后不知道还原到哪了）" \
  "$T.title() === '备份' && /^正在下载收藏中的文件：\\d+ \\/ 40 条$/.test($restore_label) && $restore_desc === '下载完成前也可正常使用；打开尚未下载的收藏时将优先下载' && \
  !!$T.row('从备份还原').querySelector('[role=progressbar]') && ($desc)('备份密码') === '已设置 · 忘记后任何人都无法打开备份，请妥善保管' && \
  !!$T.\$('.settings [data-destination=a1b2c3d4]')"
check "还原期间立即备份点不了" "$T.row('立即备份')?.querySelector('button')?.disabled === true"
ab eval "$restore_button.click()" >/dev/null
expect "点「暂停」：说暂停了、怎么接着，按钮变「接着下」（防：暂停了以为卡住了）" "$R.paused === true && $restore_desc === '已暂停。点「继续下载」继续' && $restore_button.textContent === '继续下载'"
stopped=$(ab eval "$R.done")
ab eval "$pace.release('restoreLibrary')" >/dev/null
sleep 1
check "暂停着：不往下下" "$R.done === $stopped"
ab eval "$pace.hold('restoreLibrary'); $pace.step('restoreLibrary'); $restore_button.click()" >/dev/null
expect "点「接着下」：接着往下" "$R.paused === false && $R.done > $stopped && $restore_button.textContent === '暂停'"
ab eval "$R.message = '找不到 /Volumes/T7/himind备份：外接硬盘未连接，连接后将继续下载'" >/dev/null
expect "外接硬盘拔了：标黄说为什么、连上就接着（防：停在那里不知道为什么）" "$restore_desc === '找不到 /Volumes/T7/himind备份：外接硬盘未连接，连接后将继续下载' && $restore_tone === 'warn'"
ab eval "$R.message = null; $pace.release('restoreLibrary')" >/dev/null
# 没过时印出现场（待定第 129 张：2026-12-08 本机挤的时候偶发没过，只印了 false，看不出是没下完、没核对完，还是那一组已经不在了）：
# 假后台走到哪一步、下到第几条、停没停、还有没有那句标黄的话，这一组写的什么，页面上几组的先后，还在不在设置「备份」
expect "下完、核对完：说用的哪一份、几条都核对过，排回备份方式下面，别的几组能点了" \
  "$restore_label === '还原完成' && /^使用 昨天 \\d+:\\d\\d 的备份：40 条收藏已全部下载并逐一核对$/.test($restore_desc) && $restore_tone === 'success' && \
  $order === '备份状态|备份到哪|备份方式|从备份还原|备份密码' && $T.group('备份到哪').dataset.off === undefined && !$restore_button || \
  JSON.stringify({ phase: $R.phase, done: $R.done, total: $R.total, paused: $R.paused, message: $R.message, \
  label: $restore_label, desc: $restore_desc, tone: $restore_tone, button: !!$restore_button, order: $order, \
  off: $T.group('备份到哪')?.dataset.off ?? null, title: $T.title(), at: location.hash })"
no_page_errors "从备份还原"
ab eval "sessionStorage.removeItem('himind.fake.restore')" >/dev/null
