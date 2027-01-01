# 网页检查：截图对比——和 main 上的正式版自己比（docs/adr/0010，第 1 段第 08 张工单）。browserCheck.sh 最后拼进来跑。
# 同一份编造数据（新原型/）、同样的窗口大小：把 main 上现在的网页现场打包，和这次的各画一遍，一页一页比，列出这次改了哪几页的样子。
# PR 描述里写一行「截图要变的页面：窗口-废纸篓、设计规范页」（这次不改样子就写「截图要变的页面：无」），页面名照下面 shot_scenes 的第一栏；
# 括号里的是说明、不算页面名（怎么读那一行在 工具/截图要变的页面.py）。
# 查 PR 时（检查配置把 PR 描述放进 HIMIND_PR_BODY）样子变了、却没写进这一行的页面算 ✗；别的时候只报出来、不拦。
# 截图不存、不进仓库：变了的那几页，两边的截图和标出不同的图放在 /tmp/himind-shots/<仓库文件夹名>/<页面>/ 里看，每次跑先清掉
# （按仓库文件夹分开：几个 worktree 同时跑检查时不互相清掉）。
# 几个浏览器同时画（HIMIND_SHOTS_LANES，默认 3），一页的两边总在同一个浏览器里挨着画。分到几台机器上：HIMIND_SHOTS_PART=2/3 只比三份里的第二份。
# 和哪一版比：HIMIND_BASE，默认 origin/main（本机比之前先 git fetch；CI 里检查配置先取一份 main）。网页和它一样、或者打包出来和它逐字节一样，就不比。
# 主线那一边拍过的可以存着（HIMIND_SHOTS_KEPT=放哪个文件夹，CI 里存进缓存）：同一版主线不用每个 PR 重拍，省一半时间。存着的只用来说「没变」，
# 和它不一样时当场再拍一回主线的，那一回说变了才算变了：隔了一天、换了台机器画得不一样，都不会报错。
# HIMIND_SHOTS_ONLY_KEEP=1 只拍主线的存起来，不比（合并以后在 main 上跑）。
# 主线那一边存着的截图照这个文件认（shotsKey.sh）：这里动一个字就全部重拍。怎么比、怎么报在 lib/shotCompare.zsh，改那边不用重拍。

shots=/tmp/himind-shots/${repo:t}
rm -rf -- $shots
# 时间花在哪：做完一步记一笔，最后照名字合起来印一行（几个浏览器同时画，合计比真过去的时间长）
zmodload zsh/datetime
mkdir -p $work/截图/花在哪
shot_at=$EPOCHREALTIME
spent_on() { print -r -- "$1 $(( EPOCHREALTIME - shot_at ))" >>$work/截图/花在哪/${shot_session:-备}; shot_at=$EPOCHREALTIME; }
base=${HIMIND_BASE:-origin/main}
git -C $repo rev-parse -q --verify "$base^{commit}" >/dev/null || { print -r -- "✗ 截图对比：找不到要比的那一版 $base（本机先 git fetch；CI 里看检查配置有没有先取 main）"; return 1; }

only_keep=${HIMIND_SHOTS_ONLY_KEEP-} kept=""
[[ -z ${HIMIND_SHOTS_KEPT-} ]] || kept=$HIMIND_SHOTS_KEPT/$(zsh $here/shotsKey.sh $base)
[[ -z $only_keep || -n $kept ]] || { print -r -- "✗ 截图对比：只拍主线的存起来，要用 HIMIND_SHOTS_KEPT 说放哪"; return 1; }

if [[ -z $only_keep ]] && git -C $repo diff --quiet $base -- web && [[ -z $(git -C $repo ls-files --others --exclude-standard -- web) ]]; then
  print -r -- "✓ 截图对比：网页和 $base 一样，样子不会变，不用比"
  return 0
fi

# —— 把 main 上的网页现场打包：依赖没变就借这边装好的，变了才另装一份
main_web=$work/main/web
mkdir -p $work/main
git -C $repo archive $base web | tar -x -C $work/main
if cmp -s $main_web/package-lock.json $web/package-lock.json; then
  ln -sfn $web/node_modules $main_web/node_modules
else
  # 不来数据的 20 秒就重试（npm 自己要等 5 分钟）
  (cd $main_web && npm ci --silent --no-audit --no-fund --fetch-timeout=20000 --fetch-retries=3)
fi
(cd $main_web && node_modules/.bin/vite build --logLevel error)
# 打包出来和 main 一模一样（只改了网页的检查、小测试、注释这类不进网页的）：两边画出来必定一样，不用一页一页搭（省两分多钟）。
# 打包是确定的：同一份代码在不同文件夹、不同时候打出来逐字节一样（2026-12-02 试过）；两边用的编造数据、各页的做法本来就是同一份
if [[ -z $only_keep ]] && diff -rq $web/dist $main_web/dist >/dev/null 2>&1; then
  print -r -- "✓ 截图对比：这次打包出来的网页和 $base 的逐字节一样，样子不会变，不用比"
  return 0
fi
spent_on 打包主线
mkdir -p $site/main
# 第一回没过又从头跑的，这几个链接上一回已经建过：换掉，不当成错
ln -sfn $main_web/dist $site/main/web
ln -sfn $repo/新原型 $site/main/新原型
# 公众号的假原版也是两边同一份（main 那一边原来没摆，公众号那一页在 main 上搭不起来，凡是网页有改动都报它变了）；
# 假原版里框里那一段写的是相对地址，两边各用各的 page-frame.js
ln -sfn $web/checks/pages $site/main/pages

