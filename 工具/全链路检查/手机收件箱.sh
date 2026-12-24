# 全链路检查的一段：手机收集和收件箱（第 1 段第 25 张、公众号这条线第 09、17 张、小红书这条线、抖音这条线第 05 张、Reddit这条线第 06 张、YouTube这条线第 07 张、
# 网页这条线第 05 张、GitHub这条线第 05 张）。跑检查.sh 拼进来跑（source），接在转文字后面，
# 用它的 ev、expect、$work、$rows；跑完停在推文列表。
# 检查版不看这台 Mac 的提醒事项，看资料库旁边的一个文件夹（后台的 AgentOptions.phoneFolder），一个小文件当列表里的一条
inbox="$work/手机发来的"
ev "document.querySelector('.sb [data-tab=收集]').click(); true" >/dev/null
expect "到设置的「收集」：iPhone 那一行右边写「设置」" "document.querySelector('.settings [data-row=iPhone] .set-end button')?.textContent === '设置'"
ev "document.querySelector('.settings [data-row=iPhone] .set-end button').click(); true" >/dev/null
expect "点进 iPhone 那一页：「从 iPhone 收」关着" "document.querySelector('.settings [data-row=\"从 iPhone 收\"] [role=switch]')?.getAttribute('aria-checked') === 'false'"
ev "document.querySelector('.settings [data-row=\"从 iPhone 收\"] [role=switch]').click(); true" >/dev/null
expect "打开：后台去看了，写开着（防：外框不转这条路、后台没去看）" "/^已开启/.test(document.querySelector('.settings [data-row=\"从 iPhone 收\"] .set-desc')?.textContent ?? '')"
[[ -d $inbox ]] || { print -r -- "✗ 打开以后没有去看 $inbox"; exit 1; }
print -r -- 'https://x.com/e2e_phone/status/9008?s=46&t=abc' >"$inbox/推文.txt"
print -r -- '看看 https://example.com/not-x' >"$inbox/别的网站.txt"
print -r -- 'https://mp.weixin.qq.com/s/E2eInboxArticle0000001' >"$inbox/公众号.txt"
# 小红书、抖音用长链接：短链接要上网问跳到哪，那一半 Swift 的检查管（XhsInboxTests、DouyinInboxTests，接本机的假服务）
print -r -- '虚构的笔记 https://www.xiaohongshu.com/discovery/item/6a0000000000000000e2e001?xsec_token=CBe2e%2Bfake&xsec_source=app_share&apptime=1' \
  >"$inbox/小红书.txt"
# 抖音：网页里点开的浮层那种地址（前面抖音那一段存的是 …0001，这条是另一条）
print -r -- '虚构的视频 https://www.douyin.com/discover?modal_id=7700000000000000902' >"$inbox/抖音.txt"
# Reddit：短网址 redd.it（编号就在里面，不用上网问），记成帖子页
print -r -- 'https://redd.it/e2e0001' >"$inbox/Reddit.txt"
# YouTube：App 里分享出来的 youtu.be 短网址带 si= 尾巴（编号就在里面，不用上网问），记成视频页
print -r -- '虚构的视频 https://youtu.be/e2eYouTub01?si=FakeShare0001' >"$inbox/YouTube.txt"
# GitHub：himind 自己去收；检查版不上网，停在「无法连接」，等着自己再来
print -r -- 'https://github.com/made-up-author/e2e-lamp?tab=readme-ov-file' >"$inbox/GitHub.txt"
left=()
for _ in {1..100}; do left=("$inbox"/*(N)); (( $#left )) || break; sleep 0.1; done
(( $#left )) && { print -r -- "✗ 手机发来的 10 秒还没收完：${left[*]:t}；$(tail -3 $work/后台.log)"; exit 1; }
print -r -- "✓ X、公众号、小红书、抖音、Reddit、YouTube、GitHub、普通网页的链接，收下以后都从列表里删掉（防：越攒越多）"
expect "设置里写刚收下一条" "/收到一条/.test(document.querySelector('.settings [data-row=\"从 iPhone 收\"] .set-desc')?.textContent ?? '')"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表：免费接口这里上不了网，手机发来的推文拿不全，不进 X 的列表（防：又存成只有链接的半截）" \
  "!!${rows}[0] && ![...${rows}].some((row) => row.textContent.includes('e2e_phone'))"
expect "推文、公众号那篇、小红书那篇、抖音那条、Reddit 那篇、YouTube 那个、GitHub 项目、普通网页都在收件箱里：侧栏齿轮右边写 8（防：列表里删了、界面上又没有）" \
  "document.querySelector('.inbox-count')?.textContent === '8'"
ev "document.querySelector('[data-foot=inbox]').click(); true" >/dev/null
inbox_row="[...document.querySelectorAll('.inbox-row')]"
expect "点开收件箱：推文、公众号文章、小红书笔记、抖音视频、Reddit 帖子、YouTube 视频、网页各一行，都来自 iPhone；推文、小红书的链接去掉了分享带的尾巴，\
抖音、Reddit、YouTube 记成作品页、帖子页、视频页；网页那一行写网站名" \
  "$inbox_row.some((row) => /^@e2e_phone 的推文.*来自 iPhone.*x\.com\/e2e_phone\/status\/9008/.test(row.textContent) && !/\?s=46/.test(row.textContent)) \
  && $inbox_row.some((row) => /公众号文章.*来自 iPhone.*E2eInboxArticle0000001/.test(row.textContent)) \
  && $inbox_row.some((row) => /^小红书笔记.*来自 iPhone.*xiaohongshu\.com\/discovery\/item\/6a0000000000000000e2e001/.test(row.textContent) \
    && !/apptime/.test(row.textContent)) \
  && $inbox_row.some((row) => /^抖音视频.*来自 iPhone.*douyin\.com\/video\/7700000000000000902/.test(row.textContent)) \
  && $inbox_row.some((row) => /^Reddit 帖子.*来自 iPhone.*reddit\.com\/comments\/e2e0001\//.test(row.textContent)) \
  && $inbox_row.some((row) => /^YouTube 视频.*来自 iPhone.*youtube\.com\/watch\?v=e2eYouTub01/.test(row.textContent) && !/si=/.test(row.textContent)) \
  && $inbox_row.some((row) => /^网页 · example\.com.*来自 iPhone.*example\.com\/not-x/.test(row.textContent))"
expect "GitHub 那一行写项目名、连不上几点自动继续，能点「重试」（防：外框不转后台说的走到哪了）" \
  "$inbox_row.some((row) => /^GitHub 项目 · e2e-lamp无法连接 GitHub，.*自动继续.*来自 iPhone/.test(row.textContent) && !/tab=/.test(row.textContent) \
  && [...row.querySelectorAll('button')].some((one) => one.textContent === '重试')) || document.querySelector('.inbox-list')?.textContent"
ev "$inbox_row.find((row) => row.textContent.includes('公众号文章')).querySelector('[aria-label=更多]').click(); true" >/dev/null
expect "「更多」打开了" "document.querySelectorAll('.menu:not([data-leaving]) .menu-item').length === 2"
ev "document.querySelectorAll('.menu:not([data-leaving]) .menu-item')[1].click(); true" >/dev/null
expect "移出收件箱：后台记下了，只剩推文、小红书、抖音、Reddit、YouTube、GitHub、网页那七行（防：外框不转这条路）" \
  "$inbox_row.length === 7 && document.querySelector('.inbox-count')?.textContent === '7' && /已移出收件箱/.test(document.body.textContent)"
ev "document.querySelector('.sb [data-source=x]').click(); true" >/dev/null
expect "回到推文列表" "!!${rows}[0]"
