# 网页检查：会动的网页（网页这条线第 09 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 后台说这一条放得动的（page.live），点开就在框里自己动（original-page 的 WebLive）；放不动的照旧看定格的原版。
# 检查里的网页是 checks/pages/web-live.html，和窗口同源、看得到框里面；真的那一个来源、连不了网、按键怎么交回来，在外框的检查里看。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__wl = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const [live, still] = F.items.filter((one) => one.source === 'web' && !one.trashed);
  const was = (one) => F.articles.get(one.id);
  F.articles.set(live.id, { ...was(live), original: true, page: { ...was(live).page, live: 'himind-live://example.com.i1/' } });
  F.articles.set(still.id, { ...was(still), original: true });
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const frame = () => body()?.querySelector('.web-live iframe');
  const doc = () => frame()?.contentDocument;
  const step = () => Number(doc()?.getElementById('step')?.textContent ?? 0);
  const views = () => [...S.$('.detail-pane .tb').querySelectorAll('.segmented [role=radio]')];
  const open = (one) => S.$(`.list-pane [data-row=article][data-item-id="${one.id}"]`).click();
  const pick = (name) => views().find((o) => o.textContent === name).click();
  const scroller = () => frame().closest('.scroller');
  return { live, still, body, frame, doc, step, views, open, pick, scroller };
})();
JS
)" >/dev/null
O=window.__wl
ab eval "$S.\$('.sb-nav [data-source=\"web\"]').click()" >/dev/null
expect "网页列表出来了" "!!document.querySelector('.list-pane [data-row=article][data-item-id=\"' + $O.live.id + '\"]')"
ab eval "$O.open($O.live)" >/dev/null
expect "点开会动的网页：没点播放，它自己在动（防：存下来停在保存那一刻）" "$O.step() > 3"
expect "框只放行跑程序、用自己的来源、点链接（防：网页弹对话框、把整个窗口带走）" \
  "$O.frame().getAttribute('sandbox') === 'allow-scripts allow-same-origin allow-popups' || $O.frame().getAttribute('sandbox')"
expect "框的底正好到详情的底，网页比框高的在框里滚（防：越撑越高；底下露一条）" \
  "(() => { const f = $O.frame().getBoundingClientRect(), s = $O.scroller().getBoundingClientRect(); \
  const tall = $O.doc().documentElement.scrollHeight; \
  return Math.abs(f.bottom - s.bottom) <= 1 && f.width === s.width && tall === Math.round(f.height) + 200 \
  || JSON.stringify([f.bottom, s.bottom, f.width, s.width, tall, f.height]); })()"
ab eval "$O.doc().getElementById('pause').click(); window.__wlAt = $O.step()" >/dev/null
sleep 0.5
expect "点网页里的「暂停」：停住了（防：看得到按钮、点了没反应）" "$O.step() === window.__wlAt"
ab set viewport 1440 700 >/dev/null
expect "窗口变矮，框跟着矮" "Math.abs($O.frame().getBoundingClientRect().bottom - $O.scroller().getBoundingClientRect().bottom) <= 1"
ab set viewport 1440 900 >/dev/null
ab eval "$O.pick('正文')" >/dev/null
expect "切到「正文」：照旧看字，框收掉" "!!$O.body().querySelector('.reading .md-body') && !$O.frame()"
ab eval "$O.open($O.still)" >/dev/null
expect "放不动的网页照旧看定格的原版" "!!$O.body().querySelector('.web-original iframe') && !$O.frame()"
