# 网页检查：哔哩哔哩的视频下到本机（哔哩哔哩这条线第 06 张）；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S。
# 没下时是封面，点了照旧在浏览器打开，右键能下载；下载工具还没下过先问一句，取消就当没点；在下时封面上写「正在下载」；
# 没下成的在信息行下面写原因、能重试；下好了用 himind 自己的播放器放；原视频没有了只写一句。文字稿还没接（第 08 张），那一块不摆。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__bv = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$;
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const detail = () => d('.video-detail');
  const poster = () => d('.vd-poster');
  const caption = () => d('.vd-src')?.textContent ?? null;
  const missing = () => d('.vd-missing');
  const said = () => [...(missing()?.querySelectorAll('.vd-callout-t, .vd-callout-s') ?? [])].map((one) => one.textContent).join('｜');
  const rows = () => [...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')];
  const names = () => rows().map((one) => one.querySelector('.menu-name')?.textContent);
  const item = (label) => rows().find((one) => one.querySelector('.menu-name')?.textContent === label);
  const downloads = () => F().mediaFiles.asked.filter((one) => one.path === '/v1/media/download');
  const state = () => detail()?.dataset.state;
  const right = () => { const v = poster(), r = v.getBoundingClientRect();
    v.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 40 })); return true; };
  const dialog = () => document.querySelector('.confirm-backdrop:not([data-leaving]) .confirm');
  const answer = (which) => dialog().querySelector(`[data-answer=${which}]`).click();
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const links = () => F().sent.filter((one) => one.type === 'open').map((one) => one.url);
  const base = { kind: 'video', summary: '从认识刨子开始，一直做到能用的小板凳。', ratio: { width: 1920, height: 1080 }, file: '2.mp4' };
  // 照后台的样子换一份详情，再说这一条变了
  const put = (patch) => {
    F().mediaFiles.files.clear();
    F().putMedia({ ...base, id: window.__bvId, ...patch });
    F().refresh(window.__bvId, '做一张小板凳（全三集）');
    return true;
  };
  window.__bvId = F().add({ authorHandle: '虚构的木工', lead: '做一张小板凳（全三集）', wire: {
    source: 'bili', url: 'https://www.bilibili.com/video/BV1Fake00002', author_id: '900001', author_name: '虚构的木工',
    duration: '25:00', stats: { likes: 3100, replies: 12, reposts: 5, views: 88000 },
    media: [{ kind: 'video', width: 1920, height: 1080, thumb: F().picture(94, 1920, 1080) }] } });
  F().putMedia({ ...base, id: window.__bvId, state: 'remote' });
  return { card, d, detail, poster, caption, missing, said, names, item, downloads, state, right, dialog, answer, toasts, links, put };
})();
window.__shell.sampleClip().then((src) => { window.__bvClip = src; });
true
JS
)" >/dev/null
B=window.__bv
M=window.__fakeShell.mediaFiles
expect "拿到了一小段能放的视频，侧栏里有哔哩哔哩那一行（检查自己的准备）" "!!window.__bvClip && !!$S.\$('.sb-nav [data-source=\"bili\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"bili\"]').click()" >/dev/null
expect "哔哩哔哩的列表里有这一条（检查自己的准备）" "!!$B.card(window.__bvId)"
ab eval "$B.card(window.__bvId).click()" >/dev/null

# —— 没下
expect "没下到本机：播放区是封面、写「哔哩哔哩 · 在线播放」，没有「未能下载」那一块（防：没点过下载，先说失败）" \
  "$B.state() === 'remote' && !!$B.poster() && $B.caption() === '哔哩哔哩 · 在线播放' && !$B.missing()"
check "文字稿还没接，那一块整个不摆（防：出一颗点了也转不了的「转写」）" "!$B.d('.vd-trans')"
ab eval "$B.poster().click()" >/dev/null
expect "点封面：照旧在浏览器打开原视频（防：点了没反应）" "$B.links().filter((one) => one === 'https://www.bilibili.com/video/BV1Fake00002').length === 1"
ab eval "$B.right()" >/dev/null
expect "封面上右键：有「下载视频」「导出视频」（防：没有播放器时找不到怎么下）" \
  "$B.names().includes('下载视频') && $B.names().includes('导出视频') && !$B.names().includes('删除已下载的视频')"

