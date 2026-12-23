# 网页检查：设置「高级」里的「导入旧推文」（browserCheck.sh 拼进来跑，第 1 段第 35 张工单；接在 settingsPage.sh 后面，用它的 $T）。
# 待定第 37 张挪进了藏着的「高级」：「资料库」里平常没有它，正在导时照样写进度。
# 看：没导过时排在「高级」页最上面，说从哪导、旧库不动；点「导入旧推文」叫外框弹面板选旧推文数据库（网页给不了路径），点了取消什么都不做；
# 选的不是旧推文数据库弹提示说为什么；选对了开始导，说几个对话里过了几个、添了几条，有进度条；能暂停、接着导；导完说添了几条、几条本来就有。
# 假后台的导入记在内存里（fakeImport.ts）。每个 ✓ 后面写着它防什么问题。
I="$T.settings().oldTweets"
import_row="$T.row('导入旧推文')"
import_button="$import_row?.querySelector('.set-end button')"
import_label="($import_row?.querySelector('.set-label')?.textContent ?? '')"
import_desc="($import_row?.querySelector('.set-desc')?.textContent ?? '')"
import_tone="$import_row?.querySelector('.set-desc')?.dataset.tone"
import_starts="$T.sent('request').filter((m) => m.path === '/v1/import/tweets/start')"

ab eval "$T.tab('资料库').click()" >/dev/null
expect "「资料库」页里平常没有「导入旧推文」（待定第 37 张：只给少数人用，挪进了「高级」）" "$T.title() === '资料库' && !!$T.group('导出') && !$T.group('导入旧推文')"
ab eval "$T.key('Comma', '≤', { altKey: true })" >/dev/null
expect "按 ⌥⌘, 到「高级」：最上面是「导入旧推文」，说从哪导、旧库不动（ⓘ 里）（防：不知道选哪个文件、怕旧库被改）" \
  "$T.title() === '高级' && $T.\$\$('.settings > .set-group').map((g) => g.dataset.group)[0] === '导入旧推文' && $import_label === '从旧的推文保存服务导入' && \
  $import_desc.includes('twitter.db') && $T.group('导入旧推文').querySelector('.set-info').getAttribute('aria-label').includes('旧数据库仅供读取，不会修改或移动') && \
  $import_button?.textContent === '导入'"
ab eval "$I.pick = null; $import_button.click()" >/dev/null
expect "点了、在面板里点了取消：叫外框选的是旧推文数据库，什么都不导（防：取消了也开始导）" \
  "$T.sent('pick').at(-1)?.what === 'tweet-database' && $import_starts.length === 0 && $I.phase === 'idle' && $import_button.textContent === '导入'"
ab eval "Object.assign($I, { pick: '/Users/me/Documents/笔记.db', reject: '此文件不是旧推文数据库：其中没有存放推文的表（tweets）' }); $import_button.click()" >/dev/null
expect "选的不是旧推文数据库：提示条说为什么，还是没导（防：选错了文件以为在导）" "[...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('此文件不是旧推文数据库')) && $I.phase === 'idle'"
# 停住一步一步放，走到「暂停」时不会已经导完了（2026-12-02 本机挤时撞上过）
ab eval "Object.assign($I, { pick: '/Users/me/Documents/旧推文/twitter.db', reject: null }); $pace.hold('importTweets'); $import_button.click()" >/dev/null
expect "选对了：开始导，说几个对话里过了几个、有进度条，按钮变「暂停」" "$I.phase === 'running' && /^正在导入旧推文：[\\d,]+ \\/ 19,323 个对话$/.test($import_label) && !!$import_row.querySelector('[role=progressbar]') && $import_button.textContent === '暂停'"
import_note="$T.group('导入旧推文').querySelector('.set-info').getAttribute('aria-label')"
check "说明（标题后面的 ⓘ）写着导的时候图片、头像先不下，头像导完慢慢补、图片在哪点着补（防：以为一导就去 X 下几万张图，或者不知道怎么补）" \
  "$import_note.includes('图片和头像暂不下载，仅记录原地址') && $import_note.includes('头像在导入完成后逐步补全') && $import_note.includes('立即下载')"
ab eval "$T.tab('资料库').click()" >/dev/null
expect "正在导时去「资料库」：那里照样写着导到哪了、有进度条（防：挪进「高级」以后看不到在导）" "$T.title() === '资料库' && !!$import_row?.querySelector('[role=progressbar]') && $import_button?.textContent === '暂停'"
ab eval "$T.tab('高级').click()" >/dev/null
expect "回到「高级」" "$T.title() === '高级' && $import_button?.textContent === '暂停'"
check "送去后台的是选的那个文件（防：网页自己编路径）" "JSON.parse($import_starts.at(-1).body).path === '/Users/me/Documents/旧推文/twitter.db'"
ab eval "$pace.step('importTweets')" >/dev/null
expect "导着：添了几条跟着涨，说导的时候照常能用（防：以为导入时不能用）" "$I.done > 0 && /^已添加 [\\d,]+ 条.*；导入期间可正常使用$/.test($import_desc)"
ab eval "$import_button.click()" >/dev/null
expect "点「暂停」：说暂停了、怎么接着，按钮变「接着导」（防：暂停了以为卡住了）" "$I.paused === true && $import_desc === '已暂停。点「继续导入」从暂停处继续' && $import_button.textContent === '继续导入'"
stopped=$(ab eval "$I.done")
ab eval "$pace.release('importTweets')" >/dev/null
sleep 1
check "暂停着：不往下导" "$I.done === $stopped"
ab eval "$pace.hold('importTweets'); $pace.step('importTweets'); $import_button.click()" >/dev/null
expect "点「接着导」：接着往下" "$I.paused === false && $I.done > $stopped && $import_button.textContent === '暂停'"
ab eval "$pace.release('importTweets')" >/dev/null
expect "导完了：说添了几条、几条本来就有，标绿，按钮回到「导入旧推文」，进度条收起" \
  "$I.phase === 'done' && $import_label === '旧推文导入完成' && /^已添加 [\\d,]+ 条，[\\d,]+ 条已在 himind 中，未作改动。旧服务之后保存的内容可再次导入，仅添加新增部分$/.test($import_desc) && \
  $import_tone === 'success' && $import_button.textContent === '导入' && !$import_row.querySelector('[role=progressbar]')"
ab eval "$T.tab('资料库').click()" >/dev/null
expect "导完以后「资料库」里又没有这一组了（只在正在导时出来）" "$T.title() === '资料库' && !$T.group('导入旧推文')"
no_page_errors "导入旧推文"
