// 视频播放区：左下的「YouTube · 在线播放」和右下的时长是同一种胶囊、离边都是 12（原来一个是压在渐变上的白字、离左边 16），胶囊底下不再叠渐变
(async () => {
  const t = 检查工具(), { $ } = t;
  await t.nav('YouTube', 1200);
  const pl = $('.detail-box .vd-player'), src = $('.detail-box .vd-src'), dur = $('.detail-box .vd-dur');
  const P = pl.getBoundingClientRect(), A = src.getBoundingClientRect(), B = dur.getBoundingClientRect();
  t.eq([A.left - P.left, P.right - B.right, P.bottom - A.bottom, P.bottom - B.bottom], [12, 12, 12, 12], '左下、右下的胶囊离边都是 12');
  const look = el => { const s = getComputedStyle(el); return [s.backgroundColor, s.height, s.fontSize, s.fontWeight, s.borderRadius].join(' '); };
  t.eq(look(src), look(dur), '左下的说明和右下的时长是同一种胶囊');
  t.eq(getComputedStyle(pl, '::before').content, 'none', '胶囊底下不再叠一层渐变');
  return t.done();
})()
