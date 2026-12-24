# 全链路检查的一段：Telegram 机器人（第 1 段第 26 张工单）。跑检查.sh 拼进来跑（source），用它的 ev、check、expect、start_agent、$rows、$work……
# 2026-11-19 第 27 张工单从跑检查.sh 挪出来（那个文件到了 500 行，只许变短）。
# —— Telegram 机器人（第 26 张工单）：后台连本机的假 Telegram（假Telegram服务.py，后台一开起来就带着 --telegram 指过去）。
# 在设置里贴口令连上；有人发第一句话就认下；认下的账号发 X 链接（检查版上不了网，拿不全），进收件箱、机器人回「暂时拿不全，已放进收件箱」；
# 别的账号发的不理。
# 口令进了钥匙串（检查版自己那一组）、资料库里哪个文件都搜不到；后台重启接着收；断开以后钥匙串里那一条也没了
tg_send() { curl -s --max-time 2 -o /dev/null -X POST -H 'Content-Type: application/json' -d "$1" "http://127.0.0.1:$tg_port/send"; }
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "打开设置" "!!document.querySelector('.settings')"
ev "document.querySelector('.sb [data-tab=收集]').click(); true" >/dev/null
expect "到设置的「收集」：Telegram 那一行写未设置" "document.querySelector('.settings [data-row=Telegram] .set-desc')?.textContent === '未设置'"
ev "document.querySelector('.settings [data-row=Telegram] .set-end button').click(); true" >/dev/null
expect "点进 Telegram 那一页：机器人还没连上，三步里前两步亮着" "(document.querySelector('.settings [data-row=机器人]')?.textContent ?? '').startsWith('未连接') \
  && document.querySelectorAll('.settings .set-tg-step[data-state=now]').length === 2"
ev "(() => { const box = document.querySelector('.settings .set-tg-form input'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(box, '$tg_token'); box.dispatchEvent(new Event('input', { bubbles: true })); return true; })()" >/dev/null
ev "document.querySelector('.settings .set-tg-form button[type=submit]').click(); true" >/dev/null
expect "贴口令点「连上」：后台问过假 Telegram，等第一句话（防：外框不转这条路、后台没去问）" "/等待你给 @himind_e2e_bot 发送第一条消息/.test(document.querySelector('.settings [data-row=机器人] .set-desc')?.textContent ?? '')"
# 和 AI 模型那步一样只看有没有这一条，不读口令本身（读别的程序存的密码系统会弹窗问，CI 的临时钥匙串直接不给）；口令对不对，看后台重启以后接着收的那一步
security find-generic-password -s $tg_service -a bot >/dev/null 2>&1 || { print -r -- "✗ 钥匙串里没有机器人的口令（服务名 $tg_service）"; exit 1; }
grep -rlF $tg_token $library 2>/dev/null && { print -r -- "✗ 资料库里搜得到机器人的口令"; exit 1; }
print -r -- "✓ 口令进了钥匙串（检查版自己那一组），资料库里哪个文件都搜不到（防：口令跟着资料库备份走、被别的程序读到）"
tg_send '{"from": 42, "username": "e2e_me", "text": "/start"}'
expect "手机上发了第一句话：这一页自己变过来，只认这个账号（防：要用户回来刷新）" "document.querySelector('.settings [data-row=账号]')?.textContent?.includes('仅接收 @e2e_me') && !document.querySelector('.settings .set-tg')"
tg_send '{"from": 99, "username": "stranger", "text": "https://x.com/e2e_stranger/status/9010"}'
tg_send '{"from": 42, "username": "e2e_me", "text": "看这条 https://x.com/e2e_tg/status/9009?s=20"}'
listed='"text": "这条推文暂时拿不全，已放进收件箱，回电脑在 himind 里打开就能存"'
for _ in {1..100}; do grep -qF $listed $work/Telegram.log 2>/dev/null && break; sleep 0.1; done
grep -qF $listed $work/Telegram.log || { print -r -- "✗ 机器人没回「暂时拿不全，已放进收件箱」：$(cat $work/Telegram.log)"; exit 1; }
grep -qF '"chat": 99' $work/Telegram.log && { print -r -- "✗ 别的账号发的也回了"; exit 1; }
print -r -- "✓ 认下的账号发 X 链接，拿不全：机器人回「暂时拿不全，已放进收件箱」（防：回「已存入」，回电脑找不到）；别的账号发的不回"
expect "设置里写刚存下一条" "/正在接收 · 刚刚收到一条/.test(document.querySelector('.settings [data-row=机器人] .set-desc')?.textContent ?? '')"
stop "$agent_pid"; agent_pid=""
start_agent
: >$work/Telegram.log
tg_send '{"from": 42, "username": "e2e_me", "text": "https://x.com/e2e_someone"}'
tg_unsupported='这里面没有能保存的链接'
for _ in {1..100}; do grep -qF "$tg_unsupported" $work/Telegram.log 2>/dev/null && break; sleep 0.1; done
grep -qF "$tg_unsupported" $work/Telegram.log || { print -r -- "✗ 后台重启以后机器人没接着收：$(cat $work/Telegram.log)"; exit 1; }
print -r -- "✓ 后台重启：从钥匙串拿出口令接着收；发没处点保存的链接（X 上不是推文的）回「$tg_unsupported」（防：重启以后机器人哑了）"
expect "窗口重新连上后台：设置里还是只认这个账号，「断开」能点" "!document.querySelector('[role=status]') && document.querySelector('.settings [data-row=账号]')?.textContent?.includes('仅接收 @e2e_me') && document.querySelector('.settings [data-row=机器人] button')?.disabled === false"
ev "document.querySelector('.settings [data-row=机器人] button').click(); true" >/dev/null
expect "点「断开」：先问一句" "!!document.querySelector('.confirm .confirm-actions')"
ev "document.querySelector('.confirm [data-answer=yes]').click(); true" >/dev/null
expect "确认断开：回到还没连上" "(document.querySelector('.settings [data-row=机器人]')?.textContent ?? '').startsWith('未连接')"
for _ in {1..30}; do security find-generic-password -s $tg_service -a bot >/dev/null 2>&1 || break; sleep 0.1; done
security find-generic-password -s $tg_service -a bot >/dev/null 2>&1 && { print -r -- "✗ 断开了，钥匙串里机器人的口令还在"; exit 1; }
print -r -- "✓ 断开以后钥匙串里机器人的口令也删了"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表：Telegram 发来的那条没存成半截的，别的账号发的也没存" "!!${rows}[0] && ![...${rows}].some((row) => /e2e_tg|e2e_stranger/.test(row.textContent))"
expect "收件箱里多一行「@e2e_tg 的推文」，来自 Telegram（手机收件箱那一段留下推文、小红书、抖音、Reddit、YouTube、GitHub、网页七行，这是第 8 行）；别的账号发的不在" \
  "document.querySelector('.inbox-count')?.textContent === '8' && document.querySelector('[data-foot=inbox]')?.getAttribute('aria-label') === '收件箱：8 条'"
ev "document.querySelector('[data-foot=inbox]').click(); true" >/dev/null
expect "点开收件箱：Telegram 发来的推文在最上面" \
  "/^@e2e_tg 的推文.*来自 Telegram/.test(document.querySelector('.inbox-row')?.textContent ?? '') \
  && !/e2e_stranger/.test(document.querySelector('.inbox-list')?.textContent ?? '')"
ev "document.querySelector('.sb [data-source=x]').click(); true" >/dev/null
expect "回到推文列表" "!!${rows}[0]"
