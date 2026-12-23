# 全链路检查的一段（第 20 张工单）：点详情里的图放大来看，导出图片选 PNG、WebP，存进外框给的临时文件夹（--save-to，绝不放进用户的「下载」）：
# PNG 真的是 PNG、尺寸和资料库里那张原图一样，WebP 和资料库里那张一个字节不差。看大图留着不关，导出.sh 接着看它关上。
# 跑检查.sh 拼进来跑（source），用它的 save、ev、expect、$cell、$rows、$author、$library、$work、$media_port。
save 9006 e2e_viewer "全链路检查：看大图" "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/clip.mp4"
expect "带图的一条又存进来了" "($author)(${rows}[0]) === '@e2e_viewer'"
ev "${rows}[0].click(); true" >/dev/null
expect "打开它：详情里的原图画出来了，盖着一颗「看大图」" \
  "(() => { const img = ($cell)(0)?.querySelector('img'); return !!img && img.complete && img.naturalWidth === 600
    && !!($cell)(0).querySelector('.tw-media-zoom'); })()"
ev "($cell)(0).querySelector('.tw-media-zoom').click(); true" >/dev/null
expect "点图：看大图开了，放大的是资料库里那张原图（防：真窗口里点了没反应，或者放大的是缩略图）" \
  "(() => { const img = document.querySelector('.qv:not([data-leaving]) .qv-img'); return !!img && img.complete && img.naturalWidth === 600
    && img.src.startsWith('himind://files/item/'); })()"
original=( $library/收藏/X/@e2e_viewer/*/图片/1.webp(N) )
(( ${#original} == 1 )) || { print -r -- "✗ 资料库里找不到看大图那条的原图（$library/收藏/X/@e2e_viewer/*/图片/1.webp）"; exit 1; }
size_of() { sips -g pixelWidth -g pixelHeight "$1" 2>/dev/null | awk '/pixel(Width|Height)/ { printf "%s ", $2 }'; }
want_size=$(size_of $original[1])
# 在看大图里点「导出图片」，选 label 那一项，等外框存出 file
save_as() {
  local label=$1 file=$2
  ev "document.querySelector('.qv [data-act=export]').click(); true" >/dev/null
  expect "点「导出图片」：菜单里有 WebP、PNG" "document.querySelectorAll('.menu:not([data-leaving]) .menu-item').length === 2"
  ev "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')]
    .find((one) => one.querySelector('.menu-name')?.textContent === '$label').click(); true" >/dev/null
  for _ in {1..50}; do [[ -f $file ]] && break; sleep 0.1; done
  [[ -f $file ]] || { print -r -- "✗ 存 ${label}：$work/存的图 里没有「${file:t}」：$(ls $work/存的图 2>&1)"; exit 1; }
}
png="$work/存的图/@e2e_viewer 2026-10-22 1.png"
save_as PNG $png
[[ $(head -c 8 $png | xxd -p) == 89504e470d0a1a0a ]] || { print -r -- "✗ 存成的 PNG 不是 PNG"; exit 1; }
[[ $(size_of $png) == $want_size ]] || { print -r -- "✗ 存成的 PNG 是 $(size_of $png)，资料库里的原图是 $want_size"; exit 1; }
print -r -- "✓ 选 PNG：存进外框给的文件夹，名字是「@账号 发布日期 第几张」（这条有图有动图，动图也进看大图那一组），真的是 PNG，尺寸和资料库里的原图一样（防：存成缩略图、存成改了扩展名的 WebP 别的软件打不开）"
expect "提示条：已导出到「下载」和导成的名字" "[...document.querySelectorAll('.toast-message')].some((one) => one.textContent === '已导出到「下载」：@e2e_viewer 2026-10-22 1.png')"
webp="$work/存的图/@e2e_viewer 2026-10-22 1.webp"
save_as WebP $webp
cmp -s $webp $original[1] || { print -r -- "✗ 存成的 WebP 和资料库里的原图不一样"; exit 1; }
print -r -- "✓ 选 WebP：和资料库里那张原图一个字节不差（防：又压了一遍变糊）"
ev "window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true })); true" >/dev/null
