# 全链路检查的一段（只在 Linux 上走）：导出成 HTML 的一条，离开 himind 用浏览器直接打开也是好好的（媒体下载第 04 张）。
# 跑检查.sh 拼进来跑（source），放在「备份文件」那一串的最后：它存进来的一条不影响别的段。用 save、$library、$work、$agent_port、$media_port、$shell_pid。
# 直接叫后台导，再用后台浏览器打开导出的 HTML（file://，不经 himind、不经网页服务）：排得出来、样式在、图片显示。
# 点「导出」、导出的文件一个字节不差，在真窗口里查（导出.sh）；写 HTML 的是后台，两边是同一份代码。
# 不放在苹果机器上：那边头一回开浏览器要十几秒，和三串抢处理器，机器一慢就超过 agent-browser 写死的 30 秒（2026-12-23 碰上一回，和待定 83 同一句错）。
export_ab() { AGENT_BROWSER_SESSION=himind-e2e-export-$shell_pid agent-browser "$@"; }
save 9022 e2e_export "全链路检查：导出成网页" "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/clip.mp4"
export_id=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["item_id"])' $work/存.txt)
for _ in {1..150}; do
  export_kept=( $library/收藏/X/@e2e_export/*/图片/{1.webp,2.mp4}(N) )
  (( ${#export_kept} == 2 )) && break
  sleep 0.1
done
(( ${#export_kept} == 2 )) || { print -r -- "✗ 要导出的那条，图和动图没下进资料库：$(ls -R $library/收藏/X/@e2e_export 2>&1)"; exit 1; }
export_name=${export_kept[1]:h:h:t}
mkdir $work/导出的
code=$(curl -s -o $work/导出.json -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
  --data "{\"ids\": [$export_id], \"format\": \"html\", \"folder\": \"$work/导出的\"}" "http://127.0.0.1:$agent_port/v1/exports/start")
[[ $code == 200 ]] || { print -r -- "✗ 叫后台导出没成（$code）：$(cat $work/导出.json)"; exit 1; }
for _ in {1..150}; do
  curl -s --max-time 2 -o $work/导出.json "http://127.0.0.1:$agent_port/v1/exports" || true
  grep -q '"phase" *: *"done"' $work/导出.json && break
  sleep 0.1
done
export_page=$work/导出的/$export_name/$export_name.html
[[ -f $export_page ]] || { print -r -- "✗ 导出的文件夹里没有 HTML：$(cat $work/导出.json) $(ls -R $work/导出的 2>&1)"; exit 1; }
export_shown="(() => { const img = document.querySelector('figure img'), clip = document.querySelector('figure video'), who = document.querySelector('.who'); \
  const ok = location.protocol === 'file:' && document.title === '$export_name' && who?.textContent.endsWith('（@e2e_export）') === true \
    && getComputedStyle(document.querySelector('article')).maxWidth === '640px' \
    && !!img && img.complete && img.naturalWidth === 600 && img.getAttribute('src') === '图片/1.webp' \
    && clip?.getAttribute('src') === '图片/2.mp4' && clip.loop; \
  return ok || JSON.stringify({ protocol: location.protocol, title: document.title, who: who?.textContent, \
    width: img?.naturalWidth, src: img?.getAttribute('src'), clip: clip?.getAttribute('src') }); })()"
export_ab open "$(python3 -c "import pathlib, sys; print(pathlib.Path(sys.argv[1]).as_uri())" "$export_page")" >/dev/null
export_opened=""
for _ in {1..100}; do export_opened=$(export_ab eval "$export_shown" 2>&1) && [[ $export_opened == true ]] && break; sleep 0.1; done
export_ab close >/dev/null 2>&1 &!  # 关它要好几秒，不等
[[ $export_opened == true ]] || { print -r -- "✗ 后台浏览器直接打开导出的 HTML：$export_opened"; exit 1; }
print -r -- "✓ 浏览器直接打开导出的 HTML（不要 himind）：标题、作者、样式都在，原图显示出来，动图指着旁边的 图片/2.mp4、自己循环放（防：HTML 指着资料库、himind:// 的地址，离开 himind 就是一堆破图）"
rm -rf -- $work/导出的
