/* PROTOTYPE — 收文件：把文件拖到窗口任何地方就收进来。拖进窗口时整个窗口蒙一层，写着松手会收到哪：视频进「视频」，PDF、MD 进「文件」，别的类型说一声收不了。
   收完跳到那个来源、打开第一个（还没收过东西的来源，侧栏里那一行这时出现）。
   真拖进来的文件只放在这次打开的页面里，不存盘、不上传；正式版是复制一份进资料库 */
(function () {
  const { h, go, toast } = window.HM;
  const kind = f => /^video\//.test(f.type) || /\.(mp4|mov|m4v|webm|mkv|avi)$/i.test(f.name) ? 'video'
    : f.type === 'application/pdf' || /\.pdf$/i.test(f.name) ? 'pdf' : /\.(md|markdown)$/i.test(f.name) ? 'md' : null;
  const size = n => n >= 1e9 ? (n / 1e9).toFixed(1) + ' GB' : n >= 1e6 ? Math.round(n / 1e6) + ' MB' : Math.max(1, Math.round(n / 1e3)) + ' KB';
  const p2 = n => String(n).padStart(2, '0');
  const stamp = d => `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())} ${p2(d.getHours())}:${p2(d.getMinutes())}`;
  const mmss = t => { t = Math.round(t); const hh = Math.floor(t / 3600), m = Math.floor(t % 3600 / 60); return hh ? `${hh}:${p2(m)}:${p2(t % 60)}` : `${m}:${p2(t % 60)}`; };

  // —— 蒙层：拖着文件进窗口时出现，离开窗口或松手就收起。页面里自己拖起来的东西（图片、文字）不算
  const veil = h('div', { class: 'drop-in', 'aria-hidden': 'true' }, h('div', { class: 'drop-in-card' }, h('span', { class: 'drop-in-ic' }, icon('download', 'xl')),
    h('div', { class: 'drop-in-t' }, '松手收进 himind'), h('div', { class: 'drop-in-s' }, '视频放进「视频」，PDF 和 MD 放进「文件」')));
  document.body.append(veil);
  let depth = 0, inner = false;
  const files = e => !inner && [...(e.dataTransfer ? e.dataTransfer.types : [])].includes('Files');
  const show = on => veil.classList.toggle('on', on);
  addEventListener('dragstart', () => { inner = true; });
  addEventListener('dragend', () => { inner = false; });
  addEventListener('dragenter', e => { if (!files(e)) return; e.preventDefault(); if (depth++ === 0) show(true); });
  addEventListener('dragleave', e => { if (!files(e)) return; if (--depth <= 0) { depth = 0; show(false); } });
  addEventListener('dragover', e => { if (!files(e)) return; e.preventDefault(); e.dataTransfer.dropEffect = 'copy'; });
  addEventListener('drop', e => { if (!files(e)) return; e.preventDefault(); depth = 0; show(false); take([...e.dataTransfer.files]); });

  let seq = 0;
  async function make(f, k) {
    const n = ++seq, saved = stamp(HM.NOW);
    const it = { id: 'drop' + n, file: f.name, title: f.name.replace(/\.[^.]+$/, ''), ext: (f.name.split('.').pop() || '').toUpperCase(), size: size(f.size), saved,
      cats: [], read: false, starred: false, trashed: false, proc: 'done', kb: null, summary: '', path: `~/himind资料库/内容/${saved.slice(0, 10)}-拖入${n}/${f.name}` };
    if (k === 'md') { it.md = await f.text(); it.summary = HM.mdSummary(it.md); return Object.assign(it, { source: 'file' }); }
    it.url = URL.createObjectURL(f);
    if (k === 'pdf') return Object.assign(it, { source: 'file' });
    // 视频：封面先用一张带文件名的深色图；时长、画面比例等浏览器读出来再补上
    Object.assign(it, { source: 'video', dur: '', transcript: [], cover: S.C.img(it.title, (n * 47) % 360, 1280, 720, true) });
    const v = document.createElement('video'); v.preload = 'metadata'; v.src = it.url;
    v.onloadedmetadata = () => { if (v.videoWidth) it.ratio = `${v.videoWidth} / ${v.videoHeight}`; if (isFinite(v.duration)) { it.dur = mmss(v.duration); S.emit('items', [it.id]); } };
    return it;
  }
  async function take(list) {
    const ok = [], bad = [];
    for (const f of list) { const k = kind(f); if (k) ok.push(await make(f, k)); else bad.push(f.name); }
    if (bad.length) toast(`「${bad[0]}」${bad.length > 1 ? `等 ${bad.length} 个` : ''}收不了：现在只收视频、PDF 和 MD`, { ic: 'info' });
    if (!ok.length) return;
    S.addItems(ok);
    const first = ok[0];
    go(S.source(first.source).n, [], { d: first.id, nav: 'root' });
    toast(ok.length > 1 ? `收进了 ${ok.length} 个文件` : `已收进「${first.file}」`, { ic: 'check' });
  }
  HM.takeFiles = take;   // 测试和以后的「添加文件…」菜单也能用
})();