# —— 下载工具还没下过：先问；取消当没点
ab eval "$M.askTools = true; $pace.hold('mediaFiles'); $B.item('下载视频').click()" >/dev/null
expect "工具没下过：先问「先下载视频下载工具？」，写多大、为什么（防：不问就下 80 MB；把哔哩哔哩的事说成 YouTube）" \
  "$B.dialog()?.dataset.tone === 'choice' && $B.dialog().querySelector('.confirm-title')?.textContent === '先下载视频下载工具？' \
   && /约 80 MB/.test($B.dialog().textContent) && $B.dialog().querySelector('[data-answer=yes]')?.textContent === '下载' \
   && $B.dialog().querySelector('.confirm-detail')?.textContent === '下载哔哩哔哩视频前需下载视频下载工具。只需下载一次，之后 himind 会自动更新。'"
ab eval "$B.answer('no')" >/dev/null
expect "取消：改回没下，后台一样都没开始（防：一直写着「正在下载」，其实没下）" \
  "!$B.dialog() && $B.state() === 'remote' && $B.caption() === '哔哩哔哩 · 在线播放' && $B.downloads().length === 1 && !$B.downloads()[0].tools"
ab eval "$B.right(); true" >/dev/null
expect "再右键还是「下载视频」（检查自己的准备）" "!!$B.item('下载视频')"
ab eval "$B.item('下载视频').click()" >/dev/null
expect "又问一回（防：取消过一次以后再也不问、也下不了）" "!!$B.dialog()"
ab eval "$M.fail = 1; $M.reason = '此视频需要充电或开通大会员才能观看，无法下载'; $B.answer('yes')" >/dev/null
expect "答应了：带上 tools 叫后台下这一集，封面左下写「正在下载」（防：答应了没往下走；看不出在下）" \
  "JSON.stringify($B.downloads().at(-1)) === JSON.stringify({ path: '/v1/media/download', ids: [window.__bvId], file: '2.mp4', tools: true }) \
   && $B.state() === 'pending' && $B.caption() === '正在下载' && !$B.missing()"

# —— 没下成
ab eval "$pace.release('mediaFiles')" >/dev/null
expect "没下成：提示条带着原因（防：只说失败，不知道该等还是该开会员）" "$B.toasts().includes('视频下载失败：此视频需要充电或开通大会员才能观看，无法下载')"
expect "没下成：信息行下面写着原因、有「重试」，封面照旧能点（防：提示条走了就不知道为什么放不了）" \
  "$B.state() === 'failed' && $B.said() === '视频未能下载｜此视频需要充电或开通大会员才能观看，无法下载' \
   && $B.missing().querySelector('button')?.textContent === '重试' && $B.caption() === '哔哩哔哩 · 在线播放'"
check "那一块在信息行和简介中间，离上面 16；「重试」和两行字居中对齐（防：贴着信息行、按钮歪上去）" \
  "(() => { const box = (one) => one.getBoundingClientRect(), mine = box($B.missing()), meta = box($B.d('.vd-meta')), sum = box($B.d('.vd-sum'));
    const words = box($B.missing().firstElementChild), button = box($B.missing().querySelector('button'));
    const got = [mine.top - meta.bottom, sum.top - mine.bottom, (words.top + words.bottom) / 2 - (button.top + button.bottom) / 2, mine.left - meta.left];
    return (Math.abs(got[0] - 16) < 0.6 && got[1] >= 12 && Math.abs(got[2]) <= 0.6 && Math.abs(got[3]) < 0.6) || JSON.stringify(got); })()"
ab eval "$M.fail = 0; $M.reason = null; $pace.hold('mediaFiles'); $B.missing().querySelector('button').click()" >/dev/null
expect "点「重试」：再下这一集，不再问工具，那一块收起来（防：重试没反应；每回都问）" \
  "$B.state() === 'pending' && !$B.missing() && !$B.dialog() && $B.downloads().at(-1).file === '2.mp4' && !$B.downloads().at(-1).tools"
ab eval "$pace.release('mediaFiles')" >/dev/null
expect "下好了说一声" "$B.state() === 'done' && $B.toasts().includes('已下载到资料库')"

# —— 下好了、原视频没有了
ab eval "$B.put({ state: 'done', play: window.__bvClip })" >/dev/null
expect "下好的用 himind 自己的播放器放，封面、那一块都没了（防：下到本机了还打开浏览器）" "!!$B.d('.player video') && !$B.poster() && !$B.missing()"
ab eval "$B.put({ state: 'gone' })" >/dev/null
expect "原视频没有了：只写一句，不给「重试」；封面留着，没有播放钮、不写在线播放（防：点了重试永远失败；点封面打开一个死页面）" \
  "$B.said() === '原视频已不可访问｜已保存的封面和简介不受影响。' && !$B.missing().querySelector('button') \
   && !!$B.d('.vd-poster .picture') && !$B.d('.vd-play') && $B.caption() === null && $B.poster().tagName !== 'BUTTON'"
no_page_errors "哔哩哔哩的视频"
