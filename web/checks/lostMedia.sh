# 网页检查：不下载的图和拿不到的图（媒体下载第 01 张；browserCheck.sh 拼进来跑，自己开页：lib/viewerPage.zsh，用它的 $P 和 $S）。
# 不下载的只记原地址：列表、详情、看大图都从原网站拿来显示；原网站拿不到了（后台记着的，或者从原网站拿不来的）画白底灰字的替换图，
# 按原图的比例占位置，图片写「原图已不可访问」、视频写「原视频已不可访问」，不写「没下成」。
# 「原网站」是这次检查的本机网页服务：remote/photo.svg 拿得到，remote/missing.jpg 拿不到（404）。每个 ✓ 后面写着它防什么问题。
open_viewer
mkdir -p $site/remote
print -r -- '<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="900"><rect width="100%" height="100%" fill="#7f9bb8"/></svg>' >$site/remote/photo.svg
ab eval "window.__lost = { photo: 'http://127.0.0.1:$port/remote/photo.svg', missing: 'http://127.0.0.1:$port/remote/missing.jpg' }; true" >/dev/null
L=window.__lost
lost_cells="[...($P.rowOf($L.id)?.querySelectorAll('.tw-media-cell') ?? [])]"
# 令牌在替换图自己那一层算：列表、详情铺在纸上，纸上的次要字是另一档灰（tokens.css 里「纸往回拉过」那一条），在窗口根上算会对不上
lost_look="((cell) => { const box = cell.querySelector('.picture'); const text = cell.querySelector('.picture-lost'); if (!box || !text) return false;
  const token = (name) => { const i = document.createElement('i'); i.style.color = 'var(' + name + ')'; box.append(i); const c = getComputedStyle(i).color; i.remove(); return c; };
  return box.dataset.phase === 'lost' && getComputedStyle(box).backgroundColor === token('--c-block') && getComputedStyle(text).color === token('--c-text-2') && !cell.querySelector('img'); })"

# —— 列表：一张从原网站拿得到、一张拿不到、一张后台记着拿不到了
ab eval "$L.id = window.__fakeShell.add({ authorHandle: 'remote_pic', lead: '不下载的三张图', wire: { media: [
  { kind: 'image', width: 1600, height: 900, thumb: $L.photo }, { kind: 'image', width: 640, height: 480, thumb: $L.missing },
  { kind: 'image', width: 800, height: 600, thumb: null, gone: true } ] } }); true" >/dev/null
expect "列表里不下载的图从原网站拿来显示（防：不下载就什么都看不到）" "(() => { const img = ${lost_cells}[0]?.querySelector('img'); return !!img && img.src === $L.photo && img.complete && img.naturalWidth === 1600; })()"
expect "原网站拿不来的那张：换成白底灰字「原图已不可访问」（防：一块浅灰，以为还在下）" "$lost_cells.length === 3 && $lost_look(${lost_cells}[1]) && ${lost_cells}[1].textContent === '原图已不可访问'"
check "后台记着拿不到了的：直接画替换图，不去要" "$lost_look(${lost_cells}[2]) && ${lost_cells}[2].textContent === '原图已不可访问'"

# —— 详情：照原图比例占位，视频写「原视频已不可访问」、不画播放标记，不写「没下成」
ab eval "(() => { const f = window.__fakeShell, it = f.items.find((one) => one.id === $L.id);
  f.setDetail(it.id, { id: it.id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@remote_pic/内容.md',
    root: { id: '1', url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '不下载的几样', published_at: it.published_at, quote: [], media: [
      { kind: 'image', width: 1600, height: 900, src: $L.photo, state: 'remote' },
      { kind: 'image', width: 640, height: 480, src: $L.missing, state: 'remote' },
      { kind: 'clip', width: 480, height: 480, state: 'gone', error: '原网站上已没有此文件（404），原内容可能已被删除' },
      { kind: 'video', width: 1280, height: 720, state: 'gone', link: 'https://x.com/remote_pic/status/1/video/1' },
      { kind: 'image', width: 800, height: 600, state: 'gone', error: '原网站上已没有此文件（404），原内容可能已被删除' } ] },
    thread: [], comments: [] }); return true; })()" >/dev/null
