# 全链路检查的一段（第 22 张工单）：真窗口里加一个指向本机假 AI 服务的模型。密钥真进了钥匙串、资料库里哪个文件都搜不到；
# 后台重启、窗口重新载入以后模型还在，点「测试」后台从钥匙串拿出密钥去问，还是通的。删掉模型在 翻译.sh 最后。
# 跑检查.sh 拼进来跑（source），用它的 fake_ai、open_ai、$ai_group、$type_into、ev、check、expect、start_agent、stop、$keys_service、$library、$work。
fake_ai
open_ai
check "资料库是新的：还没有模型" "document.querySelectorAll('$ai_group [data-model]').length === 0"
ev "document.querySelector('.settings .set-add').click(); true" >/dev/null
expect "点「添加接口模型」：滑下添加接口模型的窗口" "document.querySelector('.sheet .sheet-title')?.textContent === '添加接口模型'"
ev "(() => { const type = $type_into; type('.sheet [data-field=url] input', 'http://127.0.0.1:$ai_port/v1');
  type('.sheet [data-field=model] input', 'fake-model'); type('.sheet [data-field=key] input', 'sk-e2e-good'); return true; })()" >/dev/null
ev "document.querySelector('.sheet [data-act=test]').click(); true" >/dev/null
expect "填好点「测试」：后台照填的去问本机的假 AI 服务，回「能用」（防：外框不转这条路、后台问不出去）" "/^连接正常 · [0-9.]+ 秒$/.test(document.querySelector('.sheet .set-form-status')?.textContent ?? '')"
ev "[...document.querySelectorAll('.sheet .button')].find((one) => one.textContent === '添加').click(); true" >/dev/null
expect "点「添加」：多了一行，名称空着用的是模型名，第一个模型外文翻译直接用它" \
  "document.querySelector('$ai_group [data-model] .set-label')?.textContent === 'fake-model' && \
  document.querySelector('$ai_group [data-model] .set-desc')?.textContent === '本机服务 · 用于翻译'"
model_id=$(ev "document.querySelector('$ai_group [data-model]').dataset.model" | tr -d '"')
# 只看有没有这一条，不读密码本身（读别的程序存的密码系统会弹窗问）；密码对不对，看重启以后后台带去问的那一回
security find-generic-password -s $keys_service -a $model_id >/dev/null 2>&1 || { print -r -- "✗ 钥匙串里没有 $model_id 的密钥（服务名 $keys_service）"; exit 1; }
print -r -- "✓ 密钥存进了这台 Mac 的钥匙串（检查版自己那一组）"
if grep -rlF sk-e2e-good $library >/dev/null 2>&1; then print -r -- "✗ 资料库里搜得到密钥：$(grep -rlF sk-e2e-good $library)"; exit 1; fi
print -r -- "✓ 资料库里哪个文件都搜不到密钥（防：跟着备份走、拷给别人时漏出去）"
stop "$agent_pid"; agent_pid=""
start_agent
ev "setTimeout(() => location.reload(), 50); true" >/dev/null
sleep 1
open_ai
expect "后台重启、窗口重新载入：模型还在，写着钥匙串里有密钥" "document.querySelector('$ai_group [data-model]')?.dataset.model === '$model_id'"
: >$work/AI.log
ev "document.querySelector('$ai_group [data-model] .set-test').click(); true" >/dev/null
expect "点这一行的「测试」：通了，写多快" "document.querySelector('$ai_group [data-model]')?.dataset.tested === 'ok'"
grep -qF '"authorization": "Bearer sk-e2e-good"' $work/AI.log || { print -r -- "✗ 后台问的时候没带上钥匙串里的密钥：$(cat $work/AI.log)"; exit 1; }
print -r -- "✓ 重启以后后台从钥匙串拿出密钥带上去问（防：重开就要重填密钥）"
