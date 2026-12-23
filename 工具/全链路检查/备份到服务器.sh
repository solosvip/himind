# 全链路检查的一段：备份到服务器、对象存储（第 1 段第 28 张工单）。跑检查.sh 拼进来跑（source），接在 备份.sh 后面（备份密码设好了、设置开在「备份」），
# 用它的 ev、expect、free_port、$app、$work、$library、$bundle_id、$backup_pw、$here。
# 对象存储连本机的假 S3（假S3服务.py，照 AWS 签名第 4 版核对钥匙）；服务器不开 ssh：后台一开起来就带着 --sftp-command，用系统自带的 sftp-server 当服务器。
# 在设置里加一个对象存储（先填错 Secret，测试连接说是 Secret 错了、那一项标红）、一个服务器，点「立即备份」三个地方都备份好；
# 再用应用里带的 restic 从对象存储、服务器各还原一次，和资料库一个字节不差；钥匙进了钥匙串（检查版自己那一组）、资料库里搜不到；移除时钥匙串里那一条也删了。
# 服务器用密码登录时 ssh 找后台要密码（AskPass）：直接叫一下应用里的后台，看它只答密码、问要不要接着连答 no。
s3_port=$(free_port)
s3_secret=e2e-secret
python3 $here/假S3服务.py $s3_port $work/假S3 $work/S3.log >$work/S3服务.log 2>&1 &
s3_pid=$!
for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "http://127.0.0.1:$s3_port/" && break; sleep 0.1; done
type_into='(name, value) => { const box = document.querySelector(".sheet [data-field=" + name + "] input"); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(box, value); box.dispatchEvent(new Event("input", { bubbles: true })); }'
menu_item='(text) => [...document.querySelectorAll(".menu:not([data-leaving]) [role^=menuitem]")].find((m) => m.textContent.includes(text))'
sheet_button='(label) => [...document.querySelectorAll(".sheet button")].find((b) => b.textContent === label)'
# 连服务器、建备份、传三个地方要 restic 算几回密码的钥匙，虚拟机里忙时比 expect 的 20 秒久：先多等一会儿（最多 90 秒），再照常 expect
wait_long() { for _ in {1..900}; do [[ $(ev "($1) === true" 2>/dev/null) == true ]] && return; sleep 0.1; done; }
add_remote() {
  ev "document.querySelector('.settings [data-group=备份到哪] .set-add').click(); true" >/dev/null
  expect "点「添加备份的地方」：菜单里有「$1」" "!!($menu_item)('$1')"
  ev "($menu_item)('$1').click(); true" >/dev/null
}

# —— 对象存储
add_remote 对象存储
expect "选对象存储：滑下「添加对象存储」" "document.querySelector('.sheet .sheet-title')?.textContent === '添加对象存储'"
ev "document.querySelector('.sheet [data-field=provider] button').click(); true" >/dev/null
expect "点开服务商" "!!($menu_item)('其他兼容 S3 的')"
ev "($menu_item)('其他兼容 S3 的').click(); true" >/dev/null
expect "选「其他兼容 S3 的」：多一个地址框" "!!document.querySelector('.sheet [data-field=endpoint] input')"
ev "($type_into)('endpoint', 'http://127.0.0.1:$s3_port'); ($type_into)('bucket', 'himind-e2e'); ($type_into)('key_id', 'e2e-key-id'); ($type_into)('secret', 'not-the-secret'); ($type_into)('name', '假 S3'); true" >/dev/null
ev "($sheet_button)('测试连接').click(); true" >/dev/null
wait_long "!!document.querySelector('.sheet .set-form-status[data-tone]')"
# 没过时印出提示那一行写的什么、哪一项标了红（待定第 187 张：只印 false，分不清是说错了哪一项、超时，还是没等到结果）
expect "Secret 填错了点「测试连接」：说 Secret 不对、那一项标红（防：只说连不上，不知道改哪一项；或者 restic 一直重试干等）" "(() => { \
const said = document.querySelector('.sheet .set-form-status')?.textContent ?? ''; \
const red = [...document.querySelectorAll('.sheet [data-field][data-invalid]')].map((f) => f.dataset.field); \
return (said.startsWith('AccessKey Secret 无效') && red.includes('secret')) || JSON.stringify({ said, red }); })()"
ev "($type_into)('secret', '$s3_secret'); true" >/dev/null
ev "($sheet_button)('测试连接').click(); true" >/dev/null
expect "改对再测：连上了，那里还没有备份" "document.querySelector('.sheet .set-form-status')?.textContent === '已连接：此位置尚无备份，添加后将创建备份'"
ev "($sheet_button)('添加').click(); true" >/dev/null
wait_long "!!document.querySelector('.settings [data-kind=s3]')"
expect "点「添加」：后台在假 S3 里建好备份，多一行「假 S3」（防：外框不转这条路、后台没把钥匙交给 restic）" "document.querySelector('.settings [data-kind=s3] .set-label')?.textContent === '假 S3'"
s3_id=$(ev "document.querySelector('.settings [data-kind=s3]').dataset.destination" | tr -d '"')
security find-generic-password -s $bundle_id.backup -a dest-$s3_id >/dev/null 2>&1 || { print -r -- "✗ 钥匙串里没有对象存储的钥匙（账户 dest-$s3_id）"; exit 1; }
grep -rlF $s3_secret $library 2>/dev/null && { print -r -- "✗ 资料库里搜得到对象存储的 Secret"; exit 1; }
print -r -- "✓ 对象存储的钥匙进了钥匙串（检查版自己那一组），资料库里哪个文件都搜不到（防：钥匙跟着备份放出去）"

