# 全链路检查的一段：公众号原版里「从备份恢复」（待定第 154 张）。跑检查.sh 拼进来跑（source），接在 公众号带图.sh、备份准备.sh 后面：
# 设置开在「备份」、备份盘加好了。用跑检查.sh 的 ev、check、expect、$app、$work、$library、$agent_port、$media_port，备份准备.sh 的 $backup_disk、$backup_pw，
# 公众号带图.sh 的 $article_id、$picture。
# 真窗口、真后台、真 restic 走一遍：存一篇正文里带图的公众号、下好图、立即备份；本机那张图不知怎么没了（不是在 himind 里删的），
# 再备份一回，后台比出来这张只剩备份里有；这时才头一回打开这一篇（和真的一样，没看过的不会在框里留着），原版里那张打不开，
# 框里那一段让它照原图的比例占位，窗口盖上「本机文件已丢失」和「从备份恢复」；点了，后台从备份盘取回，资料库里那张一个字节不差，
# 框里那张重新要（苹果的内核对要过、没要到的地址会不会再要一回，只有真窗口看得出）、载入了替换图才没——
# 框是另一个来源，窗口看不到框里面，替换图没了就是图真的回来了；整篇一样高（不跳）。最后列表回到 X、回到设置「备份」，后面几段照旧。
# 只在真窗口里走：没要到的图，苹果的内核照样按样式给它整栏宽，Chrome 只画一小点，占位就改按原图的宽占，图回来整篇高 43
# （2026-12-23 在 Linux 上量的：占 600，回来 664）。himind 的窗口用的是苹果的内核，用户碰不到。
# 备份准备.sh 那一回带着这张图；再备份一回之前本机这张没了（不是在 himind 里删的），比出来只剩备份里有
rm $picture
backup_now "本机那张没了再备份一回"
missing="select count(*) from backup_differences where kind = 'missing' and folder = (select folder from items where id = $article_id)"
(( $(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" $missing) > 0 )) || { print -r -- "✗ 本机那张没了，备份完后台没比出来只剩备份里有"; exit 1; }

ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表" "!!document.querySelector('.sb-nav [data-source=wechat]')"
ev "document.querySelector('.sb-nav [data-source=wechat]').click(); true" >/dev/null
frame="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) iframe.original-page')"
tile="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .original-lost-image')"
expect "点「公众号」：自动打开新存的这一篇（检查自己的准备）" \
  "document.querySelector('[data-row=article][data-selected]')?.dataset.itemId === '$article_id' && !!$frame?.hasAttribute('data-sized')"
expect "原版里那张打不开：盖上「本机文件已丢失」，下面一颗「从备份恢复」（防：真窗口里框说的那张在哪收不到、后台没带只在备份里的，露个破图）" \
  "$tile?.querySelector('.picture-lost [role=img]')?.textContent === '本机文件已丢失'
    && $tile?.querySelector('.picture-lost button')?.textContent.trim() === '从备份恢复'"
check "替换图照原图的比例占着正文那一栏的宽（600×400）（防：占成一条线，取回来时下面的字整块跳）" \
  "(() => { const r = $tile.getBoundingClientRect(); return r.width > 300 && Math.abs(r.height - r.width * 2 / 3) <= 1; })()"
ev "window.__wxTall = $frame.getBoundingClientRect().height; window.__wxHeld = $tile.getBoundingClientRect().width; true" >/dev/null
ev "$tile.querySelector('.picture-lost button').click(); true" >/dev/null
for _ in {1..300}; do [[ -e $picture ]] && break; sleep 0.1; done
cmp -s $picture $work/公众号找回前 || { print -r -- "✗ 点了「从备份恢复」，资料库里那张没回来，或者和丢之前的不一样：$(ls -l $picture 2>&1)"; exit 1; }
print -r -- "✓ 点了「从备份恢复」：后台从备份盘取回这张，和丢之前一个字节不差（防：只改了界面、后台没去取，或者取错了一份）"
expect "框里那张重新要到、载入了，替换图才没（防：苹果的内核记着这个地址要不到，不再要，替换图一直盖着、要关掉再打开才看得到）" "!$tile"
taller() { ev "Math.round(($frame.getBoundingClientRect().height - window.__wxTall) * 10) / 10"; }
wechat_jumped=$(taller)
[[ $wechat_jumped == (0|1|-1|0.<->|-0.<->) ]] || {
  sleep 1
  print -r -- "· 占位时图宽 $(ev "window.__wxHeld")，框宽 $(ev "$frame.getBoundingClientRect().width")"
  print -r -- "✗ 取回来以后整篇高了 $wechat_jumped（过 1 秒再量是 $(taller)）：要一样高（防：占位和图不一样大，下面的字整块跳）"; exit 1
}
print -r -- "✓ 取回来以后整篇一样高（防：占位和图不一样大，下面的字整块跳）"
rm $work/图/公众号图.jpg $work/公众号找回前
# 列表回到 X：后面几段回到列表时照 X 的看
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "回到设置" "!!document.querySelector('.sb [data-tab=备份]')"
ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
expect "回到设置「备份」" "document.querySelector('.list-pane .tb-h')?.textContent === '备份'"