# —— 比哪几页：名字｜窗口宽x高｜打开哪一页｜先等到什么样｜然后做什么｜再等到什么样
# 「然后做什么」用 ;; 隔开一步一步做：写成 mouse x,y 的是把鼠标挪到那里，别的是页面里跑的一句。
# 两边用同一套做法，main 上搭不起来的算这页变了。
win_ready='window.__fakeShell?.loaded === true && !!document.querySelector(".item-row, .empty-state")'
open_row='document.querySelectorAll(".item-row")[1].click()'
has_detail='!!document.querySelector(".tweet-detail")'
# 废纸篓：main 上那份空着（写着「废纸篓为空」），有东西时等最上面的说明和自动打开的第一条都画好（分隔字段的是 |，这里不能写 ||）
trash_ready='!!document.querySelector(".list-pane .empty-state, .list-pane .trash-note") && !!document.querySelector(".list-pane .empty-state, .tweet-detail")'
# 设置（第 21 张工单）：点侧栏底部的齿轮，再点侧栏里的那一页（分组照界面整理第 07 张）
open_settings='document.querySelector("[data-foot=settings]").click()'
open_collect='document.querySelector("[data-tab=收集]").click()'
# 「收集」里点进 iPhone 那一页：二维码打开接收以后才有（第 1 段第 25 张）
open_phone="$open_settings;;$open_collect;;document.querySelector('.settings [data-row=iPhone] .set-end button').click()"
open_phone+=";;document.querySelector('.settings [data-row=\"从 iPhone 收\"] [role=switch]').click()"
phone_shown="!!document.querySelector('.settings .set-qr-code')?.complete && !!document.querySelector('.settings [data-group=快捷指令] .set-desc')"
# 「收集」里点进 GitHub 星标那一页：正停着等的时候，几行都在（GitHub这条线第 07 张）。不给几点接着：写出来每回不一样
open_stars="Object.assign(window.__fakeShell.stars, { stage: 'following', on: true, user: 'made-up-reader', left: 118, skipped: 5, paused: 'GitHub 限制了访问频率' })"
open_stars+=";;$open_settings;;$open_collect;;document.querySelector('.settings [data-row=\"GitHub 星标\"] .set-end button').click()"
stars_shown="!!document.querySelector('.settings [data-row=密钥] input') && !!document.querySelector('.settings [data-row=其余] button')"
# 设置「模型」打开就快找一遍本机 AI 工具（假外框要 1.6 秒）：等假外框真找过一遍、找完，页面也不在转了再截，
# 免得一边截到「正在查找」、一边截到还没开始找或已经找完，报成样子变了。
# 条件里不能有竖线（这一页的几段用竖线隔开）。最下面「本地模型」那两行也要画出来
models_ready='!!document.querySelector(".settings [data-model] .set-label") && !!document.querySelector(".settings [data-model=asr]")'
models_ready+=' && window.__fakeShell.ai.asked.some((one) => one.path === "/v1/ai/local/find")'
models_ready+=' && !window.__fakeShell.ai.local.searching && !document.querySelector(".settings [aria-busy]")'
# 设置「AI 功能」：功能分配、收藏原因、视频转写、处理进度四样都读到了
features_ready='!!document.querySelector(".settings [data-row=翻译] .select") && !!document.querySelector(".settings [data-group=收藏原因] .set-row")'
features_ready+=' && !!document.querySelector(".settings [data-row=什么时候转] .select") && !document.querySelector(".settings [data-row=图片自动归类] :disabled")'
features_ready+=' && !!document.querySelector(".settings [data-group=处理进度] .set-label, .settings .q-card")'
# 设置「备份」里「添加备份位置」弹出的菜单：点写着 text 的那一种（第 28 张工单）
remote_menu='((text) => [...document.querySelectorAll(".menu:not([data-leaving]) [role=menuitem]")].find((m) => m.textContent.includes(text)).click())'
# 设置「备份」有一个地方、四份历史版本（第 29 张工单）：时间都写死在往年，两边拍的时候差一分钟也一样
backup_versions='Object.assign(window.__fakeShell.backup, { password: true, destinations: [{ id: "d1", kind: "folder", name: "T7", location: "/Volumes/T7/himind备份", reachable: true }], versions: { d1: [[16, 3, 12, 3456, 1288490188], [15, 3, 10, 3450, 1286000000], [11, 3, 11, 3402, 1250000000], [1, 3, 9, 3300, 1200000000]].map(([day, hour, minute, files, bytes], i) => ({ id: "v" + i, time: new Date(2025, 9, day, hour, minute).toISOString(), files, bytes })) } })'
# 从备份还原（第 30 张工单）：像刚换了新 Mac（空的资料库、还没设密码），找到的那一份时间写死在往年；还原中那张停在 1,234 / 3,456 条不往下走
backup_restore='Object.assign(window.__fakeShell.backup, { password: false, destinations: [], pick: "/Volumes/T7" }); Object.assign(window.__fakeShell.backup.restore, { blocked: null, checked: { ok: true, time: new Date(2025, 9, 16, 3, 12).toISOString(), files: 3456, bytes: 1288490188 } })'
restore_fill='(() => { const box = document.querySelector(".sheet [data-field=backup_password] input"); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(box, "correct horse battery"); box.dispatchEvent(new Event("input", { bubbles: true })); })()'
restore_files='(() => {
  const { backup, pace } = window.__fakeShell;
  const t7 = { id: "d1", kind: "folder", name: "T7", location: "/Volumes/T7/himind备份", reachable: true };
  Object.assign(backup, { password: true, destinations: [t7] });
  Object.assign(backup.restore, {
    phase: "files", blocked: null, done: 1234, total: 3456, snapshot_time: new Date(2025, 9, 16, 3, 12).toISOString(),
  });
  pace.hold("restoreLibrary");
})()'
open_library='document.querySelector("[data-tab=\"资料库\"]").click()'
library_ready='!!document.querySelector(".settings .set-store-legend")'
# 「收集」：四行入口、总表、「下载状态」里补下载那一行、图片清晰度都读到了
collect_ready='!!document.querySelector(".settings [data-row=浏览器插件][data-state=on]") && !!document.querySelector(".settings [data-source=x]")'
collect_ready+=' && !!document.querySelector(".settings [data-row=补下载]")'
collect_ready+=' && /约为原图的/.test(document.querySelector(".settings [data-row=图片清晰度]")?.textContent ?? "")'
# 文章页（第 31 张工单）：公众号这一段藏着，?sources=all 才露出来；等阅读页各段和封面、头像都下好（还在下的是 loading；淡入由下面停稳那一步等）。
# 公众号点开是原版（公众号这条线第 03 张）：等框说了多高、假原版读完；main 上还是阅读页，等哪个都行
open_wechat='document.querySelector(".sb-nav [data-source=wechat]").click()'
# 侧栏的来源等计数回来才列全：公众号那一行出来了再点
wechat_ready="$win_ready && !!document.querySelector(\".sb-nav [data-source=wechat]\")"
article_shown='((el) => !!el && (el.tagName !== "IFRAME" ? true : el.contentDocument?.readyState === "complete"))'
article_shown="$article_shown(document.querySelector(\".reading .rd-sec, .original-page[data-sized]\"))"
article_ready="$article_shown && [...document.querySelectorAll(\".picture\")].every((p) => p.dataset.phase !== \"loading\")"
# 图文页（第 32 张工单）：小红书这一段藏着，?sources=all 才露出来；等卡片墙摆好、详情的评论画出来、图都下好
open_xhs='document.querySelector(".sb-nav [data-source=xhs]").click()'
# 图片那面墙（图片页第 01 张）：图都下好
open_photos='document.querySelector(".sb-nav [data-source=image]").click()'
photos_ready='document.querySelectorAll(".list-pane .note-card img").length > 4 && [...document.images].every((i) => i.complete)'
# 点开第五张：放大的那张停稳、清楚的那份换上了
open_photo='document.querySelectorAll(".photo-tile")[4].click()'
photo_ready='!!document.querySelector(".detail-body .tb") && !document.querySelector(".photo-big:not([data-sharp])")'
photo_ready="$photo_ready && [...document.images].every((i) => i.complete)"
# GitHub 的封面墙（GitHub这条线第 03 张）：墙；全部来源一起搜「er」，项目混在推文、文章里
open_projects='document.querySelector(".sb-nav [data-source=github]").click()'
projects_there="$win_ready && !!document.querySelector(\".sb-nav [data-source=github]\")"
projects_ready='document.querySelectorAll(".list-pane .project-name").length > 4 && [...document.images].every((i) => i.complete)'
project_open="$open_projects;;document.querySelectorAll(\".list-pane .note-card\")[1].click()"
project_there='!!document.querySelector(".detail-pane .project-readme .md-body") && [...document.images].every((i) => i.complete)'
# 「提示词」那一页（提示词第 02～04、06 张）：一条都没有、只有三张、分了组的墙；图都画出来、画面都落着
open_prompts='document.querySelector(".sb-nav [data-prompts]").click()'
prompts_there="$win_ready && !!document.querySelector(\".sb-nav [data-prompts]\")"
prompts_ready='document.querySelectorAll(".prompt-wall [data-cell] img").length > 2 && [...document.images].every((i) => i.complete)'
# 视频那面墙：平时；指着第一条，底下写着这几秒在演什么（编的视频放不了，不会自己往下放）；展开着、停在第十二秒。
# 能放的那段（pages/film-still.webm）从头到尾一个颜色：检查机上拍到的画面偶尔还是跳过去以前的那一帧，每秒颜色不一样的话两边就对不上（待定第 266 张）。
# 用 ffmpeg 做的（没有真内容）：color 源 0x6fae63，160×90，10 帧一秒，三十秒，-c:v libvpx -g 5 -b:v 20k
open_films="$open_prompts;;document.querySelector('.prompt-kinds [data-kind=video]').click()"
films_ready="$prompts_ready && !!document.querySelector('.prompt-film')"
film_pointed="$films_ready && !!document.querySelector('.prompt-loupe[data-on], .prompt-film[data-on] [data-told]')"
film_open='fetch(new URL("../pages/film-still.webm", location.href)).then((r) => r.blob()).then((b) => {
  window.__fakeShell.prompts.film(URL.createObjectURL(b));
  document.querySelector(".prompt-film [data-face]").click();
  const from = Date.now(), stop = () => {
    const v = document.querySelector(".prompt-unfold video"), t = document.querySelector(".prompt-track");
    // 等它自己放起来了再停：机器慢的时候早一步停，它随后才知道能放了，又接着往下放
    const going = v?.src.startsWith("blob:") && !v.paused && document.querySelector(".prompt-screen").dataset.phase === "ready";
    if (!going) return Date.now() - from < 15000 && setTimeout(stop, 50);
    const key = (name) => t.dispatchEvent(new KeyboardEvent("keydown", { key: name, bubbles: true, cancelable: true }));
    // 画出来的是第几秒那一帧：跳到了，画面还会停在前一帧一小会儿
    const drawn = (_, { mediaTime }) => { window.__drawn = mediaTime; v.requestVideoFrameCallback(drawn); };
    v.requestVideoFrameCallback(drawn);
    v.pause(); key("Home"); for (let n = 0; n < 12; n++) key("ArrowRight");
  };
  stop();
})'
film_stopped='document.querySelector(".prompt-play-clock")?.textContent === "0:12 / 0:30" && document.querySelector(".prompt-screen").dataset.phase === "ready"
  && document.querySelector(".prompt-unfold video").currentTime === 12 && Math.abs(window.__drawn - 12) < 0.1'
