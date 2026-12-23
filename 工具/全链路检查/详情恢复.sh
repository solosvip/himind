# 全链路检查的一段：详情里「从备份恢复」（备份整理第 10 张）。跑检查.sh 拼进来跑（source），接在 备份.sh 后面：密码设好了、备份盘加好了、设置开在「备份」。
# 用它的 ev、check、expect、save、$cell、$rows、$author、$app、$work、$library、$backup_disk、$backup_pw、$media_port。
# 真窗口、真后台、真 restic 走一遍用户会做的：存一条带图的、立即备份；原网站上这张图没了；删了已下载的（同右键「删除已下载的图片」），
# 那一格换成「原图已不可访问」，下面一颗「从备份恢复」；点了，后台从备份盘取回这张，详情当场换成资料库里那张，资料库里的文件一个字节不差。
snapshots() {
  RESTIC_PASSWORD=$backup_pw "$app/Contents/MacOS/restic" --repo $backup_disk/himind备份 --cache-dir $work/restic缓存 snapshots --json 2>/dev/null \
    | python3 -c 'import json, sys; print(len(json.load(sys.stdin)))'
}
cp $work/图/photo.jpg $work/图/找回.jpg
save 9020 e2e_restore "全链路检查：删了以后从备份找回的一条" "http://127.0.0.1:$media_port/找回.jpg" "http://127.0.0.1:$media_port/clip.mp4"
# 只认图：同一条的视频也在下，正在下的临时文件（2.mp4.sb-…）会一闪而过，别把它当成图（2026-12-15 #507 的 CI 碰到过：拷它时它已经改了名）
for _ in {1..100}; do kept=( $library/收藏/X/@e2e_restore/*/图片/*.(jpg|jpeg|png|webp)(N) ); (( ${#kept} == 1 )) && break; sleep 0.1; done
(( ${#kept} == 1 )) || { print -r -- "✗ 要找回的那条，图没下进资料库：$(ls -R $library/收藏/X/@e2e_restore 2>&1 | head -5)"
  exit 1; }
picture=${kept[1]}
cp $picture $work/找回前.jpg
before=$(snapshots)
ev "document.querySelector('.settings [data-row=立即备份] button').click(); true" >/dev/null
for _ in {1..200}; do (( $(snapshots) > before )) && break; sleep 0.1; done
(( $(snapshots) > before )) || { print -r -- "✗ 存了带图的那条再点「立即备份」，备份盘里没多出一份"; exit 1; }
expect "又备份了一回：写已完成（这条的图进了备份）" \
  "document.querySelector('.settings [data-row=立即备份] .set-desc')?.textContent.endsWith(' · 已完成') === true
    && !document.querySelector('.settings [data-row=立即备份] button')?.disabled"
rm $work/图/找回.jpg

ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表：要找回的那条在最上面" "($author)(${rows}[0]) === '@e2e_restore'"
ev "${rows}[0].click(); true" >/dev/null
local_img="(() => { const img = ($cell)(0)?.querySelector('img');
  return !!img && img.complete && img.naturalWidth === 600 && img.src.startsWith('himind://files/item/'); })()"
expect "打开它：图是资料库里那张" "$local_img"
# 删本机那份经本地接口叫后台（和右键「删除已下载的图片」走同一个后台接口）：真窗口里的右键菜单是系统画的，检查点不到；
# 右键里有没有这一项、有没有「从备份恢复」，网页检查 restoreDetail.sh 看过
restore_id=$(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" "select id from items where folder like '收藏/X/@e2e_restore/%'")
code=$(curl -s -o $work/删.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data "{\"ids\": [$restore_id]}" \
  "http://127.0.0.1:$agent_port/v1/media/remove")
[[ $code == 200 ]] || { print -r -- "✗ 删已下载的没删成（$code）：$(cat $work/删.txt)"; exit 1; }
for _ in {1..100}; do [[ -e $picture ]] || break; sleep 0.1; done
[[ ! -e $picture ]] || { print -r -- "✗ 删了已下载的，资料库里那张还在"; exit 1; }
restore_button="($cell)(0)?.querySelector('.picture-lost button')"
expect "删了、原网站也没了：那一格是「原图已不可访问」，下面一颗「从备份恢复」（防：后台的详情没带只在备份里的、外框不转这一份）" \
  "($cell)(0)?.querySelector('.picture-lost [role=img]')?.textContent === '原图已不可访问' && $restore_button?.textContent.trim() === '从备份恢复'"
ev "$restore_button.click(); true" >/dev/null
for _ in {1..300}; do [[ -e $picture ]] && break; sleep 0.1; done
cmp -s $picture $work/找回前.jpg || { print -r -- "✗ 点了「从备份恢复」，资料库里那张没回来，或者和删之前的不一样：$(ls -l $picture 2>&1)"; exit 1; }
print -r -- "✓ 点了「从备份恢复」：后台从备份盘取回这张，和删之前一个字节不差（防：只改了界面、后台没去取，或者取错了一份）"
expect "详情当场换成资料库里那张，替换图和按钮都没了（防：要关掉详情再打开才看得到）" \
  "!($cell)(0)?.querySelector('.picture-lost') && $local_img"
left=$(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" "select count(*) from backup_differences where folder like '收藏/X/@e2e_restore/%'")
[[ $left == 0 ]] || { print -r -- "✗ 找回来了，整理备份里还记着 $left 处不同"; exit 1; }
print -r -- "✓ 找回来以后整理备份里不再记着这一处（防：设置「备份」里还说备份和本机不一样）"
# 后面一段（备份到服务器.sh）从设置「备份」开始：回到那里
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "回到设置" "!!document.querySelector('.sb [data-tab=备份]')"
ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
expect "回到设置「备份」" "document.querySelector('.list-pane .tb-h')?.textContent === '备份'"
