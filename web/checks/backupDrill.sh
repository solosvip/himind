# 网页检查：设置「备份」里的恢复演练（browserCheck.sh 拼进来跑，第 1 段第 30 张工单；接在 backupSchedule.sh 后面：服务器备份过一回、T7 刚加还没备份，
# 用 backup.sh 的 $B、$desc、$now_button、$menu_item，backupSchedule.sh 的 $toasted、$server）。
# 看：「备份状态」最下面一行「恢复演练」，说还没做过、每月自动做一次；只有一个备份成过的地方时「现在演练」直接演练它，演练时最上面、那个地方、这一行都说在演练，
# 做完弹一句通过、这一行说上回什么时候；还没备份成过的地方「管理」里的「恢复演练」灰着；好几个能演练的地方时先问演练哪一个；
# 没通过：弹一句说哪个为什么，这一行、那个地方、最上面都标黄；后台不收说为什么；正在备份时点不了。每个 ✓ 后面写着它防什么问题。
drill_button="$T.row('恢复演练')?.querySelector('button')"
drill_tone="$T.row('恢复演练')?.querySelector('.set-desc [data-tone]')?.dataset.tone"
t7_desc="$T.\$('.settings [data-kind=folder] .set-desc')"
names="() => [...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitem]')].map((m) => m.textContent.trim()).join('|')"

check "「备份状态」最下面一行是恢复演练：说还没做过、每月自动做一次（防：不知道备份到底还原不还原得出来）" \
  "[...$T.group('备份状态').querySelectorAll('[data-row]')].at(-1)?.dataset.row === '恢复演练' && ($desc)('恢复演练') === '尚未进行 · 每月自动进行一次'"
# 演练、备份那一步先停住（hold），看到了再放开，不靠赶上那一下（待定第 115 张那一类）
ab eval "$B.drillWait = 1500; $B.hold('drill'); $drill_button.click()" >/dev/null
expect "只有服务器备份成过：「现在演练」直接演练它，按钮转圈写正在演练，最上面、那一行都说在演练（防：点了没反应、不知道在干嘛）" "$B.running?.phase === 'drill' && $B.running.destination === $server.id && $drill_button.textContent.includes('正在演练') && $drill_button.getAttribute('aria-busy') === 'true' && $T.row('立即备份').querySelector('.set-label').textContent === '正在恢复演练' && $T.\$('.settings [data-kind=sftp] .set-desc').textContent === '正在恢复演练' && ($desc)('恢复演练').startsWith('正在对「' + $server.name + '」进行恢复演练')"
check "演练时「立即备份」也在忙、点了不算（防：备份和演练撞在一起）" "$now_button.textContent.includes('正在演练') && $now_button.getAttribute('aria-busy') === 'true'"
ab eval "$B.release('drill')" >/dev/null
expect "演练完：弹一句通过、还原了几个文件，这一行说上回什么时候（防：做完了不知道结果）" \
  "($toasted)('恢复演练已通过：随机还原的 20 个文件均与本机一致') && ($desc)('恢复演练') === '刚刚已通过 · 每月自动进行一次' && $drill_tone === undefined && !$B.running"

ab eval "$T.\$('.settings [data-kind=folder] [aria-label^=管理]').click()" >/dev/null
expect "「管理」里有「恢复演练」，在历史版本和移除中间；T7 还没备份成过，灰着（防：点了才说不行）" "($names)() === '历史版本|恢复演练|移除' && ($menu_item)('恢复演练').disabled === true"
ab press Escape >/dev/null
expect "按 Esc 收起菜单" "!document.querySelector('.menu:not([data-leaving])')"

# —— 两个能演练的地方：先问；没通过
ab eval "const t7 = $B.destinations.find((d) => d.kind === 'folder'); Object.assign(t7, { last_at: new Date().toISOString(), last_ok_at: new Date().toISOString(), last_result: 'ok', last_files: 23, last_added: 4404019 }); $B.drillWait = 300; $B.drillFail = '随机还原的 20 个文件中，有 1 个与本机不一致：收藏/a.webp'" >/dev/null
expect "T7 备份成了" "!$t7_desc.textContent.startsWith('尚未备份')"
ab eval "$drill_button.click()" >/dev/null
expect "两个地方都备份成过：「现在演练」先弹菜单问演练哪一个（防：不知道演练的是哪个）" "($names)() === $B.destinations.map((d) => d.name).join('|')"
ab eval "($menu_item)('T7').click()" >/dev/null
expect "演练 T7 没通过：弹一句说哪个为什么（防：没通过也不知道）" "($toasted)('「T7」恢复演练未通过：随机还原的 20 个文件中，有 1 个与本机不一致：收藏/a.webp')"
expect "这一行、T7 那一行、最上面都标黄（防：过后再看备份页还是一片好）" \
  "($desc)('恢复演练') === '「T7」刚刚未通过：随机还原的 20 个文件中，有 1 个与本机不一致：收藏/a.webp' && $drill_tone === 'warn' && \
  $t7_desc.querySelector('.set-flag')?.textContent === '恢复演练未通过' && ($desc)('立即备份') === '1 个备份位置恢复演练未通过，详见下方'"

ab eval "$B.drillReject = '找不到 /Volumes/T7/himind备份：外接硬盘未连接，请连接后再演练'; $T.\$('.settings [data-kind=folder] [aria-label^=管理]').click()" >/dev/null
expect "T7 的「管理」里「恢复演练」能点了" "($menu_item)('恢复演练')?.disabled === false"
ab eval "($menu_item)('恢复演练').click()" >/dev/null
expect "后台不收：提示条说为什么（防：点了没反应）" "($toasted)('无法开始恢复演练：找不到 /Volumes/T7/himind备份：外接硬盘未连接，请连接后再演练') && !$B.running"
ab eval "$B.drillReject = null; $B.drillFail = null; $T.\$('.settings [data-kind=folder] [aria-label^=管理]').click()" >/dev/null
expect "再打开 T7 的「管理」" "($menu_item)('恢复演练')?.disabled === false"
ab eval "($menu_item)('恢复演练').click()" >/dev/null
expect "再演练一回通过了：不再标黄，这一行说都通过了" \
  "($desc)('恢复演练') === '刚刚全部通过 · 每月自动进行一次' && $drill_tone === undefined && !$t7_desc.querySelector('.set-flag') && \
  ($desc)('立即备份').endsWith(' · 2 个备份位置均已完成')"

ab eval "$B.upload = 1200; $B.hold('snapshot'); $now_button.click()" >/dev/null
expect "正在备份时：「现在演练」点不了" "$B.running && $B.running.phase !== 'drill' && $drill_button.disabled === true"
ab eval "$B.release('snapshot')" >/dev/null
expect "备份完说备份的结果（不是演练的）" "($toasted)('备份完成') && !$B.running && $drill_button.disabled === false"
no_page_errors "恢复演练"