# 前端那面墙；一套（先画两张图再做片子的）点开，停在第一步那张图上
open_webs="$open_prompts;;document.querySelector('.prompt-kinds [data-kind=web]')?.click()"
open_steps="$open_films;;document.querySelector('.prompt-film [data-face]')?.click();;document.querySelector('.prompt-step-go')?.click()"
all_drawn="!!document.querySelector('.prompt-pane') && [...document.images].every((i) => i.complete)"
# 文字那一类：空着的、只有几条的、分了组的
open_texts="$open_prompts;;document.querySelector('.prompt-kinds [data-kind=text]').click()"
texts_ready='!!document.querySelector(".prompt-wall .prompt-note, .prompt-read .prompt-text")'
# 文字那一类展开着头一条（提示词第 18 张）；旧版右边一直读着头一条，照原样截
text_open="$open_texts;;document.querySelector('.prompt-wall .prompt-note h3 > button')?.click()"
text_opened='document.querySelector(".prompt-wall .prompt-note")
  ? !!document.querySelector(".prompt-unfold .prompt-reading")
  : !!document.querySelector(".prompt-read")'
# 墙上点右键，「移到」的下一级也开着；从那儿点「更换图片」（提示词第 13 张）；废纸篓里有六张，展开着第二张（提示词第 06 张）。先后几步写在一步里：等墙换成废纸篓的再点
prompt_right="$open_prompts;;((el) => { const b = el.getBoundingClientRect(), at = { clientX: b.left + 60, clientY: b.top + 40 };
  el.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, ...at })); })(document.querySelectorAll('.prompt-wall .prompt-pic')[1]);;"
