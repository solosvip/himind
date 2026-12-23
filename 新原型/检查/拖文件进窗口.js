// 地址：?没收过=文件#/X
// 文件拖到窗口任何地方就收进来：拖进来时整个窗口蒙一层，松手按类型归位（视频进「视频」，PDF、MD 进「文件」），别的类型说一声收不了；页面里自己拖起来的东西不算
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const dt = (...fs) => { const d = new DataTransfer(); fs.forEach(f => d.items.add(f)); return d; };
  const fire = (type, d, el = $('.list-scroll')) => el.dispatchEvent(new DragEvent(type, { dataTransfer: d, bubbles: true, cancelable: true }));
  const veil = () => $('.drop-in').classList.contains('on');
  const toasts = () => $$('.toast').map(x => x.textContent).join(' // ');

  t.ok(!t.sidebar().includes('文件'), '还没收过文件时，侧栏没有「文件」');
  const md = new File(['# 我的会议记录\n\n今天定了三件事，记在下面。\n\n## 决定\n\n- 下周一上线\n\n## 待办\n\n1. 写说明'], '会议记录 10-18.md', { type: 'text/markdown' });
  const pdf = new File(['%PDF-1.4 fake'], '合同扫描件.pdf', { type: 'application/pdf' });
  const zip = new File(['zz'], '素材包.zip', { type: 'application/zip' });
  const d = dt(md, pdf, zip);
  fire('dragenter', d); await w(250);
  t.ok(veil(), '拖着文件进窗口，整个窗口蒙一层');
  fire('dragenter', d, $('.sb')); fire('dragleave', d); await w(100);
  t.ok(veil(), '在窗口里从一处挪到另一处，蒙层不闪');
  fire('drop', d); await w(1200);
  t.ok(!veil(), '松手蒙层收起');
  t.ok(t.hash().startsWith('#/文件'), 'PDF、MD 收进「文件」，跳过去', t.hash());
  t.ok(t.sidebar().includes('文件'), '侧栏里「文件」这一行出现了');
  t.ok(toasts().includes('素材包.zip') && toasts().includes('收不了'), '收不了的类型说一声', toasts());
  t.eq(($('.detail-box .fl-title') || {}).textContent, '我的会议记录', '打开第一个：MD 用它自己的标题');
  t.eq($$('.detail-box .en-sec').length, 2, 'MD 排成阅读页（两节）');
  SH.open(S.bySource('file').find(x => x.file === '合同扫描件.pdf').id); await w(900);
  t.ok(!!$('.detail-box iframe.pdf-frame'), '真拖进来的 PDF 用系统的预览显示');

  const mov = new File([new Uint8Array(2048)], '旅行 vlog.mov', { type: 'video/quicktime' });
  const d2 = dt(mov); fire('dragenter', d2); fire('drop', d2); await w(1200);
  t.ok(t.hash().startsWith('#/视频'), '视频文件收进「视频」', t.hash());
  t.eq(($('.vc-title') || {}).textContent, '旅行 vlog', '视频卡片的标题是去掉后缀的文件名');
  t.ok(!!$('.detail-box video'), '详情里直接能播');

  document.dispatchEvent(new DragEvent('dragstart', { bubbles: true }));
  fire('dragenter', dt(new File(['x'], 'a.png', { type: 'image/png' }))); await w(200);
  t.ok(!veil(), '页面里自己拖起来的东西不出蒙层');
  document.dispatchEvent(new DragEvent('dragend', { bubbles: true }));
  return t.done();
})()
