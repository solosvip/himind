# 全链路检查的一段：视频转文字（视频转文字第 01 张）。跑检查.sh 拼进来跑（source），接在 AI 模型、翻译后面（窗口开着设置的「AI 功能」），
# 用它的 ev、check、expect、open_ai、$type_into、$rows、$author、$work、$library、$agent_port、$media_port、$ai_port（假AI服务.py 也接语音转文字）。
# 设置的「视频转写」选网上的，填本机的假服务、测试通、存上：密钥进了钥匙串（检查版自己那一组）、资料库里搜不到；
# 经本地接口存一条带视频的推文（编图.swift 编的只有声音的两秒 MP4），在详情「视频文字」那一行点「转写」：后台带着钥匙串里的密钥去问，
# 点开「文字稿」卡片里是带时间的那句话，内容.md 多了「视频文字」一节。最后回到设置（接下来的手机收集从设置的侧栏点过去）。每个 ✓ 后面写着它防什么问题。
group='.settings [data-group="视频转文字"]'
# 本地、在线语音识别那两行在单独的「语音识别」一组里（设置页微调拆出来的）
asr_group='.settings [data-group="语音识别"]'
engine="document.querySelector('$group [data-row=\"用什么转\"] .select')"
expect "设置的「AI 功能」页有「视频转写」一组，新的资料库是先不转" "$engine?.textContent.includes('不使用') === true"
ev "$engine.click(); true" >/dev/null
expect "点「用什么转」：下拉里有在线语音识别服务" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].some((one) => one.textContent === '在线语音识别服务')"
ev "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].find((one) => one.textContent === '在线语音识别服务').click(); true" >/dev/null
expect "选它：还没填，直接弹出填服务的窗口" "document.querySelector('.sheet .sheet-title')?.textContent === '在线语音识别服务'"
ev "(() => { const type = $type_into; type('.sheet [data-field=url] input', 'http://127.0.0.1:$ai_port/v1'); type('.sheet [data-field=model] input', 'fake-whisper'); type('.sheet [data-field=key] input', 'sk-e2e-speech'); return true; })()" >/dev/null
: >$work/AI.log
ev "document.querySelector('.sheet [data-act=test]').click(); true" >/dev/null
expect "填好点「测试」：后台照填的拿一小段没声音的录音去问本机的假服务，回「能用」（防：外框不转这条路、后台问不出去）" "/^连接正常 · [0-9.]+ 秒$/.test(document.querySelector('.sheet .set-form-status')?.textContent ?? '')"
grep -qF '"model": "fake-whisper"' $work/AI.log || { print -r -- "✗ 测试时后台没去问语音转文字的口子：$(cat $work/AI.log)"; exit 1; }
ev "[...document.querySelectorAll('.sheet .button')].find((one) => one.textContent === '保存').click(); true" >/dev/null
expect "点「保存」：窗口收起，用什么转是网上的，服务那一行写本机服务 · fake-whisper" \
  "!document.querySelector('.sheet:not([data-leaving])') && $engine?.textContent.includes('在线语音识别服务') === true && \
  document.querySelector('$asr_group [data-row=\"网上的语音识别服务\"] .set-desc')?.textContent === '本机服务 · fake-whisper'"
security find-generic-password -s $bundle_id.transcribe -a online >/dev/null 2>&1 || { print -r -- "✗ 钥匙串里没有语音识别的密钥（服务名 $bundle_id.transcribe）"; exit 1; }
if grep -rlF sk-e2e-speech $library >/dev/null 2>&1; then print -r -- "✗ 资料库里搜得到语音识别的密钥：$(grep -rlF sk-e2e-speech $library)"; exit 1; fi
print -r -- "✓ 语音识别的密钥存进了钥匙串（检查版自己那一组），资料库里哪个文件都搜不到（防：跟着备份走、拷给别人时漏出去）"