prompt_menu="${prompt_right}[...document.querySelectorAll('.menu-item')].find((one) => one.textContent === '移到')?.click()"
prompt_swap="${prompt_right}[...document.querySelectorAll('.menu-item')].find((one) => one.textContent === '更换图片')?.click()"
swap_ready='document.querySelectorAll(".swap-cell img").length === 9 && [...document.images].every((i) => i.complete)'
open_bin='((P) => {
  const ids = P.list.slice(0, 6).map((one) => one.id), trashed = new Date(2025, 9, 16).toISOString(), from = Date.now();
  P.change(ids, (was) => was.map((one) => (ids.includes(one.id) ? { ...one, trashed } : one)));
  const go = () => {
    const there = !!document.querySelector(".prompt-bin"), some = document.querySelectorAll(".prompt-wall [data-face]");
    if (there && some.length === 6) return some[1].click();
    if (!there) document.querySelector("[data-prompt-scope=trash]")?.click();
    return Date.now() - from < 8000 && setTimeout(go, 50);
  };
  go();
})(window.__fakeShell.prompts)'
bin_ready='!!document.querySelector(".prompt-unfold .prompt-acts") && [...document.images].every((i) => i.complete)'
# 合集各摊开着（提示词第 07 张）。没有合集的那一版照原样截
open_set='((from) => {
  const go = () => {
    const one = document.querySelector(".prompts-body [data-bundle]");
    return one ? one.click() : Date.now() - from < 3000 && setTimeout(go, 50);
  };
  go();
})(Date.now())'
tray_ready='document.querySelector(".prompts-body [data-bundle]")
  ? document.querySelectorAll(".prompt-tray [data-cell]").length > 5 && [...document.images].every((i) => i.complete)
  : !!document.querySelector(".prompt-wall")'
xhs_ready="$win_ready && !!document.querySelector(\".sb-nav [data-source=xhs]\")"
note_ready='!!document.querySelector(".note-detail .note-cmts") && document.querySelectorAll(".note-card").length > 1 && [...document.querySelectorAll(".picture")].every((p) => p.dataset.phase !== "loading")'
# Reddit 帖子的详情（Reddit这条线第 02 张）：等原帖、评论画出来，图都下好；main 上 Reddit 点开还是 AI 的阅读页，等阅读页各段也算。
# 「Reddit评论」再往下滚到评论区（一层层、楼主、没展开的那一句）：等评论区出来再滚，阅读页没有评论区就不滚（这一步不写「||」，见上面）
open_reddit='document.querySelector(".sb-nav [data-source=reddit]").click()'
reddit_ready="$win_ready && !!document.querySelector(\".sb-nav [data-source=reddit]\")"
reddit_shown='(!!document.querySelector(".reddit-detail .rdc-row") ? true : !!document.querySelector(".reading .rd-sec"))
  && [...document.querySelectorAll(".picture")].every((p) => p.dataset.phase !== "loading")'
to_comments='new Promise((ok) => { const t = Date.now(); const go = () => { const r = document.querySelector(".detail-pane .replies");
  if (r ? true : !!document.querySelector(".reading .rd-sec") ? true : Date.now() - t > 8000) { r?.scrollIntoView({ block: "start" }); ok(true); }
  else setTimeout(go, 50); }; go(); })'
# 视频、文件页（第 33 张工单）：这一段藏着，?sources=all 才露出来；YouTube 等封面下好、文字稿画出来、嵌着的播放器（假中转页）说能放了，
# 文件等 MD 排好、目录登记好
open_youtube='document.querySelector(".sb-nav [data-source=youtube]").click()'
youtube_ready="$win_ready && !!document.querySelector(\".sb-nav [data-source=youtube]\")"
# YouTube 的详情另外要（标题简介的翻译、数字那一行，YouTube这条线第 05 张），晚一拍才添上数字那一行：等它出来再拍
video_ready='!!document.querySelector(".video-detail .vd-line") && document.querySelectorAll(".video-card").length > 1
  && !!document.querySelector(".video-detail .vd-counts") && document.querySelector(".vd-yt")?.dataset.phase === "ready"
  && [...document.querySelectorAll(".picture")].every((p) => p.dataset.phase !== "loading")'
open_files='document.querySelector(".sb-nav [data-source=file]").click()'
files_ready="$win_ready && !!document.querySelector(\".sb-nav [data-source=file]\")"
file_ready='!!document.querySelector(".file-detail .md-table") && !!document.querySelector(".detail-pane .toc-button")
  && document.querySelectorAll("[data-row=file]").length > 1 && [...document.querySelectorAll(".md-img")].every((i) => i.complete)'
# 知识库：打开是知识树，等名字排好、画布画上了
open_kb='document.querySelector(".sb-nav [data-kb]").click()'
kb_ready="$win_ready && !!document.querySelector(\".sb-nav [data-kb]\")"
tree_ready='document.querySelectorAll(".kt-name").length > 10 && document.querySelector(".kt-canvas").width > 0'
# 还一个主题都没有时那一页：树苗长完（main 上还是写「知识库暂无内容」的那一句，也算）
first_ready='!!document.querySelector(".kt-first .kt-canvas:not([data-playing]), .list-pane .empty-state")'
# 存到知识库：先给助手选上模型，打开第一条推文按 L，等底下的框里摆出那一屏（main 上还是挑方向的小窗，等它挑好也算）
press_l='window.__fakeShell.ai.uses.assistant = "m00000002";;'
press_l+='window.dispatchEvent(new KeyboardEvent("keydown", { key: "l", code: "KeyL", bubbles: true, cancelable: true }))'
save_ready='!!document.querySelector(".ask-form, .sheet .save-row") && !document.querySelector(".sheet .status-dot")'
# 全部来源一起搜（搜索第 08 张）：?sources=all 收着几种来源，按 ⇧⌘F、搜「的」回车；框在哪都认（有的版本是上方的搜索面板）；
# 等结果列出来、自动打开的那一条画好（文章等阅读页各段）、图都下好
find_box='document.querySelector(".askbar[data-on] input, .search-panel input")'
search_all='window.dispatchEvent(new KeyboardEvent("keydown", { key: "F", code: "KeyF", metaKey: true, shiftKey: true, bubbles: true, cancelable: true }));;'"
(() => { const box = $find_box; Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(box, '的');
  box.dispatchEvent(new Event('input', { bubbles: true })); })();;
$find_box.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }))"
all_ready='document.querySelectorAll(".list-pane .item-row").length > 1
  && (document.querySelector(".detail-pane .reading") ? !!document.querySelector(".reading .rd-sec") : true)
  && [...document.querySelectorAll(".picture")].every((p) => p.dataset.phase !== "loading")'
