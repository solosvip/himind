# 全链路检查的一段：备份（第 1 段第 27 张工单；历史版本和什么时候备份是第 29 张加的，恢复演练、改备份密码是第 30 张）。跑检查.sh 拼进来跑（source），用它的 ev、check、expect、$app、$work、$library、$bundle_id。
# 外框启动时带着 --pick-folder $work/备份盘：点「添加备份的地方」、选「外接硬盘或文件夹」不弹面板，直接回这个临时文件夹（检查版绝不弹面板等人点）。
# 在设置里设密码（输两遍、勾「我已经抄下来了」）、加这个文件夹、点「立即备份」；看密码进了钥匙串（检查版自己那一组）、资料库里搜不到；
# 再用应用里带的那个 restic、拿同一个密码还原到临时文件夹：收藏和资料库里的一个字节不差，数据库的快照打得开、条数对；
# 数据库、模型、运行环境、缓存几个文件夹没进备份；拍快照用的临时文件夹备份完就删了。
backup_pw=e2e-backup-pass-1
backup_disk=$work/备份盘
mkdir -p $backup_disk
source $here/等备份.sh
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "打开设置" "!!document.querySelector('.sb [data-tab=备份]')"
ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
expect "到备份：还没设密码，「设备份密码」能点" "document.querySelector('.settings [data-row=备份密码] button')?.disabled === false"
ev "document.querySelector('.settings [data-row=备份密码] button').click(); true" >/dev/null
expect "点「设备份密码」：滑下设密码的窗口" "document.querySelector('.sheet .sheet-title')?.textContent === '设置备份密码'"
ev "(() => { const set = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set; for (const box of document.querySelectorAll('.sheet input[type=password]')) { set.call(box, '$backup_pw'); box.dispatchEvent(new Event('input', { bubbles: true })); } return true; })()" >/dev/null
ev "document.querySelector('.sheet .set-check').click(); true" >/dev/null
done_button="[...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '设置密码')"
expect "输两遍、勾上「我已经抄下来了」：「设好」能点" "$done_button?.disabled === false"
ev "$done_button.click(); true" >/dev/null
expect "点「设好」：后台记下，写已设好（防：外框不转这条路）" "document.querySelector('.settings [data-row=备份密码] .set-desc')?.textContent === '已设置 · 忘记后任何人都无法打开备份，请妥善保管'"
# 和 AI 模型那步一样只看有没有这一条，不读密码本身；密码对不对，看下面拿它还原得出来
security find-generic-password -s $bundle_id.backup -a password >/dev/null 2>&1 || { print -r -- "✗ 钥匙串里没有备份密码（服务名 $bundle_id.backup）"; exit 1; }
grep -rlF $backup_pw $library 2>/dev/null && { print -r -- "✗ 资料库里搜得到备份密码"; exit 1; }
print -r -- "✓ 备份密码进了钥匙串（检查版自己那一组），资料库里哪个文件都搜不到（防：密码跟着备份一起放出去，加密等于没加）"

ev "document.querySelector('.settings [data-group=备份到哪] .set-add').click(); true" >/dev/null
folder_item="[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitem]')].find((m) => m.textContent.includes('外接硬盘或文件夹'))"
expect "点「添加备份的地方」：菜单里有「外接硬盘或文件夹」" "!!$folder_item"
ev "$folder_item.click(); true" >/dev/null
expect "选「外接硬盘或文件夹」：外框回那个临时文件夹，后台在里面建好备份，多一行「备份盘」（防：外框不转选文件夹、后台没叫 restic）" "document.querySelector('.settings [data-destination] .set-label')?.textContent === '备份盘' && (document.querySelector('.settings [data-destination] .set-desc')?.textContent ?? '').endsWith('备份盘/himind备份')"
[[ -f $backup_disk/himind备份/config ]] || { print -r -- "✗ 选的文件夹里没建好备份：$(ls -la $backup_disk)"; exit 1; }
print -r -- "✓ 后台在选的文件夹里建了「himind备份」，里面是加了密的备份"
ev "document.querySelector('.settings [data-row=立即备份] button').click(); true" >/dev/null
expect "点「立即备份」：拍快照、传完，写刚刚备份过（防：后台叫不动应用里带的 restic）" \
  "/^上次备份：刚刚/.test(document.querySelector('.settings [data-destination] .set-desc')?.textContent ?? '') && \
  document.querySelector('.settings [data-row=立即备份] .set-desc')?.textContent.endsWith(' · 已完成') === true"
