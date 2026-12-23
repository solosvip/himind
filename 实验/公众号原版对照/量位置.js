// 量位置（对照.sh 用）：标题、作者那一行、正文里每个元素的方框；横向从正文左边算、竖向从标题顶上算，页面滚到哪都一样。
// 每个元素记 [标签名, 左, 上, 宽, 高, 在不在微信的小部件里, 是不是小部件最外面那一层, 第几层]；
// 小部件照插件的认法（整页.js 的 isWidget：标签名带连字符，或者视频播放器）。第几层给比位置.py 认谁在谁里面。
// 原版装在框里（框.html 的 himind-frame）时量框里的。
(() => {
  const frame = document.getElementById('himind-frame');
  const doc = frame?.contentDocument ?? document;
  const title = doc.getElementById('activity-name');
  const content = doc.getElementById('js_content');
  if (!title || !content) return JSON.stringify({ problem: '页面上没有标题或正文区' });
  const ox = content.getBoundingClientRect().left;
  const oy = title.getBoundingClientRect().top;
  const isWidget = (e) => e.localName.includes('-') || e.classList.contains('video_iframe');
  const inWidget = (e) => { for (let n = e; n && n !== content; n = n.parentElement) if (isWidget(n)) return true; return false; };
  const meta = doc.getElementById('meta_content');
  const all = [title, ...title.querySelectorAll('*'), ...(meta ? [meta, ...meta.querySelectorAll('*')] : []), content, ...content.querySelectorAll('*')]
    .filter((e) => !/^(script|noscript|iframe|style|link|template)$/.test(e.localName));
  const round = (v) => Math.round(v * 10) / 10;
  const depth = (e) => { let d = 0; for (let n = e; n.parentElement; n = n.parentElement) d++; return d; };
  const boxes = all.map((e) => {
    const r = e.getBoundingClientRect();
    const root = isWidget(e) && !(e.parentElement && inWidget(e.parentElement));
    return [e.localName, round(r.left - ox), round(r.top - oy), round(r.width), round(r.height), inWidget(e), root, depth(e)];
  });
  return JSON.stringify({ width: (frame?.contentWindow ?? window).innerWidth, boxes });
})()