# 和助手说过的话（助手第 05 张）：给它选好模型，问一句，等它答完、框展开着列出三样
ask_all="window.__fakeShell.ai.uses.assistant = 'm00000002';;${search_all/的/哪几条讲过这个}"
report_url='index.html?sources=all&projects=12&prompts=12&films=6' open_reports="document.querySelector('[data-assistant]')?.click()"
reports_ready="document.querySelectorAll('.rp-list-page .rp-row').length === 3"
report_page="$open_reports;;document.querySelector('.rp-list-page .rp-row')?.click()"
open_cite="$report_page;;document.querySelector('.rp-body .rp-cite')?.click()"
cite_there='!!document.querySelector(".rp-cite[aria-pressed=true]") && !!document.querySelector(".detail-rest[inert]")'
report_ready='document.querySelectorAll(".detail-rest .rp-source").length === 9 && !document.querySelector(".rp-wait")'
# 助手改过的一批（助手第 07 张）：从侧栏「改动」点开；归过一遍类的换到哪一格看，点名改的照平常的列表排
open_edit() { print -r -- "$open_reports;;document.querySelector('[data-edit-row=\"$1\"]')?.click()"; }
to_edit_tab() { print -r -- "$(open_edit 3);;document.querySelector('.ed-tabs .segmented-option:nth-of-type($1)')?.click()"; }
edit_there() { print -r -- "document.querySelectorAll('$1').length >= $2 && !document.querySelector('.picture[data-phase=loading]')"; }
answered='document.querySelectorAll(".askbar[data-open] .ask-ref").length === 3 && !document.querySelector(".askbar[data-busy]")'
# 助手改过的一句（助手第 08 张）：几步写在 compareTopicEdit.js 里；答完、小卡出齐了再截
told_wrong='window.__told === true && !!document.querySelector(".tp-art") && !document.querySelector(".askbar[data-busy], .askbar[data-on], [data-arriving]")'
# 外观（第 37 张工单）：到设置的外观，等纸样能点（读到后台记着的）；纸透的样子：选米灰、拉到 40%、回到列表
open_look='document.querySelector("[data-tab=\"外观\"]").click()'
look_ready='!!document.querySelector(".settings .set-paper:enabled")'
# 统计（统计页第 01、02 张）：「收藏最多的作者」画上了（统计读到了），媒体表里的占用空间也写上了（已用空间另要一份），不截半截「—」
stats_media='[...document.querySelectorAll(".settings [data-group=媒体] .stat-cell")].every((c) => c.textContent !== "—")'
stats_ready="!!document.querySelector(\".settings [data-group=作者]\") && $stats_media"
mi_set='const s = document.querySelector(".set-slider .slider-input"); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(s, "40");'
mi_fire='s.dispatchEvent(new Event("input", { bubbles: true })); s.dispatchEvent(new Event("change", { bubbles: true }));'
mi_40="document.querySelector(\".set-paper[data-paper=mi]\").click();;(() => { $mi_set $mi_fire })();;document.querySelector(\".sb [data-leave]\").click()"
full_key='window.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", code: "Enter", metaKey: true, shiftKey: true, bubbles: true, cancelable: true }))'
sharing_ready='!!document.querySelector(".settings [data-group=本地模型] [role=switch]")'
# 安装插件的引导（插件跟着himind走第 04 张）：插件从没装过，设置「收集」里点进插件那一页、点「安装引导」，再一步步点到第几步；
# 示意图里一直转的动作截图前取消掉（settle_js），截的是每一步不动时的样子
guide_never='window.__fakeShell.settings.plugin = { seenAt: null, savedAt: null, bundled: "0.4.6" }'
guide_tab="$open_collect;;document.querySelector('.settings [data-row=浏览器插件] .set-end button').click()"
guide_open="$guide_never;;$open_settings;;$guide_tab;;document.querySelector('.settings [data-row=插件] button').click()"
guide_press() { print -r -- "[...document.querySelectorAll(\".guide button\")].find((b) => b.textContent === \"$1\").click()"; }
guide_at() { print -r -- "document.querySelector(\".guide\")?.dataset.step === \"$1\""; }
guide_here='window.__fakeShell.settings.plugin = { seenAt: new Date().toISOString(), savedAt: null, version: "0.4.6", bundled: "0.4.6" }'
# 电脑上的视频（第 01 张）：照正式版的样子（?live）拖进一个苹果系统放不了的，等替换图和按钮画好、右下角那句话收起来
drop_avi='(() => { const d = new DataTransfer(), at = document.querySelector(".list-pane .scroller"); d.items.add(new File(["a"], "老录像.avi"));'
drop_avi+=' for (const t of ["dragenter", "drop"]) at.dispatchEvent(new DragEvent(t, { dataTransfer: d, bubbles: true, cancelable: true })); })()'
# 右下角的提示条要待满 4 秒才走，拍的是没有它的样子：先藏起来，不干等
drop_avi+=';;document.querySelector(".toasts").style.visibility = "hidden"'
cannot_ready='!!document.querySelector(".video-detail .vd-lost button")'
shot_scenes=(
  "窗口-列表|1440x900|index.html|$win_ready||true"
  "窗口-详情|1440x900|index.html|$win_ready|$open_row|$has_detail"
  "窗口-侧栏收起|1280x800|index.html|$win_ready|$open_row|$has_detail"
  "窗口-一栏|1000x800|index.html|$win_ready|$open_row|$has_detail"
  "窗口-铺满|1440x900|index.html|$win_ready|$open_row;;$full_key|document.querySelector(\".win\")?.dataset.detail === \"full\""
  "窗口-废纸篓|1440x900|index.html|$win_ready|document.querySelector('.sb-scope [data-scope=\"废纸篓\"]').click()|$trash_ready"
  "窗口-没收过|1440x900|index.html?empty|$win_ready||true"
  "窗口-公众号|1440x900|index.html?sources=all|$wechat_ready|$open_wechat|$article_ready"
  "窗口-小红书|1440x900|index.html?sources=all|$xhs_ready|$open_xhs|$note_ready"
  "窗口-图片|1440x900|index.html?sources=all&photos=40|$xhs_ready|$open_photos|$photos_ready"
  "窗口-图片放大|1440x900|index.html?sources=all&photos=40|$xhs_ready|$open_photos;;$open_photo|$photo_ready"
  "窗口-提示词还空着|1440x900|index.html?prompts=0|$prompts_there|$open_prompts|!!document.querySelector(\".prompt-blank\")"
  "窗口-提示词三张|1440x900|index.html?prompts=3|$prompts_there|$open_prompts|$prompts_ready"
  "窗口-提示词|1440x900|index.html?prompts=60|$prompts_there|$open_prompts|$prompts_ready"
  "窗口-提示词右键|1440x900|index.html?prompts=60|$prompts_there|$prompt_menu|document.querySelectorAll(\".menu\").length === 2"
  "窗口-提示词换图|1440x900|index.html?prompts=60|$prompts_there|$prompt_swap|$swap_ready"
  "窗口-提示词废纸篓|1440x900|index.html?prompts=60|$prompts_there|$open_prompts;;$open_bin|$bin_ready"
  "窗口-提示词视频|1440x900|index.html?prompts=0&films=14|$prompts_there|$open_films|$films_ready"
  "窗口-提示词视频指着|1440x900|index.html?prompts=0&films=14|$prompts_there|$open_films;;mouse 500,180;;mouse 503,180|$film_pointed"
  "窗口-提示词视频展开|1440x900|index.html?prompts=0&films=14|$prompts_there|$open_films;;$film_open|$film_stopped"
  "窗口-提示词前端|1440x900|index.html?prompts=0&webs=4|$prompts_there|$open_webs|$all_drawn"
  "窗口-提示词一套|1440x900|index.html?prompts=0&steps=1|$prompts_there|$open_steps|$all_drawn"
  "窗口-提示词文字空着|1440x900|index.html?prompts=0|$prompts_there|$open_texts|!!document.querySelector(\".prompt-blank-note, .prompt-blank-desk\")"
  "窗口-提示词文字几条|1440x900|index.html?prompts=0&texts=7|$prompts_there|$open_texts|$texts_ready"
  "窗口-提示词文字|1440x900|index.html?prompts=0&texts=30|$prompts_there|$open_texts|$texts_ready"
  "窗口-提示词文字展开|1440x900|index.html?prompts=0&texts=30|$prompts_there|$text_open|$text_opened"
  "窗口-提示词合集|1440x900|index.html?prompts=26&sets=24|$prompts_there|$open_prompts;;$open_set|$tray_ready"
  "窗口-提示词视频合集|1440x900|index.html?prompts=0&films=14&sets=24|$prompts_there|$open_films;;$open_set|$tray_ready"
  "窗口-GitHub|1440x900|index.html?sources=all&projects=48|$projects_there|$open_projects|$projects_ready"
  "窗口-GitHub点开|1440x1300|index.html?sources=all&projects=48|$projects_there|$project_open|$project_there"
  "窗口-GitHub放大读|1440x1300|index.html?sources=all&projects=48|$projects_there|$project_open;;$full_key|$project_there && !!document.querySelector(\".toc-side\")"
  "窗口-GitHub混着排|1440x900|index.html?sources=all&projects=48|$projects_there|${search_all/的/er}|$projects_ready"
  "窗口-YouTube|1440x900|index.html?sources=all|$youtube_ready|$open_youtube|$video_ready"
  "窗口-Reddit|1440x900|index.html?sources=all|$reddit_ready|$open_reddit|$reddit_shown"
  "窗口-Reddit评论|1440x900|index.html?sources=all|$reddit_ready|$open_reddit;;$to_comments|$reddit_shown"
  "窗口-文件|1440x900|index.html?sources=all|$files_ready|$open_files|$file_ready"
  "窗口-视频放不了|1440x900|index.html?sources=all&live|$win_ready|$drop_avi|$cannot_ready"
  "窗口-知识库|1440x900|index.html?sources=all|$kb_ready|$open_kb|$tree_ready"
  "窗口-知识库没有分支|1440x900|index.html?sources=all&kbtree=bare|$kb_ready|$open_kb|$tree_ready"
  "窗口-知识库没有分支-窄|1100x760|index.html?sources=all&kbtree=bare|$kb_ready|$open_kb|$tree_ready"
  "窗口-搜索全部来源|1440x900|index.html?sources=all|$wechat_ready|$search_all|$all_ready"
  "窗口-助手答完|1440x900|index.html?sources=all|$wechat_ready|$ask_all|$answered"
  "窗口-写过的报告|1440x900|$report_url|$wechat_ready|$open_reports|$reports_ready"
  "窗口-改动|1440x900|$report_url|$wechat_ready|$open_reports;;document.querySelector('[data-edits-row]')?.click()|$(edit_there '.ed-batch, .rp-row' 3)"
  "窗口-一份报告|1440x1300|$report_url|$wechat_ready|$report_page|$report_ready"
  "窗口-报告点开出处|1440x900|$report_url|$wechat_ready|$open_cite|$cite_there"
  "窗口-归过一遍类的|1440x900|$report_url|$wechat_ready|$(open_edit 3)|$(edit_there .ed-group 3)"
  "窗口-归类新建的|1440x900|$report_url|$wechat_ready|$(to_edit_tab 2)|$(edit_there .ed-shot 9)"
  "窗口-归类拿不准的|1440x900|$report_url|$wechat_ready|$(to_edit_tab 4)|$(edit_there .ed-ask 7)"
  "窗口-点名改的一批|1440x900|$report_url|$wechat_ready|$(open_edit 1)|$(edit_there .ed-did 3)"
  "窗口-每日检查|1440x900|index.html?sources=all&prompts=12&check|$wechat_ready|$open_reports|document.querySelectorAll('.ck-row, .rp-row').length > 2"
  "窗口-助手改过的一句|1440x900|index.html?sources=all|$kb_ready|$(<$here/compareTopicEdit.js)|$told_wrong"
  "窗口-知识库还空着|1440x900|index.html?sources=all&kbtree=none|$kb_ready|$open_kb|$first_ready"
  "窗口-存到知识库|1440x900|index.html?sources=all|$kb_ready|$press_l|$save_ready"
  "窗口-浮出侧栏|1280x800|index.html|$win_ready|$open_row;;mouse 600,400;;mouse 2,400|document.querySelector(\".win\")?.dataset.peek === \"in\""
  "设计规范页|1440x900|design.html|document.readyState === \"complete\" && !!document.querySelector(\"[data-part]\")||true"
  "设置-资料库|1440x900|index.html|$win_ready|$open_settings;;$open_library|$library_ready"
  "设置-收集|1440x900|index.html|$win_ready|$open_settings;;$open_collect|$collect_ready"
  "设置-收集-iPhone|1440x900|index.html|$win_ready|$open_phone|$phone_shown"
  "设置-收集-GitHub星标|1440x900|index.html|$win_ready|$open_stars|$stars_shown"
  "设置-AI功能|1440x900|index.html|$win_ready|$open_settings;;document.querySelector('[data-tab=\"AI 功能\"]').click()|$features_ready"
  "设置-模型|1440x900|index.html|$win_ready|$open_settings;;document.querySelector('[data-tab=模型]').click()|$models_ready"
  "设置-关于|1440x900|index.html|$win_ready|$open_settings;;document.querySelector('[data-tab=\"关于\"]').click()|!!document.querySelector(\".settings [data-group=开源软件]\")"
  "设置-备份|1440x900|index.html|$win_ready|$open_settings;;document.querySelector('[data-tab=\"备份\"]').click()|!!document.querySelector(\".settings [data-row=备份密码] button\")"
  "设置-备份-服务器|1440x900|index.html|$win_ready|window.__fakeShell.backup.password = true;;$open_settings;;document.querySelector('[data-tab=\"备份\"]').click();;document.querySelector('.settings .set-add').click();;$remote_menu('服务器')|!!document.querySelector(\".sheet [data-field=login]\")"
  "设置-备份-对象存储|1440x900|index.html|$win_ready|window.__fakeShell.backup.password = true;;$open_settings;;document.querySelector('[data-tab=\"备份\"]').click();;document.querySelector('.settings .set-add').click();;$remote_menu('对象存储')|!!document.querySelector(\".sheet [data-field=key_id]\")"
  "设置-备份-历史版本|1440x900|index.html|$win_ready|$backup_versions;;$open_settings;;document.querySelector('[data-tab=\"备份\"]').click();;document.querySelector('.settings [data-row=历史版本] button').click()|document.querySelectorAll('.sheet [data-versions] .set-row').length === 4"
  "设置-备份-从备份还原|1440x900|index.html|$win_ready|$backup_restore;;$open_settings;;document.querySelector('[data-tab=\"备份\"]').click();;document.querySelector('.settings [data-row=从备份还原] .set-end button').click();;document.querySelector('.sheet [data-field=path] button').click();;$restore_fill;;[...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '查找备份').click()|!!document.querySelector(\".sheet [data-act=start]\")"
  "设置-备份-还原中|1440x900|index.html|$win_ready|$restore_files;;$open_settings;;document.querySelector('[data-tab=\"备份\"]').click()|document.querySelector(\".settings [data-row=从备份还原]\")?.dataset.phase === \"files\""
  "设置-给其他AI用|1440x900|index.html|$win_ready|$open_settings;;document.querySelector('[data-tab=\"给其他 AI 用\"]').click()|$sharing_ready"
  "设置-窄窗口|720x800|index.html|$win_ready|$open_settings;;$open_collect|$collect_ready"
  "设置-外观|1440x900|index.html|$win_ready|$open_settings;;$open_look|$look_ready"
  "设置-快捷键|1440x900|index.html|$win_ready|$open_settings;;document.querySelector('[data-tab=\"快捷键\"]').click()|!!document.querySelector(\".settings .key-field:enabled\")"
  "设置-统计|1440x900|index.html|$win_ready|$open_settings;;document.querySelector('[data-tab=\"统计\"]').click()|$stats_ready"
  "窗口-纸透|1440x900|index.html|$win_ready|$open_settings;;$open_look;;$mi_40|!!document.querySelector(\".win[data-paper-see]\") && $has_detail"
  "安装引导-打开扩展程序页|1440x900|index.html|$win_ready|$guide_open|$(guide_at 0)"
  "安装引导-开发者模式|1440x900|index.html|$win_ready|$guide_open;;$(guide_press 打开扩展程序页)|$(guide_at 1)"
  "安装引导-拖入|1440x900|index.html|$win_ready|$guide_open;;$(guide_press 打开扩展程序页);;$(guide_press 下一步)|$(guide_at 2)"
  "安装引导-已连接|1440x900|index.html|$win_ready|$guide_open;;$guide_here|$(guide_at done)"
  "安装引导-小窗口|520x400|index.html|$win_ready|$guide_open;;$(guide_press 打开扩展程序页);;$(guide_press 下一步)|$(guide_at 2)"
)
# 动画调到几乎没有（--motion-scale，DESIGN.md 令牌区）：带着位移的动画放过以后，那一块的字在不同次里会落在差零点几个像素的地方，
# 截出来每次都不一样（2026-11-10 实测：同一页搭两遍，详情里的英文字差几百个点）。写 0 不行：网页读到 0 当成没写、按 1 算
no_motion='document.documentElement.style.setProperty("--motion-scale", "0.001")'
# 工具栏那一条毛玻璃（.edge）截图前单独成一层（待定第 181 张）：不这样的话后台的 Chrome 每打开一回页面随机定一回糊不糊它底下滚上去的东西，
# 同一页搭十回四六开两种（「窗口-Reddit评论」关闭按钮底下露不露出评论头像的顶，差 110 点），定了以后再截、挪动都不变；
# 页面的样子、滚到哪、透明度一模一样，去掉遮罩也照样两种。单独成层以后连搭 24 回都是糊的那一种（本来的样子）。只在截图时加，himind 里不用（苹果的内核没这毛病）
# 图上的深色小角标（动图的「GIF」、几张、时长）截图时不糊底下（--scrim-blur）：糊的时候浏览器给它单独画一层，规范页一万多像素高，
# 窗口外面那一层偶尔没画完就截了，只剩一个方块、没有字和圆角（2026-12-22 连着两张单子报「设计规范页」变了，其实没变）
steady_glass='(() => { const st = document.createElement("style");
  st.textContent = ".edge { will-change: transform; } :root { --scrim-blur: none !important; }";
  document.head.append(st); return true; })()'

