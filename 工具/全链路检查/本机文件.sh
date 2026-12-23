# 全链路检查的一段：拖进来的文件（电脑上的文件第 01 张）。跑检查.sh 拼进来跑（source），接在最后（还原.sh 后面）：窗口开着、停在列表。
# 真的拖要动鼠标，不占用户的键鼠：用检查口的「himind:add-files:」当作松手拖进了这几个文件，往后全是正式的那条路——
# 外框问后台收什么、拷进资料库的暂存处、后台核对挪进「收藏/视频/」、网页跳过去打开、能放。
local_from=$work/拖进来的
mkdir -p $local_from
cp $work/图/clip.mp4 "$local_from/全链路小视频.mp4"
print -n -- '不是真的压缩包' > $local_from/素材包.zip
local_sum=$(shasum -a 256 "$local_from/全链路小视频.mp4")
local_add="himind:add-files:[\"$local_from/全链路小视频.mp4\",\"$local_from/素材包.zip\"]"
local_toasts="[...document.querySelectorAll('.toast')].map((one) => one.textContent).join(' // ')"
local_cards="document.querySelectorAll('.list-pane .video-card').length"

ev "$local_add" >/dev/null || { print -r -- "✗ 检查口没收下拖进来的文件"; exit 1; }
local_title="document.querySelector('.vd-title')?.textContent === '全链路小视频'"
local_said="($local_toasts).includes('已添加「全链路小视频.mp4」') && ($local_toasts).includes('「素材包.zip」无法添加：仅支持视频、图片、PDF、MD、Word 和 TXT')"
expect "拖进一个视频和一个压缩包：视频收进「视频」、跳过去打开它，说已添加；压缩包说收不了、现在只收什么（防：外框接不到文件、拷了后台不收、收完窗口没动静）" \
  "$local_title && $local_said"
local_meta="/^MP4 · \\d+ KB$/.test(document.querySelector('.list-pane .card-who')?.textContent ?? '')"
local_length="document.querySelector('.list-pane .card-dur')?.textContent === '0:02'"
expect "列表里这一张写着类型、大小、时长" "$local_cards === 1 && $local_meta && $local_length"
local_cover="document.querySelector('.list-pane .video-card .card-img img')?.naturalWidth === 64"
expect "卡片上有封面（防：后台没现做出来、窗口取不到，一直是空底）" "$local_cover"
local_video="document.querySelector('.vd-player video')"
expect "详情里这个视频放得出来（防：本机的地址外框不转、按段要读不回）" \
  "$local_video?.duration > 1.5 && $local_video?.videoWidth === 64"
expect "这个视频能点「转写」（防：本机视频没接上转文字，详情里没有这一块）" "document.querySelector('.video-detail .vt-cap')?.textContent === '转写'"
local_shot() {
  local id
  id=$(swift $here/窗口编号.swift $shell_pid 2>/dev/null || true)
  sleep 0.6
  [[ -n $id ]] && screencapture -x -o -l $id $shots/本机文件-$1.png 2>/dev/null && print -r -- "· 拍照：$shots/本机文件-$1.png" || print -r -- "· 本机文件-$1 没拍成照，跳过"
}
local_shot 视频

