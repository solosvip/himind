# 全链路检查：设置「外观」（第 1 段第 37 张）和「快捷键」（待定第 40 张），跑检查.sh 拼进来跑。
# 在真窗口里选纸、调不透明度、把标星改成 G，后台都记下；后台重启、窗口重新载入（网页里记的那份清掉）还是改过的样子。
# —— 设置「外观」（第 37 张工单）：选纸、调不透明度存进后台，后台重启、窗口重新载入还在
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "打开设置" "!!document.querySelector('.sb [data-tab=\"外观\"]')"
ev "document.querySelector('.sb [data-tab=\"外观\"]').click(); true" >/dev/null
expect "到外观，纸样能点了（读到后台记着的）" "!!document.querySelector('.set-paper[data-paper=mi]:enabled')"
ev "document.querySelector('.set-paper[data-paper=mi]').click(); true" >/dev/null
expect "点米灰：选上了" "document.querySelector('.set-paper[data-paper=mi]')?.getAttribute('aria-checked') === 'true'"
ev "(() => { const s = document.querySelector('.set-slider .slider-input'); \
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(s, '80'); \
  s.dispatchEvent(new Event('input', { bubbles: true })); s.dispatchEvent(new Event('change', { bubbles: true })); return true; })()" >/dev/null
expect "拖到 80%：真窗口里纸变透、窗口标着纸透出玻璃（防：苹果的网页引擎认不得混色的写法，纸一下全没了）" "document.querySelector('[data-row=\"不透明度\"] .set-num')?.textContent === '80%' && document.querySelector('.win').hasAttribute('data-paper-see') && /(\/ 0\.8\)|, 0\.8\))/.test(getComputedStyle(document.querySelector('.win')).backgroundImage)"
# 纸调到 80%：给真窗口拍一张照，留给人看玻璃透出来的样子（看起来怎样自动测不了；透出玻璃要的外框那三样由 WindowGlassTests 守着）。
# 这台机器不让截窗口（没给录屏权限）就说一声跳过，不算没过
mkdir -p $shots
window_id=$(swift $here/窗口编号.swift $shell_pid 2>/dev/null || true)
if [[ -n $window_id ]] && screencapture -x -o -l $window_id $shots/玻璃透出-80.png 2>/dev/null && [[ -s $shots/玻璃透出-80.png ]]; then
  print -r -- "✓ 纸调到 80% 的真窗口拍了一张照，留给人看玻璃透出来的样子：$shots/玻璃透出-80.png"
else
  print -r -- "· 纸调到 80% 的真窗口没拍成照（这台机器不让截窗口），跳过"
fi
for _ in {1..30}; do curl -s --max-time 2 "http://127.0.0.1:$agent_port/v1/settings" >$work/设置.json && python3 -c "import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d['paper']=='mi' and d['paper_alpha'].get('mi')==80 else 1)" $work/设置.json && break; sleep 0.2; done
python3 -c "import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d['paper']=='mi' and d['paper_alpha'].get('mi')==80 and 'menu_bar_icon' not in d else 1)" $work/设置.json || { print -r -- "✗ 后台记着的外观不对：$(cat $work/设置.json)"; exit 1; }
print -r -- "✓ 后台记下了：米灰、米灰调到 80%，设置里不再有菜单栏图标（防：只在窗口里变了，没存进资料库）"
# 设置「快捷键」（待定第 40 张）：在真窗口里把标星改成 G，后台记下；下面后台重启、窗口重新载入还在
star_key="document.querySelector('.settings [data-row=\"标星或取消标星\"] .key-field')"
ev "document.querySelector('.sb [data-tab=\"快捷键\"]').click(); true" >/dev/null
expect "到快捷键，标星的键能点了（读到后台记着的）" "$star_key?.disabled === false && $star_key.textContent === 'S'"
ev "$star_key.click(); true" >/dev/null
expect "点它：等着按键" "!!document.querySelector('.settings .key-ask')"
ev "window.dispatchEvent(new KeyboardEvent('keydown', { key: 'g', code: 'KeyG', bubbles: true, cancelable: true })); true" >/dev/null
expect "按 G：换上" "$star_key?.textContent === 'G'"
for _ in {1..30}; do curl -s --max-time 2 "http://127.0.0.1:$agent_port/v1/settings" | python3 -c "import json,sys; sys.exit(0 if json.load(sys.stdin)['shortcuts']=={'star':'KeyG'} else 1)" 2>/dev/null && break; sleep 0.2; done
curl -s --max-time 2 "http://127.0.0.1:$agent_port/v1/settings" | python3 -c "import json,sys; sys.exit(0 if json.load(sys.stdin)['shortcuts']=={'star':'KeyG'} else 1)" || { print -r -- "✗ 后台没记下改过的快捷键"; exit 1; }
print -r -- "✓ 后台记下了改过的快捷键（防：只在窗口里变了，没存进资料库）"
stop "$agent_pid"; agent_pid=""
start_agent
# 网页里记的那份清掉再重新载入：窗口照后台记着的画，不是照网页自己记的
ev "localStorage.clear(); setTimeout(() => location.reload(), 50); true" >/dev/null
sleep 1
expect "后台重启、窗口重新载入：还是米灰 80%（防：关掉再开又变回白纸）" "!!document.querySelector('.win[data-paper-see]') && /(\/ 0\.8\)|, 0\.8\))/.test(getComputedStyle(document.querySelector('.win')).backgroundImage)"
ev "document.querySelector('[data-foot=settings]')?.click(); true" >/dev/null
expect "再打开设置" "!!document.querySelector('.sb [data-tab=\"快捷键\"]')"
ev "document.querySelector('.sb [data-tab=\"快捷键\"]').click(); true" >/dev/null
expect "标星还是 G（防：关掉再开又变回 S）" "$star_key?.textContent === 'G'"
ev "document.querySelector('.settings [data-row=\"标星或取消标星\"] [aria-label=恢复默认]').click(); true" >/dev/null
expect "恢复默认：又是 S" "$star_key?.textContent === 'S'"
# 网页进程被系统关掉（内存紧的时候）：检查口叫外框杀掉网页进程，外框重开网页，还在设置「快捷键」（待定第 144 张）
ev "window.__beforeKill = 1; true" >/dev/null
ev "himind:kill-web" >/dev/null
for _ in {1..100}; do [[ $(ev "window.__beforeKill === undefined" 2>/dev/null) == true ]] && break; sleep 0.1; done
expect "网页进程被杀掉：外框重开网页，还在设置「快捷键」（防：正在设置里，忽然回到推文列表）" \
  "window.__beforeKill === undefined && !!document.querySelector('.settings[data-tab=\"快捷键\"]')"
grep -qF '网页进程没了，重新打开' $work/外框.log || { print -r -- "✗ 外框日志里没有「网页进程没了，重新打开」那一行"; exit 1; }
print -r -- "✓ 外框日志里记了一行「网页进程没了，重新打开」（防：事后看不出为什么换了页）"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表" "$rows.length > 0"