# 开着的那一条停 0.7 秒才算读过（useMarks 的 READ_AFTER_MS），侧栏那个来源的未读数跟着少一：截图前等它标好、数字跟上。
# 不等的话截到「22」还是「21」看哪边快（2026-11-19 PR #95：外观让网页一打开多读一回设置，慢了一点就截早了）
read_settled='(() => {
  const id = Number(document.querySelector("[data-item-id][data-selected]")?.dataset.itemId);
  const it = window.__fakeShell?.items.find((one) => one.id === id);
  if (!it) return true;
  if (!it.read) return false;
  // 「未读」后面的数要等它跟上（侧栏来源旁写的是一共几条，不跟着变，待定第 151 张）：这一页数的是哪几个来源不一定，
  // 不去算该是几，等它不再变：标成读过以后 0.12 秒去问（useUnreadCount 的 SETTLE_MS），假外框当场就答。
  // 守 0.4 秒、至少看过 8 眼：机器卡住的那一会儿不算数，卡完页面先把欠着的做了，才轮到这里再看
  const seg = [...document.querySelectorAll(".list-pane .segmented-option")].find((b) => b.textContent.trim() === "未读");
  const now = seg?.dataset.count ?? "";
  if (window.__unreadSeen !== now) { window.__unreadSeen = now; window.__unreadSince = performance.now(); window.__unreadLooks = 0; return false; }
  return ++window.__unreadLooks >= 8 && performance.now() - window.__unreadSince > 400;
})()'