ab eval "$P.openRow($L.id); true" >/dev/null
detail_cells="[...($P.detail()?.querySelectorAll('.tw-media-stack > .tw-media-cell') ?? [])]"
expect "详情：不下载的图从原网站显示；图片、动图都能点开看大图（待定第 42 张），拿不到了的也能（规格故事 20），视频不能" "$detail_cells.length === 5 && ${detail_cells}[0].querySelector('img')?.src === $L.photo && $P.zooms().length === 4"
expect "拿不来的、拿不到了的动图：「原图已不可访问」；视频：「原视频已不可访问」，没有播放标记（防：点了播放才发现没了）" "$lost_look(${detail_cells}[1]) && ${detail_cells}[1].textContent === '原图已不可访问' && $lost_look(${detail_cells}[2]) && ${detail_cells}[2].textContent.startsWith('原图已不可访问') && $lost_look(${detail_cells}[3]) && ${detail_cells}[3].textContent === '原视频已不可访问' && !${detail_cells}[3].querySelector('.tw-play') && $lost_look(${detail_cells}[4]) && ${detail_cells}[4].textContent === '原图已不可访问'"
check "替换图照原图的比例占位（防：拿不到的图塌成一条，下面的字往上跳）" "[[1, 640 / 480], [2, 1], [3, 1280 / 720], [4, 800 / 600]].every(([n, r]) => { const b = ${detail_cells}[n].getBoundingClientRect(); return Math.abs(b.width / b.height - r) < 0.02; })"
check "拿不到的不写「没下成」（防：红字吓人，又是原网站的事）" "!$P.detail().querySelector('.tw-media-note')"

# —— 看大图：从原网站看；导出图片时先从原网站取那张再存（待定第 42 张），只存进「下载」；拿不来的那张画替换图，不说「在资料库里」
ab eval "$P.zooms()[0].click(); true" >/dev/null
expect "看大图里也是原网站的那张，导出图片的按钮能点（防：没下进资料库的图导不了）" "!!$P.qv() && $P.img()?.src === $L.photo && !$S.\$('.qv [data-act=export]').disabled"
ab eval "window.__fakeShell.pause(); $S.\$('.qv [data-act=export]').click(); true" >/dev/null
expect "照样是 WebP、PNG 两种" "$P.heading() === '导出图片' && $P.menu().length === 2"
ab eval "$P.pick('PNG'); true" >/dev/null
expect "选了以后提示条先写「正在从原网站获取原图」（防：从原网站取要一会儿，点了像没反应）" "$P.toasts().includes('正在从原网站获取原图')"
ab eval "window.__fakeShell.resume(); true" >/dev/null
expect "下好存进「下载」：叫外框存的是原网站的那个地址，提示条换成存成了什么、带「在访达中显示」" \
  "window.__fakeShell.saves.fromSite.at(-1) === $L.photo && /^已导出到「下载」：@remote_pic .*\.png$/.test($P.last()) && !$P.toasts().includes('正在从原网站获取原图') && \
  !!$P.toastAction('在访达中显示')"
ab eval "window.__fakeShell.saves.gone.push($L.photo); $S.\$('.qv [data-act=export]').click(); true" >/dev/null
expect "又开了菜单" "$P.menu().length === 2"
ab eval "$P.pick('WebP'); true" >/dev/null
expect "导的时候原网站已经拿不到了：提示「原图已不可访问」，那张换成替换图、导出的按钮灰掉（防：点了没反应，或者一直以为还能导）" \
  "$P.last() === '原图已不可访问' && $S.\$('.qv .qv-lost')?.textContent === '原图已不可访问' && $S.\$('.qv [data-act=export]').disabled"
ab eval "window.__fakeShell.saves.gone.length = 0; true" >/dev/null
ab eval "$P.nav('r').click(); true" >/dev/null
expect "翻到拿不来的那张：白底灰字「原图已不可访问」，不说「原图在资料库里」、没有重试（防：说错了原因）" "(() => { const one = $S.\$('.qv .qv-lost'); return !!one && one.textContent === '原图已不可访问' && !$S.\$('.qv .qv-fail') && $P.count() === '2 / 4'; })()"
ab eval "$P.nav('r').click(); true" >/dev/null
expect "翻到拿不到了的动图：也是替换图，导出的按钮灰掉" "$S.\$('.qv .qv-lost')?.textContent === '原图已不可访问' && $P.count() === '3 / 4' && $S.\$('.qv [data-act=export]').disabled"
ab eval "$P.nav('r').click(); true" >/dev/null
expect "翻到原网站已经拿不到了的那张：直接是替换图、照原图比例，导出的按钮灰掉（防：点了没反应，或者翻图跳过它像少了一张）" \
  "(() => { const one = $S.\$('.qv .qv-lost');
    if (!one || one.textContent !== '原图已不可访问' || $P.count() !== '4 / 4' || !$S.\$('.qv [data-act=export]').disabled) return false;
    const b = one.getBoundingClientRect(); return Math.abs(b.width / b.height - 800 / 600) < 0.02; })()"
ab eval "$P.key('Escape'); true" >/dev/null
expect "Esc 关掉" "!$S.\$('.qv')"
no_page_errors "不下载的图和拿不到的图"