# —— 服务器
nas=$work/远处的NAS/himind备份
add_remote 服务器
expect "选服务器：滑下「添加服务器或 NAS」" "document.querySelector('.sheet .sheet-title')?.textContent === '添加服务器或 NAS'"
ev "($type_into)('host', 'nas.local'); ($type_into)('user', 'e2e'); ($type_into)('folder', '$nas'); true" >/dev/null
ev "($sheet_button)('添加').click(); true" >/dev/null
wait_long "!!document.querySelector('.settings [data-kind=sftp]')"
expect "点「添加」：后台连上（假的 SFTP 服务器）、在那里建好备份，多一行「nas.local」" "document.querySelector('.settings [data-kind=sftp] .set-label')?.textContent === 'nas.local'"
[[ -f $nas/config ]] || { print -r -- "✗ 服务器上没建好备份：$(ls -la ${nas:h} 2>&1)"; exit 1; }

# —— 立即备份：三个地方
expect "还没备份过两个新加的：最上面说一个好了、两个还没有（防：说「均已完成」，下面等它就等了个空，待定第 161 张）" \
  "document.querySelector('.settings [data-row=立即备份] .set-desc')?.textContent.endsWith(' · 1 个备份位置已完成，2 个尚未备份') === true"
ev "document.querySelector('.settings [data-row=立即备份] button').click(); true" >/dev/null
wait_long "document.querySelector('.settings [data-row=立即备份] .set-desc')?.textContent.endsWith(' · 3 个备份位置均已完成') === true"
expect "点「立即备份」：硬盘、对象存储、服务器三个地方都备份好了（防：只传了第一个、或者服务器那种起不来）" \
  "document.querySelector('.settings [data-row=立即备份] .set-desc')?.textContent.endsWith(' · 3 个备份位置均已完成') === true && \
  [...document.querySelectorAll('.settings [data-destination] .set-desc')].every((d) => d.textContent.startsWith('上次备份：刚刚'))"
s3_restored=$work/从对象存储还原
AWS_ACCESS_KEY_ID=e2e-key-id AWS_SECRET_ACCESS_KEY=$s3_secret RESTIC_PASSWORD=$backup_pw "$app/Contents/MacOS/restic" --repo s3:http://127.0.0.1:$s3_port/himind-e2e/himind \
  --cache-dir $work/restic缓存 restore latest --target $s3_restored >$work/还原S3.log 2>&1 || { print -r -- "✗ 从对象存储还原不出来：$(tail -3 $work/还原S3.log)"; exit 1; }
diff -r $library/收藏 $s3_restored/收藏 >$work/还原差别.log 2>&1 || { print -r -- "✗ 从对象存储还原的收藏和资料库不一样：$(head -5 $work/还原差别.log)"; exit 1; }
print -r -- "✓ 从对象存储还原出来：收藏里的文件和资料库一个字节不差"
nas_restored=$work/从服务器还原
RESTIC_PASSWORD=$backup_pw "$app/Contents/MacOS/restic" --repo sftp:server:$nas -o sftp.command=/usr/libexec/sftp-server \
  --cache-dir $work/restic缓存 restore latest --target $nas_restored >$work/还原NAS.log 2>&1 || { print -r -- "✗ 从服务器还原不出来：$(tail -3 $work/还原NAS.log)"; exit 1; }
diff -r $library/收藏 $nas_restored/收藏 >$work/还原差别.log 2>&1 || { print -r -- "✗ 从服务器还原的收藏和资料库不一样：$(head -5 $work/还原差别.log)"; exit 1; }
print -r -- "✓ 从服务器还原出来：收藏里的文件和资料库一个字节不差"

# —— 服务器密码：ssh 找后台要（AskPass）
answer=$(HIMIND_ASKPASS=1 HIMIND_SSH_PASSWORD=e2e-nas-pw "$app/Contents/MacOS/Agent" "e2e@nas.local's password: " 2>&1)
asked=$(HIMIND_ASKPASS=1 HIMIND_SSH_PASSWORD=e2e-nas-pw "$app/Contents/MacOS/Agent" "Are you sure you want to continue connecting (yes/no/[fingerprint])? " 2>&1)
[[ $answer == e2e-nas-pw && $asked == no ]] || { print -r -- "✗ 后台替 ssh 答密码不对：「$answer」「$asked」"; exit 1; }
print -r -- "✓ ssh 问服务器密码时，应用里的后台只答密码、马上退出；问要不要接着连答 no（防：用密码登录的服务器连不上，或者后台被叫起来开了第二份）"

# —— 移除对象存储：钥匙串里那一条跟着删
ev "document.querySelector('.settings [data-kind=s3] [aria-label^=管理]').click(); true" >/dev/null
expect "点「管理」" "!!($menu_item)('移除')"
ev "($menu_item)('移除').click(); true" >/dev/null
expect "先问一句" "!!document.querySelector('.confirm [data-answer=yes]')"
ev "document.querySelector('.confirm [data-answer=yes]').click(); true" >/dev/null
expect "移除：那一行没了" "!document.querySelector('.settings [data-kind=s3]')"
security find-generic-password -s $bundle_id.backup -a dest-$s3_id >/dev/null 2>&1 && { print -r -- "✗ 移除以后钥匙串里还留着对象存储的钥匙"; exit 1; }
security find-generic-password -s $bundle_id.backup -a password >/dev/null 2>&1 || { print -r -- "✗ 移除目的地把备份密码也删了"; exit 1; }
print -r -- "✓ 移除对象存储：钥匙串里它的钥匙一起删了，备份密码还在（防：不用的钥匙一直留在这台 Mac 上）"