# 等页面停稳：字体和图片到齐、会停下来的动画都走完，一直转的（呼吸的小点）取消掉、显示它本来的样子（就是开头那一帧），焦点拿掉（不画闪烁的光标）。
# 一直转的不能「暂停在开头」：截整页时浏览器重画，暂停着的那几个小点大多画成没有、偶尔又画出来，两边截图就时有时无（.scratch/检查/issues/06）
settle_js='window.__settled = false; (async () => {
  const frame = () => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
  await document.fonts.ready;
  await Promise.all([...document.images].map((i) => (i.complete ? 0 : new Promise((r) => { i.onload = i.onerror = r; }))));
  for (let round = 0; round < 20; round++) {
    await frame();
    const moving = document.getAnimations().filter((a) => a.playState === "running" && a.timeline === document.timeline
      && a.effect?.getComputedTiming().iterations !== Infinity);
    if (!moving.length) break;
    await Promise.race([Promise.all(moving.map((a) => a.finished.catch(() => 0))), new Promise((r) => setTimeout(r, 2000))]);
  }
  document.getAnimations().forEach((a) => { if (a.effect?.getComputedTiming().iterations === Infinity) a.cancel(); });
  // 脚本推着动的（浮出的侧栏、详情跟着排，不是 CSS 动画，上面看不到）：侧栏、列表、详情几块的位置连着 3 帧不变才算停稳（待定第 08 张：「窗口-浮出侧栏」偶发截到详情的字错开一点）
  const place = (e) => { const r = e.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map((v) => Math.round(v * 2)).join(","); };
  const boxes = () => [...document.querySelectorAll(".sb, .list-pane, .detail-pane, .detail-col")].map(place).join(" ");
  for (let same = 0, last = boxes(), n = 0; same < 3 && n < 120; n++) { await frame(); const now = boxes(); same = now === last ? same + 1 : 0; last = now; }
  document.activeElement?.blur?.();
  await new Promise((r) => setTimeout(r, 150));
  await frame();
  return (window.__settled = true);
})()'