local_kept=( $library/收藏/视频/*全链路小视频(N/) )
(( ${#local_kept} == 1 )) && cmp -s "${local_kept[1]}/全链路小视频.mp4" "$local_from/全链路小视频.mp4" && [[ -f ${local_kept[1]}/内容.md ]] \
  || { print -r -- "✗ 资料库里没有原样的那一份和 内容.md：$(ls -R $library/收藏/视频 2>&1)"; exit 1; }
[[ $(shasum -a 256 "$local_from/全链路小视频.mp4") == $local_sum ]] || { print -r -- "✗ 原来那个文件被改了"; exit 1; }
local_left=( $library/缓存/添加中/*(ND) )
(( ${#local_left} == 0 )) || { print -r -- "✗ 暂存处还留着东西：$local_left"; exit 1; }
print -r -- "✓ 资料库里是原样的一份、旁边有 内容.md，原来那个没动，暂存处清空了"

ev "$local_add" >/dev/null
expect "同一个文件再拖一回：说此前已添加，不存第二份" "($local_toasts).includes('「全链路小视频.mp4」此前已添加') && $local_cards === 1"

# PDF、MD 拖进「文件」（电脑上的文件第 03 张）：三百页的 PDF 交给系统的预览直接显示；MD 排成阅读页，旁边没拷进来的图写成占位
local_pdf_file=$local_from/全链路三百页.pdf
python3 - "$local_pdf_file" <<'PY'
import sys
objs = ['<< /Type /Catalog /Pages 2 0 R >>', None, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>']
kids = []
for n in range(1, 301):
    text = 'BT /F1 32 Tf 72 720 Td (Synthetic page %d of 300) Tj ET' % n
    objs.append('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 3 0 R >> >> /Contents %d 0 R >>' % (len(objs) + 2))
    kids.append(len(objs))
    objs.append('<< /Length %d >>\nstream\n%s\nendstream' % (len(text), text))
objs[1] = '<< /Type /Pages /Count 300 /Kids [%s] >>' % ' '.join('%d 0 R' % k for k in kids)
out, at = b'%PDF-1.4\n', []
for i, body in enumerate(objs, 1):
    at.append(len(out))
    out += ('%d 0 obj\n%s\nendobj\n' % (i, body)).encode('ascii')
table = len(out)
out += ('xref\n0 %d\n0000000000 65535 f \n' % (len(objs) + 1)).encode() + b''.join(b'%010d 00000 n \n' % a for a in at)
out += ('trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n' % (len(objs) + 1, table)).encode()
open(sys.argv[1], 'wb').write(out)
PY
print -r -- $'# 全链路笔记\n\n按意思搜得到的一句话。\n\n![](配图/没有这张.png)' > $local_from/全链路笔记.md

ev "himind:add-files:[\"$local_pdf_file\",\"$local_from/全链路笔记.md\"]" >/dev/null || { print -r -- "✗ 检查口没收下拖进来的文件"; exit 1; }
local_pdf_open="document.querySelector('.file-title')?.textContent === '全链路三百页' && !!document.querySelector('iframe.pdf-frame')"
expect "拖进一个 PDF 和一个 MD：收进「文件」、跳过去打开 PDF，交给系统的 PDF 预览显示" "$local_pdf_open && ($local_toasts).includes('已添加 2 个文件')"
local_rows="[...document.querySelectorAll('.list-pane [data-row=file]')]"
local_pdf_row="$local_rows.some((one) => one.textContent.includes('全链路三百页.pdf') && one.textContent.includes('300 页'))"
local_md_row="$local_rows.some((one) => one.textContent.includes('全链路笔记.md') && one.textContent.includes('按意思搜得到的一句话。'))"
expect "列表里 PDF 写着 300 页，MD 带正文第一句（防：后台的页数、摘要没传到窗口）" "$local_pdf_row && $local_md_row"
# 系统的预览在另一个来源的框里，网页里看不进去：留一张照给人看
local_shot PDF
local_pdf_kept=( $library/收藏/文件/*全链路三百页(N/) )
(( ${#local_pdf_kept} == 1 )) && cmp -s "${local_pdf_kept[1]}/全链路三百页.pdf" "$local_pdf_file" && grep -q '^## 第 300 页$' "${local_pdf_kept[1]}/内容.md" \
  || { print -r -- "✗ 资料库里没有原样的 PDF，或者 内容.md 里没按页分开：$(ls -R $library/收藏/文件 2>&1)"; exit 1; }
print -r -- "✓ 资料库里是原样的 PDF，内容.md 一页一节"

ev "$local_rows.find((one) => one.textContent.includes('全链路笔记.md')).click()" >/dev/null
local_md="document.querySelector('.file-title')?.textContent === '全链路笔记' && document.querySelector('.md-img-gone')?.textContent.includes('未找到图片')"
expect "点开 MD：排成阅读页，旁边那张没拷进来的图写成「未找到图片」" "$local_md"
local_shot MD

# —— 拖进来的图片（第 02 张）：一张 JPG、一张苹果的 HEIC
cp $work/图/photo.jpg "$local_from/全链路照片.jpg"
sips -s format heic $work/图/photo.jpg --out "$local_from/全链路苹果照片.heic" >/dev/null || { print -r -- "✗ 检查用的 HEIC 没编出来"; exit 1; }
local_heic_sum=$(shasum -a 256 "$local_from/全链路苹果照片.heic")
ev "himind:add-files:[\"$local_from/全链路照片.jpg\",\"$local_from/全链路苹果照片.heic\"]" >/dev/null || { print -r -- "✗ 检查口没收下拖进来的图片"; exit 1; }
local_wall="[...document.querySelectorAll('.list-pane .photo-card img')].filter((one) => one.naturalWidth > 0).length"
expect "拖进一张 JPG、一张 HEIC：收进「图片」、跳过去，图墙两张小图都出得来（防：小图没人现做、墙上一片空）" \
  "document.querySelector('.list-pane .tb-h')?.textContent === '全部图片' && $local_wall === 2"
ev "document.querySelector('.list-pane .photo-card-img[data-tip=\"全链路苹果照片\"]').click()" >/dev/null
local_note="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .note-detail')"
local_named="$local_note?.querySelector('.note-title')?.textContent === '全链路苹果照片' && !$local_note.querySelector('.note-author')"
local_big="[...$local_note.querySelectorAll('img')].some((one) => one.naturalWidth === 600)"
expect "点开 HEIC 那张：详情画的是原件（窗口画得出 HEIC），没有作者那一行" "$local_named && $local_big"
local_shot 图片
local_kept=( $library/收藏/图片/*全链路苹果照片(N/) )
(( ${#local_kept} == 1 )) && [[ $(shasum -a 256 "${local_kept[1]}/全链路苹果照片.heic") == ${local_heic_sum%% *}* ]] \
  || { print -r -- "✗ 资料库里的 HEIC 不是原样的那一份：$(ls -R $library/收藏/图片 2>&1)"; exit 1; }
local_small=( $library/缓存/缩略图/*/1.webp(N) )
(( ${#local_small} >= 2 )) || { print -r -- "✗ 小图没存进缓存"; exit 1; }
print -r -- "✓ 资料库里的图是原样的一份，小图另存在缓存里"

# 苹果系统放不了的格式（这里拿一段不是视频的字节冒充 .avi）：照收，详情写明、给「用默认程序打开」。不点它：真点了会在这台电脑上开别的程序
print -n -- '不是真的视频' > $local_from/老录像.avi
ev "himind:add-files:[\"$local_from/老录像.avi\"]" >/dev/null || { print -r -- "✗ 检查口没收下第二个文件"; exit 1; }
local_cannot="document.querySelector('.video-detail .vd-lost')?.textContent ?? ''"
expect "放不了的格式照收进来：播放区写「系统不支持播放此格式」、下面「用默认程序打开」（防：当坏文件拒收，或者点开一片空白）" \
  "document.querySelector('.vd-title')?.textContent === '老录像' && ($local_cannot).includes('系统不支持播放此格式') && ($local_cannot).includes('用默认程序打开')"

# —— 拖进来的文件归备份整理管（第 05 张）：备份一回；资料库里那份 PDF 原件在访达里删掉，再备份一回比出来；
# 设置「备份」的「整理备份」里列出这一个，开始整理以后原样回来。备份盘、密码是前面几段设好的（还原.sh 换了资料库，跟着拿回来了）
# 忙着的按钮不标 disabled（焦点要留在上面），照公众号恢复.sh 看 aria-busy 和字；newest（备份盘里最新那一份的时间）也是那一段的。
# 不数有几份：清旧版本时同一个钟头里只留最新一份，备份完份数可能不变
local_ready="(() => { const b = document.querySelector('.settings [data-row=立即备份] button');
  return !!b && !b.disabled && b.getAttribute('aria-busy') !== 'true' && b.textContent.trim() === '立即备份'; })()"
local_backup() {
  local before
  # 第二回来时已经在设置里，左下角那颗按钮不在
  ev "document.querySelector('[data-foot=settings]')?.click(); true" >/dev/null
  expect "回到设置" "!!document.querySelector('.sb [data-tab=备份]')"
  ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
  expect "「立即备份」能点" "$local_ready"
  before=$(newest)
  ev "document.querySelector('.settings [data-row=立即备份] button').click(); true" >/dev/null
  for _ in {1..200}; do [[ $(newest) > $before ]] && break; sleep 0.1; done
  [[ $(newest) > $before ]] || { print -r -- "✗ 点了「立即备份」，备份盘里没出新的一份（最新的还是 $before）"; exit 1; }
  # 三个备份位置一个个来：备份盘里出了新的一份，别的位置还在传
  expect "这一轮备份做完了" "$local_ready"
}
local_row="document.querySelector('.settings [data-row=整理备份]')"
local_sheet="document.querySelector('.sheet[aria-label=\"整理备份\"]:not([data-leaving])')"
local_in_sheet="(label) => [...$local_sheet.querySelectorAll('button')].find((one) => one.textContent.trim().startsWith(label))"
local_backup
expect "拖进来的几个文件备份进去了" "$local_ready"
local_lost="${local_pdf_kept[1]}/全链路三百页.pdf"
rm "$local_lost"
local_backup
expect "原件在访达里删了、再备份一回：整理备份那一行写本机异常（防：拖进来的文件丢了不说）" \
  "/本机异常 \\d+ 条/.test($local_row?.querySelector('.set-desc')?.textContent ?? '')"
ev "$local_row.querySelector('button').click(); true" >/dev/null
expect "点「整理备份」：弹出窗口" "!!$local_sheet"
ev "($local_in_sheet)('本机异常').click(); true" >/dev/null
local_listed="[...$local_sheet.querySelectorAll('.tidy-row')].find((one) => one.textContent.includes('全链路三百页'))"
expect "本机异常里列着这一个，写着是 1 个文件" "!!($local_listed) && ($local_listed).textContent.includes('文件 1 个')"
ev "($local_in_sheet)('下一步').click(); true" >/dev/null
expect "下一步：到确认" "!!($local_in_sheet)('开始整理')"
ev "($local_in_sheet)('开始整理').click(); true" >/dev/null
for _ in {1..300}; do [[ -f $local_lost ]] && break; sleep 0.1; done
cmp -s "$local_lost" "$local_pdf_file" || { print -r -- "✗ 开始整理以后原件没回来，或者和原来的不一样：$(ls -l "$local_lost" 2>&1)"; exit 1; }
print -r -- "✓ 从备份恢复：拖进来的 PDF 原样回来了"
