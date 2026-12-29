# 网页检查：主题页左边列着的来源（browserCheck.sh 拼进来跑，自己开页）。?kbsites=12 是查得细的一页，原始出处多了十二处（fakeKnowledgeTopic.ts）。
# 一组多过八处的先收着：点中的句子用到收着的，亮的是「还有几处」那一行，线也从它牵出去；展开、收起时正文不动。每个 ✓ 后面写着它防什么问题。
U=window.__uses
source $here/lib/knowledgePages.zsh

# 走进一个查得细的主题；$1 是窗口多大
to_sites() {
  to_kb '&kbsites=12' knowledgeUsesHelpers.js
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-art
}
list="$U.q('ol[data-group=原始出处]')"
rows="$U.all('li', $list).map((one) => one.textContent)"
more="$U.q('.tp-src-more button')"
lit="$U.all('li[data-site][data-on]').map((one) => one.textContent).join()"
# 点中的那一句的依据：每一样都在那一栏里头，查过的网页名字没被截掉（「咖啡论坛」那一处的名字带一长串说明）
fits="(() => { const box = $U.q('.tp-proof'), edge = box.getBoundingClientRect().right + 0.6, names = $U.all('ul .tp-from > span:not(.icon)', box);
  const out = $U.all('*', box).filter((one) => one.getBoundingClientRect().right > edge).map((one) => one.textContent.slice(0, 20));
  const long = names.find((one) => one.textContent.includes('大滤杯'));
  return (!out.length && !!long && long.getClientRects().length === 1 && long.scrollWidth <= long.clientWidth + 1) || out.join('；') || '名字没写全'; })()"
# 名字右边那一截有没有画着线
wired() { print -r -- "(() => { const row = $U.all('.tp-src li').find((one) => one.textContent === '$1'), c = $U.q('.tp-vine');
  const { right, top, height } = row.getBoundingClientRect(), at = c.getBoundingClientRect(), k = c.width / at.width;
  const seen = c.getContext('2d').getImageData((right - at.left + 8) * k, (top + height / 2 - at.top - 2) * k, 4 * k, 4 * k);
  return seen.data.some((one, i) => i % 4 === 3 && one > 0); })()"; }
five='第 1 份说明书、第 2 份说明书、第 3 份说明书、第 4 份说明书、第 5 份说明书'

to_sites 1440x900
check "多过八处的先列五处，剩下的收成一行，写着还有几处；不多的一组照旧列全（防：查得细的一页，左边一长条几十个网站，目录掉到一屏以外）" \
  "($U.q('h4[data-group=原始出处]').textContent === '原始出处 13 处' && $rows.join('、') === '$five、还有 8 处' && $U.all('.tp-src-more').length === 1) || $rows.join('、')"
ab eval "$U.q('.tp-wrong button').click()" >/dev/null
expect "点中的句子用到收着的那几处：亮的是「还有 8 处」（防：点了一句，左边没有一处亮，看不出查没查过）" "$lit === '还有 8 处,咖啡论坛' || $lit"
expect "依据里网站的名字写全，长的折行，不伸出那一栏（防：「测的是哪一版」截掉了看不出来，字伸到窗口外面）" "$fits"
expect "线从「还有 8 处」牵出去，没用到的几处不牵" "$(wired '还有 8 处') && $(wired 咖啡论坛) && !$(wired '第 1 份说明书')"
check "点「还有 8 处」：一点点露出来，正文一直在原处（防：左边一展开，正读着的字跟着跳）" \
  "$U.still(() => $more.click(), () => $U.q('.tp-art h2'))"
expect "都列出来了，按钮换成「收起」，亮的是用到的那一处，线从它牵出去（防：展开以后线还连着老地方）" \
  "($rows.length === 14 && $rows.at(-1) === '收起' && $lit === '冲煮说明书,咖啡论坛' && $(wired 冲煮说明书) && !$(wired 收起)) || $rows.join('、') + $lit"
to_page '.tp-src button.tp-from' .or-sheet
check "看原文那一页，左边也先收着（防：同一份名单，换一页又是一长条）" "$rows.join('、') === '$five、还有 8 处' || $rows.join('、')"
ab eval "document.querySelector('.list-pane [data-act=back], .list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "回到主题页，展开着的还展开着" "!$U.q('.or-sheet') && $rows.length === 14"
check "点「收起」：一点点收回去" "$U.heights(() => $more.click(), () => $list).then((many) => many > 3 || many)"
expect "收完又是五处加一行，线接回这一行（防：收走的那几行留下一截线）" "$rows.join('、') === '$five、还有 8 处' && $(wired '还有 8 处')"

# 窗口窄，名单排在正文前面
to_sites 1100x700
ab eval "$more.click()" >/dev/null
expect "窗口窄、名单排在正文前面，一样能展开" "$rows.length === 14 && !!$U.q('.tp-src-below .tp-src-more')"
ab eval "$U.roll($U.q('.tp-part'), 200)" >/dev/null
check "滚到正文再收起：正读着的字不动（防：上面一收，整页往上跳）" "$U.still(() => $more.click(), () => $U.q('.tp-part'))"
expect "收回去了" "$rows.join('、') === '$five、还有 8 处'"
ab eval "$U.q('.tp-wrong button').click()" >/dev/null
expect "依据那一栏窄了，网站的名字照样写全、不伸出去" "$fits"
no_page_errors "知识库：主题页的来源"
