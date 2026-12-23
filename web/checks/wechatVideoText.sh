# 网页检查：公众号原版里视频的「视频文字」（公众号这条线第 25 张；browserCheck.sh 拼进来跑，自己开页，用 browserCheck.sh 里的 open_shell 和 $S）。
# 2026-12-17 用户定「和推文一样放信息表那一行」：原版下面 himind 信息最后一行「视频文字」，几段视频各一颗胶囊、标第几个；
# 没设好服务写差什么、带「打开设置」；设好了点「转写」叫后台转那一段，转好了点开卡片看整份；点时间在原版里那一段上盖播放器、从那一秒放，
# 已经在放的跳过去；之后在原版里直接点视频从头放。胶囊、卡片的各种样子和推文同一份（transcript 模块），在 transcribe.sh 里查。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__wt = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const frame = () => body()?.querySelector('.original-page') ?? null;
  const doc = () => frame()?.contentDocument ?? null;
  const ready = () => !!frame()?.hasAttribute('data-sized') && doc()?.readyState === 'complete';
  const opened = () => Number(frame()?.src.match(/[?&]item=(\d+)/)?.[1] ?? 0);
  const row = () => body()?.querySelector('.original-below .item-info-row[data-row="video-text"]') ?? null;
  const caps = () => [...(row()?.querySelectorAll('.vt-cap') ?? [])];
  const labels = () => caps().map((one) => one.textContent);
  const note = () => row()?.querySelector('.vt > .vt-note')?.textContent ?? '';
  const rowButton = (text) => [...(row()?.querySelectorAll('.vt > .button:not(.vt-cap)') ?? [])].find((one) => one.textContent === text) ?? null;
  const card = () => row()?.querySelector('.vt-card') ?? null;
  const lines = () => [...(card()?.querySelectorAll('.vt-seg > span') ?? [])].map((one) => one.textContent);
  const time = (text) => [...(card()?.querySelectorAll('.vt-at') ?? [])].find((one) => one.textContent === text) ?? null;
  const overlay = () => body()?.querySelector('.original-video') ?? null;
  const wrapper = () => doc()?.querySelector('[id^="js_mpvedio_wrapper_wxv_"]') ?? null;
  // 播放器盖住整个小部件：框在窗口里的位置加上小部件在框里的位置，差不过 1 像素
  const covers = () => {
    const o = overlay()?.getBoundingClientRect(), f = frame().getBoundingClientRect(), w = wrapper().parentElement.getBoundingClientRect();
    return !!o && [o.left - f.left - w.left, o.top - f.top - w.top, o.width - w.width, o.height - w.height].every((d) => Math.abs(d) <= 1);
  };
  const inView = () => { const o = overlay()?.getBoundingClientRect(); return !!o && o.top >= 0 && o.bottom <= innerHeight; };
  // 视频被拨到第几秒、叫没叫它放：盖上的播放器是点了才有的，记在所有视频上（照样拨过去）
  const spy = () => {
    const proto = HTMLMediaElement.prototype, real = Object.getOwnPropertyDescriptor(proto, 'currentTime'), play = proto.play;
    window.__wt.sought = [];
    window.__wt.played = 0;
    Object.defineProperty(proto, 'currentTime', { configurable: true, get() { return real.get.call(this); },
      set(value) { if (this.closest('.original-video')) window.__wt.sought.push(value); real.set.call(this, value); } });
    proto.play = function () { if (this.closest('.original-video')) window.__wt.played += 1; return play.call(this); };
    return true;
  };
  const rows = () => S.$$('.list-pane [data-row=article]');
  // 跟着放到哪亮（待定第 177 张）：那段视频只有 3 秒，拨到第 15 秒会被截在结尾。盖着的那个视频照最后拨到的那一秒报时间、算放过，报一声
  const tick = () => { const v = overlay().querySelector('video');
    Object.defineProperty(v, 'currentTime', { configurable: true, get: () => window.__wt.sought.at(-1) ?? 0, set: (x) => { window.__wt.sought.push(x); } });
    Object.defineProperty(v, 'played', { configurable: true, get: () => ({ length: 1 }) });
    v.dispatchEvent(new Event('timeupdate')); return true; };
  const lit = () => [...(card()?.querySelectorAll('.vt-seg[data-now]') ?? [])].map((one) => one.querySelector('.vt-at')?.textContent);
  return { frame, ready, opened, row, caps, labels, note, rowButton, card, lines, time, overlay, wrapper, covers, inView, spy, rows, tick, lit };
})();
// 每篇原版里都摆两段视频：第一段是假原版里那一段（wxv_4800000000000000001），第二段假原版里没有
for (const one of window.__fakeShell.items.filter((item) => item.source === 'wechat')) {
  window.__fakeShell.articles.set(one.id, { videos: [
    { video: 'wxv_4800000000000000001', file: '3.mp4', number: 1, transcript: null },
    { video: 'wxv_4800000000000000002', file: '4.mp4', number: 2, transcript: null }] });
}
window.__shell.sampleClip().then((src) => { window.__fakeShell.wechatVideo.src = src; window.__wtClip = src; });
true
JS
)" >/dev/null
W=window.__wt
plan=window.__fakeShell.video.transcribe
expect "拿到了一小段能放的视频（检查自己的准备）" "typeof window.__wtClip === 'string'"
expect "侧栏里公众号那一行出来了（检查自己的准备）" "!!document.querySelector('.sb-nav [data-source=\"wechat\"]')"
ab eval "document.querySelector('.sb-nav [data-source=\"wechat\"]').click(); true" >/dev/null
expect "点开公众号：第一篇打开，原版装好了（检查自己的准备）" "$W.ready() && $W.opened() > 0"
expect "没设好转文字的服务：原版下面 himind 信息最后一行「视频文字」，还没转过的不出胶囊，写差什么、带「打开设置」（防：公众号文章里的视频看不出能转文字）" \
  "$W.row()?.querySelector('.item-info-k')?.textContent === '视频文字' && $W.row() === $W.row().parentElement.lastElementChild \
   && $W.caps().length === 0 && $W.note() === '请先在设置中选择识别方式' && !!$W.rowButton('打开设置')"