# 经本地接口存一条带视频的推文（照插件发的样子，内容是编的）
code=$(python3 - 9012 e2e_talk "全链路检查：会说话的视频" "http://127.0.0.1:$media_port/vid/avc1/64x48/talk.mp4" "http://127.0.0.1:$media_port/photo.jpg" <<'PY' | curl -s -o $work/存.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json, sys
tid, handle, text, clip, poster = sys.argv[1:6]
user = {"__typename": "User", "rest_id": "u-" + handle, "core": {"screen_name": handle, "name": handle}}
video = {"type": "video", "media_url_https": poster, "expanded_url": f"https://x.com/{handle}/status/{tid}/video/1", "original_info": {"width": 64, "height": 48},
         "video_info": {"duration_millis": 2000, "variants": [{"content_type": "video/mp4", "bitrate": 64000, "url": clip}]}}
legacy = {"id_str": tid, "user_id_str": "u-" + handle, "conversation_id_str": tid, "full_text": text, "favorite_count": 1,
          "created_at": "Thu Oct 22 08:00:00 +0000 2026", "extended_entities": {"media": [video]}}
tweet = {"__typename": "Tweet", "rest_id": tid, "core": {"user_results": {"result": user}}, "legacy": legacy}
# 照第 1 版（旧插件）的样子发：himind 照旧收，这条路也在真窗口里走一遍（跑检查.sh 照第 2 版发）
print(json.dumps({"version": 1, "source": "x", "action": "save", "page_url": "https://x.com/home",
                  "root": {"kind": "tweet", "id": tid, "url": f"https://x.com/i/status/{tid}"}, "conversation_id": tid,
                  "tweets": [tweet], "captured_at": "2026-11-10T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $code == 200 ]] || { print -r -- "✗ 经本地接口存带视频的那条没存上（$code）：$(cat $work/存.txt)"; exit 1; }
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "点「返回」离开设置" "!!document.querySelector('.sb [data-scope=\"\"]')"
ev "document.querySelector('.sb [data-scope=\"\"]').click(); true" >/dev/null
expect "回到全部推文：带视频的那条在最上面" "($author)(${rows}[0]) === '@e2e_talk'"
# 列表里原地放（待定第 26 张）：真窗口里点行上的播放按钮。那段有声音，音量压到几乎听不见（静音的谁都放得出来，验不出「先拿地址再放」会不会被拦下）
quiet="document.addEventListener('loadstart', (event) => { event.target.volume = 0.01; }, { capture: true, once: true })"
ev "$quiet; ${rows}[0].querySelector('.tw-play-here').click(); true" >/dev/null
here_video="${rows}[0].querySelector('video.player-video')"
expect "列表里点播放按钮：在那一格里放起来，从资料库读（防：先向后台拿地址、再放，被 WKWebView 当成没点过、不许出声）" "(() => { const v = $here_video; return !!v && v.src.startsWith('himind://files/item/') && !v.muted && v.currentTime > 0.2; })()"
check "详情没跟着打开（防：点播放跳去详情）" "!document.querySelector('.tweet-detail-author') || document.querySelector('.tweet-detail-author').textContent !== '@e2e_talk'"
ev "$here_video?.pause(); true" >/dev/null
ev "${rows}[0].click(); true" >/dev/null
expect "详情里的视频也是 himind 自己的播放器，没有系统的播放条" "(() => { const v = document.querySelector('.tweet-detail video.player-video'); return !!v && !v.controls && v.src.startsWith('himind://files/item/') && v.readyState >= 1 && !!document.querySelector('.tweet-detail .player-start'); })()"
cap="document.querySelector('.tweet-detail [data-row=\"video-text\"] .vt-cap')"
expect "打开它：属性表里「视频文字」一行是「转写」胶囊，没说要先去设置（待定第 29 张）" "$cap?.dataset.transcript === 'none' && $cap.textContent === '转写' && !document.querySelector('.tweet-detail [data-row=\"video-text\"] .vt-note')"
: >$work/AI.log
ev "$cap.click(); true" >/dev/null
expect "点「转写」：后台取出声音去问，转好了胶囊写「文字稿」（防：外框不转这条路、后台排进去不转、转好了窗口不跟着变）" "$cap?.dataset.transcript === 'done' && $cap.textContent === '文字稿'"
ev "$cap.click(); true" >/dev/null
expect "点「文字稿」：卡片里是带时间的那句话" "document.querySelector('.tweet-detail .vt-card .vt-seg')?.textContent === '00:00全链路检查转出的话'"
grep -qF '"authorization": "Bearer sk-e2e-speech"' $work/AI.log || { print -r -- "✗ 转文字时后台没带上钥匙串里的密钥去问：$(cat $work/AI.log)"; exit 1; }
print -r -- "✓ 转文字时后台从钥匙串拿出密钥，去问设置里填的语音识别服务"
talked=$(grep -rlF --include=内容.md '全链路检查：会说话的视频' $library | head -1)
if [[ -n $talked ]] && grep -qF '## 视频文字' $talked && grep -qF '[00:00] 全链路检查转出的话' $talked && [[ -f ${talked:h}/.视频文字.json ]]; then
  print -r -- "✓ 内容.md 末尾多了「视频文字」一节、带时间戳，收藏文件夹里存着 .视频文字.json（防：文字只在窗口里，AI 读 内容.md 读不到）"
else
  print -r -- "✗ 内容.md 里没有视频文字：${talked:-找不到那一条的 内容.md}"; exit 1
fi
open_ai