# 等到条件成立，最多 20 秒；成立回 0。由页面自己盯（checks.zsh 的 watched）：成立了、再画两帧还成立才算。$2 是盯之前先在页面里做的一句
wait_for() {
  local until=$(( EPOCHREALTIME + 20 )) look REPLY
  watched "!!($1)"
  look="${2:+$2; }$REPLY"
  while (( EPOCHREALTIME < until )); do
    [[ $(ab eval "$look" 2>/dev/null) == true ]] && return 0
    look=$REPLY
    sleep 0.1
  done
  return 1
}

# 点了一下以后等页面不再动：0.1 秒里什么都没改就往下走，最多等 0.3 秒（后面还有这一页自己的条件和停稳要等）
quiet='new Promise((done) => {
  const from = performance.now(); let last = from, turns = 0;
  const eye = new MutationObserver(() => { last = performance.now(); });
  eye.observe(document, { subtree: true, childList: true, attributes: true, characterData: true });
  const look = () => {
    const now = performance.now();
    if (now - from < 300 && (now - last < 100 || ++turns < 4)) return setTimeout(look, 20);
    eye.disconnect(); done(true);
  };
  look();
})'

# 搭出一页：打开、等、做、再等、停稳；搭不起来回 1
staged_size=""
stage_scene() {
  local root=$1 size=$2 page=$3 ready=$4 act=$5 after=$6 w h step
  w=${size%x*} h=${size#*x}
  [[ $size == $staged_size ]] || { ab set viewport $w $h >/dev/null; staged_size=$size; }
  ab open "http://127.0.0.1:$port/$root/$page" >/dev/null
  browser_open=1
  spent_on 打开
  wait_for "$ready" || return 1
  spent_on 等画出来
  # 一打开就自动开着的那一条也先等它标成读过：下面几步点得快慢不一样，「未读」后面的数会差一（待定第 57 张）。每回等之前忘掉上回看到的数
  wait_for "$read_settled" "window.__unreadSeen = undefined; $no_motion; $steady_glass" || return 1
  spent_on 等标成读过
  # 鼠标先放到右下角不碰按钮的地方，免得停在哪个按钮上冒出悬停说明
  ab mouse move $((w - 2)) $((h - 2)) >/dev/null
  for step in ${(s:;;:)act}; do
    if [[ $step == 'mouse '* ]]; then
      step=${step#mouse }
      ab mouse move ${step%,*} ${step#*,} >/dev/null
      sleep 0.3  # 鼠标停一会儿才出来的，页面这时候什么都不改，看不出它在等
    else
      ab eval "$step; $quiet" >/dev/null 2>&1 || return 1
    fi
  done
  spent_on 点那几步
  wait_for "$after" || return 1
  spent_on 等摆好
  # 什么都没做的页，上面已经等过一回了
  if [[ -n $act ]]; then
    wait_for "$read_settled" "window.__unreadSeen = undefined" || return 1
    spent_on 等标成读过
  fi
  [[ $(ab eval "$settle_js" 2>/dev/null) == true ]] || wait_for 'window.__settled === true' || return 1
  spent_on 停稳
}

# 两张图有几个点不一样；比不了（大小不一样）回 -1。第四个是容差：差到多少才算一个点
diff_count() {
  ab --json diff screenshot --threshold "$4" --baseline "$1" --output "$2" ${3:+--full} 2>/dev/null | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)["data"]
    print(data["differentPixels"])
except Exception:
    print(-1)'
}

# 截图另开浏览器，不用显卡画图（只用 CPU 画；合成照旧用显卡，透明、模糊不变）：显卡画圆角、矢量小图标的毛边有两种画法，
# 机器一挤就随机换一种，main 和这次各截一回就可能一边一种（待定第 119、131 张：在 CI 虚拟机里压着 CPU 截同一页 20 回，
# 默认 3～4 回换了样；只用 CPU 画，压着和不压一共 30 回全一样）。外面给浏览器的参数（Linux 上要的）接着带上
shot_session=$session-shots
shot_args=${AGENT_BROWSER_ARGS:+$AGENT_BROWSER_ARGS,}--disable-gpu-rasterization
ab() { AGENT_BROWSER_SESSION=$shot_session AGENT_BROWSER_ARGS=$shot_args agent-browser "$@"; }

source $here/lib/shotCompare.zsh