expect "比对、清理也做完了，按钮又能点（检查自己的准备）" "$backup_idle"
[[ ! -e $library/.备份快照 ]] || { print -r -- "✗ 备份完，拍快照用的临时文件夹还留在资料库里"; exit 1; }
print -r -- "✓ 拍快照用的临时文件夹备份完就删了"

restored=$work/还原
RESTIC_PASSWORD=$backup_pw "$app/Contents/MacOS/restic" --repo $backup_disk/himind备份 --cache-dir $work/restic缓存 restore latest --target $restored >$work/还原.log 2>&1 || { print -r -- "✗ 用应用里带的 restic 还原不出来：$(tail -3 $work/还原.log)"; exit 1; }
diff -r $library/收藏 $restored/收藏 >$work/还原差别.log 2>&1 || { print -r -- "✗ 还原出来的收藏和资料库里的不一样：$(head -5 $work/还原差别.log)"; exit 1; }
print -r -- "✓ 用应用里带的 restic、拿同一个密码还原出来：收藏里的文件和资料库里一个字节不差"
live=$(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" "select count(*) from items")
copy=$(sqlite3 "file:$restored/.备份快照/核心库.sqlite?mode=ro" "pragma integrity_check; select count(*) from items" | tr '\n' ' ')
[[ $copy == "ok $live " ]] || { print -r -- "✗ 还原出来的数据库快照不对：$copy（资料库里 $live 条）"; exit 1; }
print -r -- "✓ 数据库的快照还原出来打得开、没坏，条数和资料库里一样（${live} 条）"
for skipped in 数据库 模型 运行环境 缓存; do
  [[ ! -e $restored/$skipped ]] || { print -r -- "✗ $skipped 也进了备份（规格：模型、运行环境、缓存不备份，数据库只备份快照）"; exit 1; }
done
print -r -- "✓ 数据库、模型、运行环境、缓存几个文件夹没进备份"

# 自动备份（第 29 张工单）：「查看历史版本」叫后台用应用里带的 restic 读出来；「什么时候备份」改成每天 3 点，记进核心库
ev "document.querySelector('.settings [data-row=历史版本] button').click(); true" >/dev/null
version_rows="[...document.querySelectorAll('.sheet [data-versions] .set-row')]"
expect "点「查看历史版本」：只有一个地方直接打开，读出刚才那一份，写着今天几点、多少文件（防：外框不转这条路、读法和 restic 的对不上）" "$version_rows.length === 1 && /^今天 \\d+:\\d\\d$/.test(${version_rows}[0].querySelector('.set-label').textContent) && /个文件/.test(${version_rows}[0].querySelector('.set-desc')?.textContent ?? '')"
ev "[...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '关闭').click(); true" >/dev/null
expect "点「关闭」：窗口收起" "!document.querySelector('.sheet')"
# 先等下拉能点（上一回存完，不然还灰着、点不开）；菜单只找没在淡出的（刚关的那个排在前面，点中它存的是旧样子；2026-11-20 PR #108）
pick_radio() {
  expect "「$1」的下拉能点（上一回存完了）" "document.querySelector('.settings [data-row=$1] .select')?.disabled === false"
  ev "document.querySelector('.settings [data-row=$1] .select').click(); true" >/dev/null
  expect "点开「$1」的下拉，有「$2」" "!![...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitemradio]')].find((m) => m.textContent.trim() === '$2')"
  ev "[...document.querySelectorAll('.menu:not([data-leaving]) [role=menuitemradio]')].find((m) => m.textContent.trim() === '$2').click(); true" >/dev/null
}
pick_radio 什么时候备份 每天一次
expect "换成每天一次：多出「每天几点」" "!!document.querySelector('.settings [data-row=每天几点] .select')"
pick_radio 每天几点 3:00
expect "挑 3 点：下面写下次大约（明天）3:00（防：后台没照新的规矩算）" "/^预计下次备份：(明天 )?3:00$/.test(document.querySelector('.settings [data-row=什么时候备份] .set-desc')?.textContent ?? '')"
saved=$(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" "select value from settings where key = 'backup_schedule'")
[[ $saved == *'"mode":"daily"'* && $saved == *'"hour":3'* ]] || { print -r -- "✗ 核心库里记的规矩不对：$saved"; exit 1; }
print -r -- "✓ 规矩记进了核心库（每天 3 点），重开 himind 照它来"
pick_radio 什么时候备份 每小时
expect "换回每小时" "/^预计下次备份：/.test(document.querySelector('.settings [data-row=什么时候备份] .set-desc')?.textContent ?? '')"
# 恢复演练（第 30 张工单）：「现在演练」叫后台用应用里带的 restic 抽查备份数据、随机还原几个文件和资料库里的对；还原来对的文件对完就删
ev "document.querySelector('.settings [data-row=恢复演练] button').click(); true" >/dev/null
expect "点「现在演练」：只有一个地方直接演练，做完弹一句通过、这一行写上回刚刚通过了（防：外框不转这条路、restic 的 check 和 ls 读法对不上）" \
  "[...document.querySelectorAll('.toast')].some((t) => t.textContent.startsWith('恢复演练已通过：')) && \
  (document.querySelector('.settings [data-row=恢复演练] .set-desc')?.textContent ?? '').endsWith('已通过 · 每月自动进行一次')"
[[ -z "$(ls -A $library/缓存/恢复演练 2>/dev/null)" ]] || { print -r -- "✗ 恢复演练还原来对的文件留在资料库里：$(ls $library/缓存/恢复演练)"; exit 1; }
print -r -- "✓ 恢复演练还原来对的文件对完就删了（防：每月在资料库里多留一份）"
# 改备份密码（第 30 张工单）：「备份密码」那一行点「更改」，输旧密码、新密码两遍、勾抄下来、「改好」；后台用应用里带的 restic 把备份盘那份换成新密码。
# 后面的备份到服务器、还原都用新密码（$backup_pw 换成新的）：新密码真的接得上
new_pw=e2e-backup-pass-2
ev "document.querySelector('.settings [data-row=备份密码] button').click(); true" >/dev/null
expect "点「更改」：滑下改密码的窗口，旧密码、新密码、再输一遍三个框" "document.querySelector('.sheet .sheet-title')?.textContent === '更改备份密码' && document.querySelectorAll('.sheet input[type=password]').length === 3"
ev "(() => { const set = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set; const boxes = document.querySelectorAll('.sheet input[type=password]'); ['$backup_pw', '$new_pw', '$new_pw'].forEach((value, i) => { set.call(boxes[i], value); boxes[i].dispatchEvent(new Event('input', { bubbles: true })); }); document.querySelector('.sheet .set-check').click(); return true; })()" >/dev/null
change_done="[...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '更改密码')"
expect "输好、勾上：「改好」能点" "$change_done?.disabled === false"
ev "$change_done.click(); true" >/dev/null
expect "点「改好」：窗口收起，换完弹一句改好了（防：外框不转这条路、restic 换不成）" "!document.querySelector('.sheet') && [...document.querySelectorAll('.toast')].some((t) => t.textContent.startsWith('已更改备份密码'))"
# 跑检查.sh 开着 set -e：旧密码打不开时 restic 回 12，先记下退出码再判，不让它当场退出
old_code=0
RESTIC_PASSWORD=$backup_pw "$app/Contents/MacOS/restic" --repo $backup_disk/himind备份 --cache-dir $work/restic缓存 cat config >/dev/null 2>&1 || old_code=$?
[[ $old_code == 12 ]] || { print -r -- "✗ 改了密码，备份盘那份用旧密码打开时 restic 回 $old_code（应是 12：密码不对）"; exit 1; }
RESTIC_PASSWORD=$new_pw "$app/Contents/MacOS/restic" --repo $backup_disk/himind备份 --cache-dir $work/restic缓存 snapshots --json >$work/新密码.log 2>&1 || { print -r -- "✗ 新密码打不开备份盘那份：$(tail -3 $work/新密码.log)"; exit 1; }
print -r -- "✓ 改了备份密码：备份盘那份旧密码打不开、新密码打得开，以前的备份都在"
grep -rlF $new_pw $library 2>/dev/null && { print -r -- "✗ 资料库里搜得到新的备份密码"; exit 1; }
print -r -- "✓ 新的备份密码也只在钥匙串里，资料库里搜不到"
backup_pw=$new_pw
