# 全链路检查的一段：导出整条收藏（媒体下载第 04 张）。跑检查.sh 拼进来跑（source），接在看大图后面，用它的 ev、check、expect、$work、$library。
# 开着的是看大图那条（@e2e_viewer：一张原图、一段动图，都存在资料库里）。设置里导出放哪是默认的「下载」、不问（下载与导出「导出放哪」）：
# 点「导出」下的一样不弹面板，直接导进「下载」——检查版的「下载」是外框给的临时文件夹（--save-to $work/存的图），绝不是用户的「下载」。
# 在详情工具栏的「更多」里点「导出 ▸ HTML 网页」，等提示条说「已导出到「下载」：这条的文件夹」：导出的文件夹里一个 HTML 加 图片/，图和资料库里的一个字节不差；
# 资料库里这条的文件夹导出前后一样；再用后台浏览器直接打开这个 HTML（file://，不经 himind）：排得出来、样式在、图片显示。
# 看完删掉导出的那个文件夹。不点「打开文件夹」（不开访达）。每个 ✓ 后面写着它防什么问题。
# 最后一步要用的后台浏览器开起来要好几秒：先叫它开着，前面几步照走
export_ab() { AGENT_BROWSER_SESSION=himind-e2e-export agent-browser "$@"; }
export_ab open about:blank >/dev/null 2>&1 &
export_warm=$!
export_disk=$work/存的图
viewer=( $library/收藏/X/@e2e_viewer/*(/N) )
(( ${#viewer} == 1 )) || { print -r -- "✗ 资料库里找不到看大图那条的文件夹（$library/收藏/X/@e2e_viewer/）"; exit 1; }
folder_sums() { (cd "$1" && find . -type f -print0 | sort -z | xargs -0 shasum) }
viewer_before=$(folder_sums $viewer[1])
more_button="[...document.querySelectorAll('.detail-pane .tb-right .cap-button')].find((one) => one.getAttribute('aria-label') === '更多')"
menu_item="(level, label) => [...(document.querySelectorAll('.menu:not([data-leaving])')[level]?.querySelectorAll('.menu-item') ?? [])].find((one) => one.querySelector('.menu-name')?.textContent === label)"
expect "看大图关了，详情里开着的还是看大图那条" "!document.querySelector('.qv:not([data-leaving])') && document.querySelector('.tweet-detail-author')?.textContent === '@e2e_viewer' && !!$more_button"
ev "$more_button.click(); true" >/dev/null
expect "点详情工具栏的「更多」：有「导出」" "!!($menu_item)(0, '导出')"
ev "($menu_item)(0, '导出').click(); true" >/dev/null
expect "点「导出」：下一级有「HTML 网页」" "!!($menu_item)(1, 'HTML 网页')"
ev "($menu_item)(1, 'HTML 网页').click(); true" >/dev/null
done_text=$(python3 -c 'import json, sys; print(json.dumps(sys.argv[1], ensure_ascii=False))' "已导出到「下载」：${viewer[1]:t}")
expect "导完：提示条说导进「下载」里这条的文件夹，带「打开文件夹」（防：外框不转导出的路、不认导出放哪那一种，点了没反应；只说「导出完成」找不到放哪）" \
  "[...document.querySelectorAll('.toast:not([data-leaving])')].some((one) => \
  one.querySelector('.toast-message')?.textContent === $done_text && one.querySelector('.toast-action')?.textContent === '打开文件夹')"

exported=$export_disk/${viewer[1]:t}
page=$exported/${viewer[1]:t}.html
[[ -f $page ]] || { print -r -- "✗ 导出的文件夹里没有 HTML：$(ls -R $export_disk 2>&1)"; exit 1; }
cmp -s $exported/图片/1.webp $viewer[1]/图片/1.webp && cmp -s $exported/图片/2.mp4 $viewer[1]/图片/2.mp4 \
  || { print -r -- "✗ 导出的图片、动图和资料库里的不一样：$(ls -R $exported 2>&1)"; exit 1; }
print -r -- "✓ 导进「下载」（检查版的临时文件夹），名字和资料库里那条的文件夹一样：一个 HTML 加 图片/，原图、动图和资料库里的一个字节不差（防：又压了一遍、拷错了文件）"
[[ $(folder_sums $viewer[1]) == $viewer_before ]] || { print -r -- "✗ 导出以后资料库里这条的文件夹变了"; exit 1; }
print -r -- "✓ 资料库里这条的文件夹导出前后一模一样（防：导出时改了收藏、内容.md 指到导出的地方去了）"

# 后台浏览器直接打开导出的 HTML：不经 himind、不经网页服务
page_url=$(python3 -c "import pathlib, sys; print(pathlib.Path(sys.argv[1]).as_uri())" "$page")
wait $export_warm || true  # 没开成的话，下一句自己会说
export_ab open "$page_url" >/dev/null
shown="(() => { const img = document.querySelector('figure img'), clip = document.querySelector('figure video'); const ok = location.protocol === 'file:' && document.title === '${viewer[1]:t}' && document.querySelector('.who')?.textContent.endsWith('（@e2e_viewer）') === true && getComputedStyle(document.querySelector('article')).maxWidth === '640px' && !!img && img.complete && img.naturalWidth === 600 && img.getAttribute('src') === '图片/1.webp' && clip?.getAttribute('src') === '图片/2.mp4' && clip.loop; return ok || JSON.stringify({ protocol: location.protocol, title: document.title, who: document.querySelector('.who')?.textContent, width: img?.naturalWidth, src: img?.getAttribute('src'), clip: clip?.getAttribute('src') }); })()"
opened=""
for _ in {1..100}; do opened=$(export_ab eval "$shown" 2>&1) && [[ $opened == true ]] && break; sleep 0.1; done
export_ab close >/dev/null 2>&1 &!  # 关它要好几秒，不等
[[ $opened == true ]] || { print -r -- "✗ 后台浏览器直接打开导出的 HTML：$opened"; exit 1; }
print -r -- "✓ 浏览器直接打开导出的 HTML（不要 himind）：标题、作者、样式都在，原图显示出来，动图指着旁边的 图片/2.mp4、自己循环放（防：HTML 指着资料库、himind:// 的地址，离开 himind 就是一堆破图）"
rm -rf -- $exported
