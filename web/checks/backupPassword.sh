# 网页检查：设置「备份」里改备份密码（browserCheck.sh 拼进来跑，第 1 段第 30 张工单；接在 backupDrill.sh 后面：密码是 correct horse，服务器和 T7 都备份过，
# 用 backup.sh 的 $B、$desc、$now_button、$pw、type_pw，backupRemote.sh 的 $sheet_title、$labels，backupSchedule.sh 的 $toasted，backupDrill.sh 的 $t7_desc）。
# 看：设好以后「备份密码」那一行能「更改」；窗口里旧密码、新密码两遍、勾抄下来，一直写着还差什么；旧密码不对红字说、不关窗口；
# 改好了在后面换，最上面说换到哪个；T7 没连着：弹一句它还是旧密码、连上自动换，那一行和「备份密码」那一行都写着；插上备份一次就换好了；正在备份时改不了。
change_button="$T.row('备份密码')?.querySelector('button')"
change_done="[...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '更改密码')"
pw_status="(document.querySelector('.sheet .set-form-status')?.textContent ?? '')"
t7="$B.destinations.find((d) => d.kind === 'folder')"

expect "设好了：「备份密码」那一行写着已设好，按钮是「更改」" \
  "($desc)('备份密码') === '已设置 · 忘记后任何人都无法打开备份，请妥善保管' && $change_button?.textContent === '更改' && $change_button.disabled === false"
ab eval "$t7.reachable = false; $change_button.click()" >/dev/null
expect "点「更改」：弹出改密码的窗口，旧密码、新密码、再输一遍三个框，先说输旧密码，「改好」点不了（防：不知道为什么点不了）" "$sheet_title === '更改备份密码' && $labels === '旧密码|新密码|确认密码' && $pw_status === '请先输入当前的备份密码' && $change_done?.disabled === true"
type_pw 0 'wrong horse'
type_pw 1 'brand new horse'
type_pw 2 'brand new horse'
expect "新密码两遍一样了还没勾：说去勾上" "$pw_status === '记下密码后，请勾选上方的确认项' && $change_done.disabled"
ab eval "document.querySelector('.sheet .set-check').click()" >/dev/null
expect "勾上：「改好」能点" "!$change_done.disabled && $pw_status === ''"
ab eval "$change_done.click()" >/dev/null
expect "旧密码错误：窗口不关，红字说没改成（防：输错了以为改好了）" "$pw_status === '更改失败：旧密码错误' && document.querySelector('.sheet .set-form-status').dataset.tone === 'error' && $B.sent === 'correct horse'"
type_pw 0 'correct horse'
expect "改了旧密码：红字没了" "$pw_status === ''"
# 换密码、备份那一步先停住（hold），看到了再放开，不靠赶上那一下（待定第 115 张那一类）
ab eval "$B.passwordWait = 700; $B.hold('password'); $change_done.click()" >/dev/null
expect "改好：窗口收起，在后面一个个地方换，最上面说换到哪个（防：点了不知道在干嘛）" "!document.querySelector('.sheet') && $B.sent === 'brand new horse' && $B.running?.phase === 'password' && $T.row('立即备份').querySelector('.set-label').textContent === '正在更改备份密码'"
ab eval "$B.release('password')" >/dev/null
expect "换完：弹一句 T7 没连上、还是旧密码，连上以后自动换（防：以为全都换好了）" "($toasted)('已更改备份密码；「T7」未连接，仍在使用旧密码，连接后将自动更换') && !$B.running"
check "T7 那一行、「备份密码」那一行都写着还是旧密码" "$t7_desc.textContent.endsWith('；仍在使用旧密码，连接后将自动更换') && ($desc)('备份密码') === '已设置；「T7」仍在使用旧密码，连接后将自动更换'"

ab eval "$t7.reachable = true; $B.upload = 1200; $B.hold('snapshot'); $now_button.click()" >/dev/null
expect "插上 T7、立即备份：正在备份时「更改」点不了（防：备份和换密码撞在一起）" "$B.running && $change_button.disabled === true"
ab eval "$B.release('snapshot')" >/dev/null
expect "备份完：T7 也换成新密码了，不再写还是旧密码" \
  "($toasted)('备份完成') && !$B.running && $t7.old_password === false && ($desc)('备份密码') === '已设置 · 忘记后任何人都无法打开备份，请妥善保管' && \
  !$t7_desc.textContent.includes('旧密码')"
no_page_errors "改备份密码"
