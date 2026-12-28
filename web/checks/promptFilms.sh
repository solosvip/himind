# 网页检查：「提示词」里视频那一类（browserCheck.sh 拼进来跑，提示词第 03 张；用 browserCheck.sh 的 open_shell、$S）。
# 1 墙：一条条胶片排得齐、指着哪一秒浮出哪一秒、指到名字露出各段的字、点一下复制；2 展开：从点的那一秒放起、字跟着亮、跳、拖、换一条、出声；
# 3 放不了的：几段视频换着看、没有视频的、视频打不开的；4 搜、各种宽、正在来的、空着的。
# 编的十四条（filmSamples.ts，?films=14），能放的那段是 pages/film.webm。每个 ✓ 后面写着它防什么问题。
P=window.__pp
G=window.__fakeShell.prompts
# $1 网址后面带什么；$2 进去以后先做的一句，不写是换上能放的视频
films_page() {
  open_shell "$1"
  ab eval "Object.assign(window.__fakeShell.ai.uses, { promptGather: 'm00000001', quickDecide: 'm00000001' }); \
    $(cat $here/promptWallHelpers.js $here/promptFilmsHelpers.js)" >/dev/null
  expect "侧栏「提示词」点进去（检查自己的准备）" "$S.detail() === 'none' && !!$P.words() || ($P.go(), false)"
  ab eval "${2-$P.playable()}" >/dev/null
  ab eval "$P.kind('video')" >/dev/null
  expect "到了视频这一类（检查自己的准备）" "$P.still() && !!$S.\$('.prompt-films .prompt-film, .prompt-blank')"
}
# 鼠标放过去，再动一下：头一下可能撞上页面还在动，不算指着
point() {
  local at=$(ab eval "$1")
  at=${at//\"/}
  ab mouse move ${=at} >/dev/null
  ab mouse move $(( ${at% *} + 3 )) ${at#* } >/dev/null
}
click_here() { ab mouse down >/dev/null; ab mouse up >/dev/null; }
# 只留搜得到的那一条，点开它
only() {
  ab eval "$P.seek('$1')" >/dev/null
  expect "只剩「$1」这一条（检查自己的准备）" "$P.still() && $P.cells().length === 1 && !!$P.film($2)"
  ab eval "$P.openFilm($2)" >/dev/null
}

if section 1 墙; then
ab set viewport 2082 2000 >/dev/null
films_page "?prompts=0&films=14"
expect "一条提示词一条胶片：左边顶到头、缝处处一样，差一点满的一排右边也顶齐（防：参差不齐、缝有宽有窄）" \
  "$P.still() && $P.cells().length === 14 && $P.tidy()"
expect "长短就是秒数（防：六秒的和十秒的一样宽，看不出哪条长）" "$P.evenSeconds(6, 7, 8, 13)"
expect "写了时间段的照段剪开，没写的是一整条，五十八秒的折成两行" \
  "[0, 1, 3, 4].map((n) => $P.cuts(n).length).join() === '6,1,12,7' && $P.film(4).querySelectorAll('.prompt-strip-line').length === 2"
expect "名字后面写模型、几秒；没有视频的、没下载的、一条里几段的写明（防：点开了才知道放不了）" \
  "JSON.stringify([0, 5, 6, 10].map($P.facts)) === JSON.stringify(['Seedance 2.5 · 30 秒', 'Seedance 2.5 · 15 秒 · 没有视频', '10 秒 · 视频未下载', \
    'Seedance 2.5 · 10 秒 · 2 段视频']) || JSON.stringify([0, 5, 6, 10].map($P.facts))"
expect "没有视频的：封面后面接着各段的字，一直露着；连封面都没有的，只有字" \
  "$P.said(5).slice(1).join('\\n') === $P.written(5).join('\\n') && $P.cuts(5).length === 4 && $P.said(12).join() === $P.written(12).join()"

ab eval "$P.freeze()" >/dev/null
point "$P.spotOf(0, 12.5)"
expect "指着第十二秒：那一刻浮出来放大，角上写着几分几秒（防：放大的是隔壁那几秒的画面）" \
  "$P.loupe()?.clock === '0:12' && Math.abs($P.loupe().seconds - 12.55) < 0.2 && $P.loupe().h === 252 || JSON.stringify($P.loupe())"
point "$P.spotOf(0, 28.5)"
expect "鼠标走到哪，跟到哪，不伸到墙外面" \
  "$P.loupe()?.clock === '0:28' && Math.abs($P.loupe().seconds - 28.55) < 0.2 && $P.loupe().right <= $P.box($S.\$('.prompt-wall')).right + 1 \
    || JSON.stringify($P.loupe())"
ab eval "$P.thaw()" >/dev/null
point "$P.spotOf(0, 10)"
expect "停住：接着往下放" "$P.loupe()?.seconds > 11 || JSON.stringify($P.loupe())"
ab mouse move 1300 8 >/dev/null
expect "移开：收起来（防：一块画面留在墙上挡着）" "!$P.loupe() && $S.\$('.prompt-loupe').hidden && $S.\$('.prompt-line-now').hidden"

point "$P.footOf(0)"
expect "指到名字上：几截画面一起往上抬，每一截底下是写这几秒的那段字（防：字和画面错开一段）" \
  "$P.lifts(0)[0] > 30 && new Set($P.lifts(0)).size === 1 && $P.said(0).join('\\n') === $P.written(0).join('\\n') || JSON.stringify([$P.lifts(0), $P.said(0)])"
click_here
expect "点名字：复制的是全文，一个字不差；那儿写着已复制，不展开" \
  "$P.copied() === $P.of($P.film(0)).text && $P.film(0).querySelector('.prompt-copied').textContent.includes('已复制') && !$P.panel() \
    || String($P.copied()).slice(0, 80)"
point "$P.footOf(3)"
expect "剪得很碎的：整份字排成几栏铺满整行（防：一截几十像素宽，一行挤三个字）；刚才那条落回去" \
  "$P.lifts(3)[0] > 30 && getComputedStyle($P.film(3).querySelector('.prompt-strip-page')).opacity === '1' \
    && $P.film(3).querySelector('.prompt-strip-page').textContent === $P.of($P.film(3)).text.replaceAll('\\n\\n', '\\n') \
    && $P.lifts(0).every((one) => one === 0) \
    || JSON.stringify([$P.lifts(3), $P.lifts(0)])"
no_page_errors "视频提示词：墙"
fi

if section 2 展开; then
ab set viewport 1440 900 >/dev/null
films_page "?prompts=0&films=14"
ab eval "window.__top = $P.area().scrollTop" >/dev/null
point "$P.spotOf(0, 12.5)"
click_here
expect "点胶片上第十二秒那儿：在它下面分开一块，从那一秒放起（防：每回都从头看）" \
  "$P.still() && $P.parted(32) === true && $P.title() === '纸船过港' && !$P.now().paused && $P.now().currentTime > 12.4 && $P.now().muted \
    || JSON.stringify([$P.parted(32), $P.now()?.currentTime, $P.now()?.paused])"
ab press Space >/dev/null
expect "空格：停在那儿，页面不往下滚" "$P.now().paused && $P.still()"
ab eval "$P.inside('.prompt-track').focus()" >/dev/null
ab press Home >/dev/null
expect "底下那条就是进度条：回到头，头一段的画面和字亮着，别的退成灰的" "$P.now().currentTime === 0 && $P.together()"
ab press End >/dev/null
expect "到末尾：最后一段亮着，字自己滚到那儿（防：放到后半段，亮的字在看不见的地方）" "$P.now().currentTime > 29 && $P.together() && $P.litShown()"
ab eval "$P.inside('[data-beat=\"1\"] .prompt-clock').click()" >/dev/null
expect "点字里第二段的时间：画面跳到那一秒，接着放" \
  "!$P.now().paused && $P.now().currentTime > 4 && $P.now().currentTime < 14 && $P.inside('[data-beat=\"1\"] .prompt-clock').textContent === '4–9s' \
    || JSON.stringify([$P.now().paused, $P.now().currentTime])"
ab eval "$P.act('暂停').click()" >/dev/null
expect "停（检查自己的准备）" "$P.now().paused"
from=$(ab eval "$P.trackSpot(6)") to=$(ab eval "$P.trackSpot(24)")
ab mouse move ${=from//\"/} >/dev/null
ab mouse down >/dev/null
ab mouse move ${=to//\"/} >/dev/null
ab mouse up >/dev/null
expect "拖那条进度：松手在哪，画面、亮着的那段字就在哪" "Math.abs($P.now().currentTime - 24) < 0.2 && $P.together()"
ab eval "(() => { const [x] = $P.spotOf(0, 2).split(' ').map(Number), { y: top } = $P.box($P.cuts(0)[0]);
  const click = new MouseEvent('click', { bubbles: true, detail: 1, clientX: x, clientY: top + 30 });
  $P.film(0).querySelector('.prompt-strip').dispatchEvent(click); })()" >/dev/null
expect "再点墙上这条胶片的另一处：跳过去，不收起" \
  "$P.title() === '纸船过港' && !$P.now().paused && $P.now().currentTime >= 1.9 && $P.now().currentTime < 12 || String($P.now()?.currentTime)"

ab eval "$P.act('取消静音').click(); document.activeElement.blur()" >/dev/null
expect "出声" "!$P.now().muted && !!$P.act('静音')"
ab press ArrowRight >/dev/null
expect "→：换下一条，从头放起；开过声音的，这条也出声（防：每条都要重新开一回）" \
  "$P.still() && $P.parted(32) === true && $P.title() === '茶杯里的海' && !$P.now().paused && $P.now().currentTime < 15 && !$P.now().muted \
    || JSON.stringify([$P.title(), $P.now()?.muted, $P.now()?.currentTime])"
expect "没分段的：字全是黑的，没有时间可点" "!$P.inside('.prompt-clock') && !$P.inside('.prompt-beat')"
ab press ArrowLeft >/dev/null
expect "←：换回来" "$P.still() && $P.title() === '纸船过港'"
ab eval "$P.inside('.prompt-from').click()" >/dev/null
expect "点作者：到原来那条收藏" "!$S.\$('.prompt-pane') && $S.detail() !== 'none'"
ab eval "$P.press('BracketLeft', { key: '[', metaKey: true })" >/dev/null
expect "「‹」回来：那条还开着，停在头上等人点（防：一回来自己响起来）" "$P.still() && $P.title() === '纸船过港' && $P.now().paused && $P.now().readyState > 1"
ab press Escape >/dev/null
expect "Esc：合上，回到墙上" "$P.still() && !$S.\$('.prompt-unfold')"
no_page_errors "视频提示词：展开"
fi

if section 3 放不了的; then
ab set viewport 1440 900 >/dev/null
films_page "?prompts=0&films=14"
only 两个结局 10
expect "一条里两段视频：先放头一段" "$P.still() && !$P.now().paused && $P.inside('.prompt-clips [aria-current]').textContent === '1'"
ab eval "window.__first = $P.inside('.prompt-track img').src; $P.act('第 2 段视频').click()" >/dev/null
expect "点 2：换成第二段，从头放" \
  "$P.still() && $P.inside('.prompt-clips [aria-current]').textContent === '2' && $P.inside('.prompt-track img').src !== window.__first && !$P.now().paused"
only 末班车 5
expect "平台没给视频的：左边只有封面，写着没有视频，没有播放那一行（防：摆着一颗点不动的播放键）" \
  "$P.still() && $P.inside('.prompt-screen').textContent === '没有视频' && !!$P.inside('.prompt-screen img') && !$P.now() && !$P.inside('.prompt-play-bar')"
ab eval "$P.act('复制提示词').click()" >/dev/null
expect "字照样能复制" "$P.copied() === $P.of($P.film(5)).text"
only 火柴 12
expect "连封面都没有的：只有字" "$P.still() && !$P.inside('.prompt-screen') && $P.inside('.prompt-text').textContent === $P.of($P.film(12)).text"

films_page "?prompts=0&films=14" true
ab eval "$P.openFilm(0)" >/dev/null
expect "视频打不开、文件不见了：照实写，留着那一格画面，播放键点不动（防：一块黑，不知道怎么了）" \
  "$P.still() && $P.inside('.prompt-screen').textContent === '视频无法播放' && !!$P.inside('.prompt-screen img') && $P.act('播放').disabled"
ab eval "$P.act('复制提示词').click()" >/dev/null
expect "字照样能看、能复制" "$P.copied() === $P.of($P.film(0)).text && $P.inside('.prompt-text').textContent === $P.of($P.film(0)).text"
no_page_errors "视频提示词：放不了的"
fi

if section 4 搜和各种宽; then
ab set viewport 1440 900 >/dev/null
films_page "?prompts=0&films=14"
ab eval "$P.seek('尾巴尖')" >/dev/null
expect "搜的词只写在第三段：只抬起第三段那几秒，标黄（防：整条都抬起来，看不出是哪几秒）" \
  "$P.still() && $P.cells().length === 1 && $P.lifts(0).findIndex((one) => one > 40) === 2 && $P.lifts(0).filter((one) => one > 0).length === 1 \
    && $P.cuts(0)[2].querySelector('mark').textContent === '尾巴尖' || JSON.stringify($P.lifts(0))"
ab eval "$P.seek('字幕')" >/dev/null
expect "写在各段外面的：接在名字后面，画面不动" \
  "$P.still() && $P.film(0).querySelector('.prompt-film-facts mark')?.textContent === '字幕' && $P.lifts(0).every((one) => one === 0)"
ab eval "$P.seek('鱼尾巴')" >/dev/null
expect "没有画面的：字本来就露着，标黄就在字里" "$P.still() && $P.cells().length === 1 && $P.film(6).querySelector('.prompt-cut-words mark')?.textContent === '鱼尾巴'"
ab eval "$P.seek('')" >/dev/null

for size in "2082 1229" "1140 760" "760 700" "520 600"; do
  ab set viewport ${=size} >/dev/null
  expect "窗口 ${size/ /×}：照样排得齐，左右留的一样宽" "$P.still() && innerWidth === ${size% *} && $P.cells().length > 0 && $P.even() && $P.tidy()"
done
ab eval "$P.openFilm(0)" >/dev/null
expect "很窄时画面在上、字在下，都在窗口里" \
  "$P.still() && $P.box($P.inside('.prompt-side')).y >= $P.box($P.inside('.prompt-play')).bottom && $P.box($P.inside('.prompt-side')).right <= innerWidth \
    && $P.box($P.inside('.prompt-play')).right <= innerWidth"
ab press Escape >/dev/null
ab set viewport 1440 900 >/dev/null
expect "放大回来（检查自己的准备）" "$P.still() && innerWidth === 1440 && !$P.panel()"
ab eval "(() => { const one = window.__fakeShell.items.find((each) => each.media.length > 0);
  one.media[0].kind = 'video'; $G.put(one.id, { phase: 'finding' }); })()" >/dev/null
expect "正在来的：最前面先占一条，写着走到哪了" \
  "$P.still() && $S.\$('.prompt-wall [data-cell]').textContent === '正在找出提示词' && $P.box($S.\$('.prompt-wall [data-cell]')).y < $P.box($P.film(0)).y"

films_page "?prompts=0"
expect "一条都没有：说怎么才会有，画着空胶片，高矮、间隔和真的一样（防：存进第一条，整页跳一下）" \
  "$S.\$('.prompt-blank h2').textContent === '还没有视频提示词' && $S.\$\$('.prompt-blank-strip').length === 3 \
    && Math.round($P.box($S.\$\$('.prompt-blank-strip')[1]).y - $P.box($S.\$\$('.prompt-blank-strip')[0]).y) === 277 \
    || String($P.box($S.\$\$('.prompt-blank-strip')[1]).y - $P.box($S.\$\$('.prompt-blank-strip')[0]).y)"
no_page_errors "视频提示词：搜和各种宽"
fi
