// 视频详情的信息行：本机视频的方图标、平台视频的圆头像都必须和第一段字同一行；标题、作者或说明很长时，后面的说明照同类信息行一样按段折行，不能把整段文字推到图标的下一行。
// 视口：1280 900
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const rect = el => el && el.getBoundingClientRect();
  const last = s => $$(`.detail-box ${s}`).pop();
  const partsWrap = meta => {
    const parts = [...meta.querySelectorAll('.meta-part')], first = rect(parts[0]);
    return parts.some(p => rect(p).top > first.top + 1);
  };
  const staysInside = meta => {
    const box = rect(meta);
    return [...meta.children].every(el => { const r = rect(el); return r.left >= box.left - 1 && r.right <= box.right + 1; });
  };
  const sameFirstLine = (lead, text) => Math.abs(rect(lead).top - rect(text).top) <= 1;

  // 1280 宽会收起侧栏；这里由跑检查.sh 设真实视口，不能只缩 .win 的 CSS 宽度，否则布局仍会按浏览器原宽计算。
  t.ok(t.detail() === 'split' && SH.win.dataset.scope === 'closed', '1280 宽：侧栏收起，视频详情仍分栏', [t.detail(), SH.win.dataset.scope]);

  // 文件名的长扩展名和很大的文件大小把元信息压到第二行；每段保持完整，折行只发生在「·」处。
  const file = '一段名字很长的本机视频，用来确认标题自然折行以后，图标旁边的元信息仍从同一行开始，而且后续说明会继续折行，不会把整段元信息推到第二行.mpeg-4-high-profile-video-container';
  S.addItems([{ ...S.item('lv01'), id: 'check-video-local-meta-wrap', file, title: file.replace(/\.[^.]+$/, ''), ext: file.split('.').pop().toUpperCase(), size: '999,999,999,999,999,999 TB', saved: '2026-10-22 10:02', read: false }]);
  await t.nav('视频', 1000); SH.open('check-video-local-meta-wrap'); await w(800);
  const local = last('.vd-meta'), icon = local.querySelector('.avatar-ic'), localFirst = local.querySelector('.meta-part');
  t.ok(rect(last('.vd-title')).height > 30 && partsWrap(local), '长文件名、说明放不下：标题和元信息都会折行，不截断也不伸出详情', { 标题高: Math.round(rect(last('.vd-title')).height), 信息高: Math.round(rect(local).height) });
  t.ok(sameFirstLine(icon, localFirst), '本机视频：方图标和元信息第一段在同一行开头', [Math.round(rect(icon).top), Math.round(rect(localFirst).top)]);
  t.ok(staysInside(local), '本机视频：折到下一行的元信息没有伸出详情', [...local.children].map(el => Math.round(rect(el).right)));

  // 平台视频也用同一条可折行的信息行：头像、作者、平台和日期不能被本机视频的规则带歪。
  S.C.ytAuthors.checkVideoLongAuthor = { name: '一个名字很长用来确保头像旁边正文能换行而不会整段掉到下一行的视频作者', pic: null, tone: 2 };
  S.addItems([{ ...S.item('y01'), id: 'check-video-platform-meta-wrap', author: 'checkVideoLongAuthor', title: '平台视频的作者和说明很长时，头像仍然和作者名的第一行排在一起', saved: '2026-10-22 10:03', read: false }]);
  await t.nav('YouTube', 1000); SH.open('check-video-platform-meta-wrap'); await w(800);
  const platform = last('.vd-meta'), avatar = platform.querySelector('.xd-av'), name = platform.querySelector('.xd-name');
  t.ok(partsWrap(platform), '平台视频：作者和说明放不下时，说明同样按段折行', Math.round(rect(platform).height));
  t.ok(sameFirstLine(avatar, name), '平台视频：圆头像和作者名第一行在同一行开头', [Math.round(rect(avatar).top), Math.round(rect(name).top)]);
  t.ok(staysInside(platform), '平台视频：折行后的作者说明没有伸出详情', [...platform.children].map(el => Math.round(rect(el).right)));
  return t.done();
})()