ab eval "window.__wtFirst = $W.opened(); \
  Object.assign(window.__fakeShell.settings.transcribe, { engine: 'online', url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-good' }); \
  $W.rows()[1].click(); true" >/dev/null
expect "先点开第二篇（检查自己的准备）" "$W.ready() && $W.opened() !== window.__wtFirst"
ab eval "$W.rows()[0].click(); true" >/dev/null
expect "设好了再打开第一篇：两段视频各一颗，标第几个，照原版里的先后（防：几段视频分不出是哪段）" \
  "$W.ready() && $W.opened() === window.__wtFirst && JSON.stringify($W.labels()) === JSON.stringify(['视频 1 · 转写', '视频 2 · 转写'])"
ab eval "Object.assign($plan, { wait: 300, held: false }); $W.caps()[0].click(); true" >/dev/null
expect "点「视频 1 · 转写」：叫后台转这一篇的 3.mp4，转好了胶囊写「视频 1」，第二段照旧（防：点了转的是别的视频；转完详情不跟着变）" \
  "JSON.stringify($plan.asked.at(-1)) === JSON.stringify({ id: window.__wtFirst, file: '3.mp4' }) \
   && JSON.stringify($W.labels()) === JSON.stringify(['视频 1', '视频 2 · 转写'])"
ab eval "$W.caps()[0].click(); true" >/dev/null
expect "点「视频 1」：这一行下面展开卡片，整份五句（防：转好了看不到字）" "!!$W.card() && $W.lines().length === 5"
check "还没放视频：原版上没有盖播放器（检查自己的准备）" "!$W.overlay()"
check "还没放过：卡片里没有一句亮" "$W.lit().length === 0"
ab eval "$W.spy(); $W.time('00:15').click(); true" >/dev/null
expect "点「00:15」：在原版里那一段上盖播放器、滚到眼前、从第 15 秒放（防：点了时间没反应，或者从头放）" \
  "$W.covers() && $W.inView() && $W.overlay().querySelector('video')?.src === window.__wtClip && window.__wt.sought.at(-1) === 15 \
   && $W.overlay().querySelector('.player[data-started]') !== null"
check "问过后台是哪一篇哪一段（和在原版里点视频一样，下载、导出照它）" \
  "JSON.stringify(window.__fakeShell.wechatVideo.asked.at(-1)) === JSON.stringify({ id: window.__wtFirst, video: 'wxv_4800000000000000001' })"
ab eval "$W.tick()" >/dev/null
expect "放起来以后卡片里「00:15」那一句亮，只亮它（防：公众号原版里的视频放着，文字稿不跟着亮，推文、视频详情里都亮）" \
  "JSON.stringify($W.lit()) === JSON.stringify(['00:15'])"
ab eval "window.__wtPlays = window.__wt.played; $W.time('00:07').click(); true" >/dev/null
expect "正放着再点「00:07」：跳到第 7.5 秒接着放，播放器还是那一个（防：只有第一回点有用）" \
  "window.__wt.sought.at(-1) === 7.5 && window.__wt.played > window.__wtPlays && $W.covers()"
ab eval "$W.overlay().querySelector('video').dispatchEvent(new Event('seeked')); true" >/dev/null
expect "亮的那一句跟着跳到「00:07」（防：只亮第一回放到的那一句）" "JSON.stringify($W.lit()) === JSON.stringify(['00:07'])"
ab eval "$W.overlay().querySelector('video').dispatchEvent(new Event('error')); true" >/dev/null
expect "放到一半出错：拿掉播放器（检查自己的准备）" "!$W.overlay()"
ab eval "window.__wtSought = window.__wt.sought.length; $W.wrapper().click(); true" >/dev/null
expect "再在原版里直接点这段视频：盖上播放器放起来" "$W.covers() && $W.overlay().querySelector('.player[data-started]') !== null"
check "从头放，不跳到上回点的那一秒（防：点时间的那一秒一直粘着，以后在原版里点视频都从那儿开始）" "window.__wt.sought.length === window.__wtSought"
no_page_errors "公众号视频文字"
