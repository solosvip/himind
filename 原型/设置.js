/* PROTOTYPE — 设置：照 macOS「系统设置」的做法——左边是分页，右边一组组的卡片；说明写在卡片下方；「添加…」在卡片最后一行。
   七个分页：AI 模型、本地模型、本地处理、图片、备份、浏览器插件、资料库。改动只在内存里，刷新复原 */
(function () {
  const { h, put, go, toast, menu, sheet } = window.HM;
  const TABS = [
    ['AI 模型', 'spark', '翻译整理、生成阅读页面、编译知识库条目会用到这些模型。', '模型 接口 openai claude gemini freetoken 密钥 钥匙串 功能分配 翻译 编译 测试'],
    ['本地模型', 'chip', '语义搜索和语音识别，只在你的电脑上运行，内容不会发给任何人。', '语义搜索 向量 语音识别 下载 qwen 模型 删除 释放空间'],
    ['本地处理', 'sort', '比较费电脑的活攒到夜里做，白天用电脑不卡、风扇不吵。', '队列 夜里 插电 慢速 内存 睡眠 风扇 现在开始'],
    ['图片', 'doc', '图片保持原尺寸保存成 WebP，压缩程度你来定。', '压缩 webp 清晰 空间 无损 原图'],
    ['备份', 'cloud', '加密后备份到云盘、NAS 或移动硬盘，随时能还原。', '备份 还原 阿里云 腾讯云 nas 硬盘 密码 历史版本 恢复演练'],
    ['浏览器插件', 'globe', '插件「保存一切」负责把你正在看的内容存进来。', '插件 chrome 保存 评论区 X 推特 公众号 小红书'],
    ['资料库', 'folder', '所有收藏都在一个普通文件夹里，看得见、拷得走。', '位置 访达 空间 存储 文件夹 搬家'],
  ];
  const st = {
    models: [{ id: 'm1', name: 'Gemini 轻量', url: 'https://openrouter.ai/api/v1', model: 'google/gemini-2.5-flash-lite' }, { id: 'm2', name: 'Claude（强）', url: 'https://api.anthropic.com/v1', model: 'claude-opus-5-5' }, { id: 'm3', name: 'Freetoken 免费', url: 'http://127.0.0.1:8317/v1', model: 'auto' }],
    assign: { 推文翻译整理: 'm1', 公众号整理: 'm3', 视频文字稿整理: 'm1', 生成阅读页面: 'm2', 进知识库编译: 'm2' },
    semantic: false, semP: 0, semPaused: false, asr: false, asrP: 0, asrPaused: false, quality: 80,
    q: { mode: '只在夜里', from: '23:00', to: '08:00', plug: true, slow: false, done: 18240, total: 52000, run: false },
    backups: [{ type: '阿里云 OSS', name: '我的阿里云', last: '今天 03:12' }, { type: 'NAS（SMB）', name: '家里的 NAS', last: '昨天 22:40' }],
    freq: '电脑空闲时', bplug: true, backing: 0, ext: { button: true, comments: true },
  };
  window.HMSettings = st;
  const ASSIGN_DESC = { 推文翻译整理: '把外文推文翻成中文、理出要点', 公众号整理: '去掉广告和排版噪音，只留正文', 视频文字稿整理: '把语音识别出的文字分段、加标点', 生成阅读页面: '按你的页面规范生成好读的版面', 进知识库编译: '把一条内容编译成知识库条目' };

  // —— 小部件
  let view = null;
  const draw = () => { if (!view || !view.box.isConnected) return; const y = view.el.scrollTop; put(view.box, PAGES[view.tab]()); view.el.scrollTop = y; };
  const visible = tab => view && view.box.isConnected && view.tab === tab;
  const sw = (on, fn, label) => {
    const b = h('button', { class: 'switch' + (on ? ' on' : ''), role: 'switch', 'aria-checked': String(on), 'aria-label': label || '', onclick: () => {
      const v = !b.classList.contains('on'); if (fn(v) === false) return;
      b.classList.toggle('on', v); b.setAttribute('aria-checked', String(v));
    } }, h('i'));
    return b;
  };
  const row = (label, desc, ...ctrl) => h('div', { class: 'set-row' }, h('div', { class: 'set-text' }, h('div', { class: 'set-label' }, label), desc ? h('div', { class: 'set-desc' }, desc) : null), ctrl);
  const group = (title, kids, foot, extra) => h('section', { class: 'set-group' },
    title || extra ? h('div', { class: 'set-group-h' }, h('span', { class: 'grow' }, title || ''), extra) : null,
    h('div', { class: 'set-card' }, kids), foot ? h('p', { class: 'set-foot' }, foot) : null);
  const hero = tab => { const [name, ic, desc] = TABS.find(t => t[0] === tab); return h('div', { class: 'set-hero' }, h('span', { class: 'set-tile' }, icon(ic, 22)), h('div', {}, h('div', { class: 'set-hero-t' }, name), h('div', { class: 'set-hero-d' }, desc))); };
  // 弹出按钮：宽度随内容，点开是菜单，当前项打勾
  function popup(val, opts, fn) {
    const labelOf = v => { const o = opts.find(o => (o.value || o) === v); return o ? (o.label || o) : v; };
    const label = h('span', {}, labelOf(val));
    const b = h('button', { class: 'select set-popup', onclick: () => menu(b, opts.map(o => ({ label: o.label || o, checked: (o.value || o) === val, onClick: () => { val = o.value || o; label.textContent = labelOf(val); fn(val); } })), { width: Math.max(180, b.offsetWidth + 28), align: 'end' }) }, label, icon('updown', 12));
    return b;
  }
  const addRow = (label, fn) => h('button', { class: 'set-add', onclick: fn }, h('span', { class: 'set-add-ic' }, icon('plus', 12)), label);
  const bar = (p, cls = '') => h('div', { class: 'set-bar ' + cls }, h('i', { style: { width: p + '%' } }));
  const seg = (val, opts, fn) => { const s = SH.segmented(opts.map(o => [o, o]), val, fn); s.classList.add('set-seg'); return s; };
  const more = (items, w = 190) => h('button', { class: 'icon-btn sm', title: '更多', onclick: e => menu(e.currentTarget, items, { width: w, align: 'end' }) }, icon('more', 16));
  // 「测试」按钮：悬停这一行才出现；点了原地转圈，再显示结果
  const testBtn = (ok, fail) => {
    const b = h('button', { class: 'btn sm set-test', onclick: e => {
      e.stopPropagation(); b.disabled = true; put(b, h('span', { class: 'spin' }));
      setTimeout(() => { b.classList.add('done'); put(b, icon('check', 13), ok); setTimeout(() => { b.disabled = false; b.classList.remove('done'); put(b, '测试'); }, 2200); }, 900);
    } }, '测试');
    return b;
  };
  const field = (label, attrs = {}) => h('label', { class: 'set-form-row' }, h('span', {}, label), h('input', { class: 'input', ...attrs }));

  // —— AI 模型
  function editModel(m) {
    const isNew = !m; m = m || { id: 'm' + Date.now(), name: '', url: '', model: '' };
    const f = { name: h('input', { class: 'input', value: m.name, placeholder: '比如：Claude（强）' }), url: h('input', { class: 'input', value: m.url, placeholder: 'https://…/v1' }), model: h('input', { class: 'input', value: m.model, placeholder: '比如：claude-opus-5-5' }), key: h('input', { class: 'input', type: 'password', placeholder: isNew ? '保存在系统钥匙串里' : '已保存在钥匙串里，不改就留空' }) };
    const s = sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, isNew ? '添加模型' : `编辑「${m.name}」`)),
      h('div', { class: 'sheet-body' }, h('p', { class: 'set-sheet-lead' }, '接口是 OpenAI 通用格式的都能填进来：OpenRouter、Anthropic、本机的 Freetoken 都行。'),
        h('div', { class: 'set-form' }, [['名称', f.name], ['接口地址', f.url], ['模型名', f.model], ['密钥', f.key]].map(([l, i]) => h('label', { class: 'set-form-row' }, h('span', {}, l), i)))),
      h('div', { class: 'sheet-foot' }, testBtn('能用 · 0.8 秒'), h('span', { class: 'grow' }), h('button', { class: 'btn', onclick: () => s.close() }, '取消'),
        h('button', { class: 'btn primary', onclick: () => { m.name = f.name.value.trim() || '新模型'; m.url = f.url.value.trim(); m.model = f.model.value.trim(); if (isNew) st.models.push(m); s.close(); draw(); toast(isNew ? `已添加「${m.name}」` : '已保存'); } }, isNew ? '添加' : '保存'))], { width: 520 });
    setTimeout(() => f.name.focus(), 60);
  }
  function ai() {
    return [hero('AI 模型'),
      group('模型列表', [st.models.map(m => row(m.name, h('span', { class: 'set-mono' }, `${m.model} · ${m.url}`), testBtn('能用 · 0.8 秒'),
        more([{ label: '编辑…', onClick: () => editModel(m) }, { label: '复制一份', onClick: () => { st.models.push({ ...m, id: 'm' + Date.now(), name: m.name + ' 副本' }); draw(); } }, { sep: true }, { label: '删除', danger: true, onClick: () => { st.models = st.models.filter(x => x !== m); draw(); } }], 160))),
        addRow('添加模型…', () => editModel(null))],
        '密钥存在系统的钥匙串里，不会写进资料库，也不会跟着备份出去。'),
      group('功能分配', Object.keys(st.assign).map(k => row(k, ASSIGN_DESC[k], popup(st.assign[k], st.models.map(m => ({ value: m.id, label: m.name })), v => { st.assign[k] = v; }))),
        '要求高的（编译知识库、生成页面）用强模型，例行的用便宜或免费的。')];
  }

  // —— 本地模型：打开前先说清楚要下多少、放哪、从哪下，确认了才开始
  const MODELS = {
    semantic: { pk: 'semP', title: '语义搜索', size: '5.6GB', mem: '处理时约占 5～6GB 内存，默认夜里处理',
      pros: ['用一句模糊的回忆就能搜到，比如「我记得存过一篇讲……的」', '中文能搜到英文原文', '描述图片的样子就能搜到那张图', '能搜到视频里说过的话'], cons: ['用关键词搜索，要打出内容里出现过的字词', '不能按图片的样子搜', '其余功能都不受影响'],
      parts: [['运行环境（Python）', '0.4GB'], ['PyTorch', '1.0GB'], ['Qwen3-VL-Embedding-2B 模型', '4.2GB']], mins: 8 },
    asr: { pk: 'asrP', title: '本地语音识别', size: '1.5GB', mem: '识别视频时约占 2GB 内存',
      pros: ['视频里说的话转成带时间的文字稿', '转完视频文件自动删除，只留文字'], cons: ['视频只保存标题和简介'], parts: [['中文语音识别模型', '1.5GB']], mins: 3 },
  };
  const timers = {};
  function startDl(key) {
    const M = MODELS[key];
    if (timers[key]) return;
    timers[key] = setInterval(() => {
      if (!st[key] || st[key + 'Paused']) return;
      st[M.pk] = Math.min(100, st[M.pk] + 4);
      document.querySelectorAll(`[data-dl="${key}"]`).forEach(el => { const i = el.querySelector('.set-bar i'); if (i) i.style.width = st[M.pk] + '%'; const t = el.querySelector('.set-dl-t'); if (t) t.textContent = dlText(key); });
      if (st[M.pk] >= 100) { clearInterval(timers[key]); timers[key] = null; toast(`${M.title}已开启`); if (visible('本地模型')) draw(); }
    }, 300);
  }
  function dlText(key) {
    const M = MODELS[key], p = st[M.pk];
    const k = Math.min(M.parts.length - 1, Math.floor(p / (100 / M.parts.length)));
    return `正在下载 ${M.parts[k][0]} · ${p}% · 断了能接着下`;
  }
  function confirmDownload(key) {
    const M = MODELS[key];
    const info = [['放在哪里', '~/资源库/Application Support/himind/模型（只放模型，不放你的资料）'], ['从哪里下', '魔搭社区（ModelScope），国内下载快'], ['大概多久', `100M 宽带约 ${M.mins} 分钟，断了能接着下`], ['占多少地方', `硬盘 ${M.size}；${M.mem}`], ['随时可删', '关掉以后可以一键删除，把空间要回来']];
    const s = sheet([h('div', { class: 'sheet-head' }, h('span', { class: 'set-tile sm' }, icon('chip', 18)), h('div', { class: 'sheet-title' }, `打开${M.title}`)),
      h('div', { class: 'sheet-body' }, h('p', { class: 'set-sheet-lead' }, `要先把下面这些下载到这台电脑上，一共约 ${M.size}。下载完就能用。`),
        h('div', { class: 'set-card' }, M.parts.map(([n, sz]) => row(n, null, h('span', { class: 'set-val' }, sz)))),
        h('dl', { class: 'set-facts' }, info.map(([k, v]) => [h('dt', {}, k), h('dd', {}, v)]))),
      h('div', { class: 'sheet-foot' }, h('button', { class: 'btn', onclick: () => s.close() }, '先不用'),
        h('button', { class: 'btn primary', onclick: () => { s.close(); st[key] = true; st[key + 'Paused'] = false; st[M.pk] = st[M.pk] || 0; startDl(key); draw(); } }, `下载 ${M.size} 并打开`))], { width: 520 });
  }
  function modelBlock(key) {
    const M = MODELS[key], p = st[M.pk], on = st[key], done = p >= 100;
    const s = sw(on && !st[key + 'Paused'], v => {
      if (v && !done && !p) { confirmDownload(key); return false; }
      st[key] = v; st[key + 'Paused'] = !v && !done && p > 0;
      if (v && !done) startDl(key);
      if (v && done) toast(`${M.title}已开启`);
      setTimeout(draw, 160);
    }, M.title);
    const dling = !done && (on || p > 0);
    const status = done ? (on ? `已开启 · 占用 ${M.size}` : `已关闭 · 模型还留着（${M.size}），再打开不用重下`) : dling ? (st[key + 'Paused'] ? `已暂停在 ${p}%，随时接着下` : '正在下载，下完自动打开') : `需要下载约 ${M.size} · ${M.mem}`;
    return group(null, [
      row(M.title, status, s),
      h('div', { class: 'set-pc' }, h('div', {}, h('div', { class: 'set-pc-t' }, '打开后'), h('ul', {}, M.pros.map(x => h('li', {}, x)))), h('div', {}, h('div', { class: 'set-pc-t' }, '不打开'), h('ul', {}, M.cons.map(x => h('li', {}, x))))),
      dling ? h('div', { class: 'set-dl', dataset: { dl: key } }, bar(p), h('div', { class: 'set-dl-row' }, h('span', { class: 'set-dl-t' }, st[key + 'Paused'] ? `已暂停 · ${p}%` : dlText(key)),
        h('button', { class: 'btn plain sm', onclick: () => { st[key + 'Paused'] = !st[key + 'Paused']; st[key] = !st[key + 'Paused']; if (st[key]) startDl(key); draw(); } }, st[key + 'Paused'] ? '继续下载' : '暂停'))) : null,
      done ? row('已下载的模型', `来源：魔搭社区 · 占用 ${M.size}`, h('button', { class: 'btn sm', onclick: () => { st[key] = false; st[M.pk] = 0; draw(); toast(`已删除，释放 ${M.size}`, { ic: 'trash' }); } }, '删除模型')) : null]);
  }
  const local = () => [hero('本地模型'), modelBlock('semantic'), modelBlock('asr'), h('p', { class: 'set-foot top' }, '只支持本地模型或者不用，不会把你的内容发到网上去算。模型放在软件自己的目录里，不进资料库、不跟着备份。')];

  // —— 本地处理
  function queue() {
    const q = st.q;
    const num = h('div', { class: 'q-num' }), sub = h('div', { class: 'set-desc' }), b = bar(0, 'big');
    const paint = () => { const p = Math.round(q.done / q.total * 100); num.textContent = `${q.done} / ${q.total}`; sub.textContent = `已完成 ${p}% · 还剩约 ${Math.max(1, Math.round((q.total - q.done) * 1.4 / 3600))} 小时${q.run ? ' · 正在处理，电脑不会睡眠' : ''}`; b.firstChild.style.width = p + '%'; };
    const btn = h('button', { class: 'btn ' + (q.run ? '' : 'primary'), onclick: () => {
      q.run = !q.run;
      if (q.run) { q._t = setInterval(() => { q.done = Math.min(q.total, q.done + 121); paint(); }, 400); toast('开始处理：期间电脑不会睡眠，屏幕可以关'); }
      else { clearInterval(q._t); toast('已暂停，下次从这里接着跑'); }
      btn.className = 'btn ' + (q.run ? '' : 'primary'); btn.textContent = q.run ? '暂停' : '现在开始'; paint();
    } }, q.run ? '暂停' : '现在开始');
    const time = row('时间段', '到点自动开始，结束时间一到就停', h('div', { class: 'set-time' }, h('input', { class: 'input', value: q.from, 'aria-label': '开始时间' }), h('span', {}, '到'), h('input', { class: 'input', value: q.to, 'aria-label': '结束时间' })));
    time.hidden = q.mode !== '只在夜里';
    paint();
    return [hero('本地处理'),
      group(null, [h('div', { class: 'q-card' }, h('div', { class: 'q-top' }, h('div', { class: 'grow' }, h('div', { class: 'set-label' }, '还没处理完的内容'), num, sub), btn), b)],
        '向量化、语音识别这类活最费电脑，按从新到旧的顺序一条一条处理；随时停下，下次从停下的地方接着跑。'),
      group('什么时候处理', [row('处理时间', null, seg(q.mode, ['只在夜里', '马上', '电脑空闲时'], v => { q.mode = v; time.hidden = v !== '只在夜里'; })), time,
        row('只在插电时处理', null, sw(q.plug, v => { q.plug = v; })), row('慢速模式', '每处理一条歇一下，风扇更安静，用时更长', sw(q.slow, v => { q.slow = v; }))],
        '处理时约占 5～6GB 内存；期间电脑不会睡眠（屏幕可以关），处理完或者到点自动恢复。')];
  }

  // —— 图片
  function image() {
    const val = h('div', { class: 'q-num sm' }), est = h('div', { class: 'set-desc' });
    const range = h('input', { type: 'range', class: 'set-range', min: 50, max: 100, value: st.quality, 'aria-label': '压缩程度' });
    const paint = () => {
      const qv = st.quality;
      val.textContent = qv >= 100 ? '无损' : qv;
      est.textContent = qv >= 100 ? '无损：和原图一模一样，占空间最多' : `每张约 ${Math.round(330 * (.25 + qv / 160))}KB（原图约 330KB）`;
      range.style.setProperty('--fill', ((qv - 50) / 50 * 100) + '%');
    };
    range.addEventListener('input', () => { st.quality = +range.value; paint(); });
    paint();
    return [hero('图片'),
      group(null, [row('压缩程度', est, val), h('div', { class: 'set-range-row' }, range, h('div', { class: 'set-range-ends' }, h('span', {}, '50 · 最省空间'), h('span', {}, '100 · 无损')))],
        '只影响以后新存的图片，已经存下的不会重新压缩。识别图片时一律用原图，不受这里影响。')];
  }

  // —— 备份
  const DEST = { '阿里云 OSS': ['地域地址（Endpoint）', 'Bucket 名称', 'AccessKey ID', 'AccessKey Secret'], '腾讯云 COS': ['地域', 'Bucket 名称', 'SecretId', 'SecretKey'], 'Cloudflare R2': ['账户 ID', 'Bucket 名称', 'Access Key', 'Secret Key'],
    '其他 S3 兼容存储': ['Endpoint', 'Bucket', 'Access Key', 'Secret Key'], 'Google Drive': [], OneDrive: [], Dropbox: [], '坚果云（WebDAV）': ['服务器地址', '账号', '应用密码'],
    '自己的服务器（SFTP）': ['服务器地址', '端口', '用户名', '密码或密钥', '存放目录'], 'NAS（SMB）': ['NAS 地址', '共享文件夹', '用户名', '密码'], 'NAS（WebDAV）': ['地址', '用户名', '密码'], 外接硬盘: ['选择硬盘上的文件夹'] };
  const destIcon = t => /NAS|硬盘|服务器/.test(t) ? 'folder' : 'cloud';
  function addDest(edit) {
    let body;
    const s = sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, edit ? `编辑「${edit.name}」` : '添加备份目的地')), (body = h('div', { class: 'sheet-body' })), h('div', { class: 'sheet-foot' })], { width: 600 });
    const foot = s.panel.querySelector('.sheet-foot');
    const pick = () => {
      put(body, h('p', { class: 'set-sheet-lead' }, '选一种存储，只需要填它要的那几项：'), h('div', { class: 'set-types' }, Object.keys(DEST).map(t => h('button', { class: 'set-type', onclick: () => form(t) }, h('span', { class: 'set-tile sm' }, icon(destIcon(t), 16)), t))));
      put(foot, h('span', { class: 'grow' }), h('button', { class: 'btn', onclick: () => s.close() }, '取消'));
    };
    const form = t => {
      const fs = DEST[t];
      put(body, h('div', { class: 'set-form-type' }, h('span', { class: 'set-tile sm' }, icon(destIcon(t), 16)), h('b', {}, t)),
        fs.length ? h('div', { class: 'set-form' }, field('名字', { value: edit ? edit.name : t, placeholder: '在列表里怎么称呼它' }), fs.map(f => field(f, { placeholder: /密|Secret|Key/.test(f) ? '保存在系统钥匙串里' : '', type: /密|Secret/.test(f) ? 'password' : 'text' })))
          : h('p', { class: 'set-sheet-lead' }, '点「登录授权」，在浏览器里登录并允许 himind 使用一个专用文件夹。'));
      put(foot, edit ? null : h('button', { class: 'btn', onclick: pick }, '换一种'), testBtn(fs.length ? '能连上，能写入' : '已授权'), h('span', { class: 'grow' }), h('button', { class: 'btn', onclick: () => s.close() }, '取消'),
        h('button', { class: 'btn primary', onclick: () => { if (!edit) st.backups.push({ type: t, name: (body.querySelector('input') || {}).value || t, last: '还没备份过' }); else edit.name = body.querySelector('input').value || edit.name; s.close(); draw(); toast(edit ? '已保存' : '已添加备份目的地'); } }, edit ? '保存' : '添加'));
    };
    edit ? form(edit.type) : pick();
  }
  function restoreDemo() {
    const L = [['核心库', '标题、来源、状态、分类、删除名单', 38, 'MB', '完成后界面就能打开'], ['向量库', '语义搜索用', 1.1, 'GB', '完成后搜索就能用'], ['内容文件', '正文、图片、阅读页面、知识库条目', 6.8, 'GB', '还没下完的内容，点开时优先下载']];
    const p = [0, 0, 0]; let paused = false;
    const box = h('div', { class: 'sheet-body' }), foot = h('div', { class: 'sheet-foot' });
    const s = sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, '从备份还原（演示）')), box, foot], { width: 560, onClose: () => clearInterval(t) });
    const paint = () => {
      put(box, h('p', { class: 'set-sheet-lead' }, '分三层还原，前一层好了就能先用，不会一下子读进一个大文件把电脑卡住。'),
        h('div', { class: 'set-card' }, L.map(([n, d, sz, u, tip], i) => h('div', { class: 'set-rst' + (p[i] >= 100 ? ' done' : '') },
          h('div', { class: 'set-rst-top' }, h('div', { class: 'grow' }, h('div', { class: 'set-label' }, `${i + 1}. ${n}`), h('div', { class: 'set-desc' }, p[i] >= 100 ? tip : d)),
            h('span', { class: 'set-val' }, p[i] >= 100 ? [icon('check', 13), '完成'] : `${(sz * p[i] / 100).toFixed(1)} / ${sz} ${u}`)), bar(p[i])))));
      put(foot, p[2] >= 100 ? h('span', { class: 'set-ok' }, icon('check', 14), '全部还原完成，逐个核对过：缺失 0 个') : null, h('span', { class: 'grow' }),
        p[2] >= 100 ? h('button', { class: 'btn primary', onclick: () => s.close() }, '好') : h('button', { class: 'btn', onclick: () => { paused = !paused; paint(); } }, paused ? '继续' : '暂停'));
    };
    paint();
    const t = setInterval(() => { if (paused) return; const i = p.findIndex(x => x < 100); if (i < 0) return clearInterval(t); p[i] = Math.min(100, p[i] + (i === 2 ? 3 : 15)); paint(); }, 280);
  }
  function versions() {
    const V = [['今天 03:12', '每天'], ['昨天 03:10', '每天'], ['10月16日 03:11', '每天'], ['10月11日', '每周'], ['9月30日', '每月']];
    const s = sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, '历史版本')),
      h('div', { class: 'sheet-body' }, h('p', { class: 'set-sheet-lead' }, '最近 7 天每天一份、4 周每周一份、12 个月每月一份；只存变化的部分，几乎不占额外空间。'),
        h('div', { class: 'set-card' }, V.map(([t, k]) => row(t, k + '保留的版本', h('button', { class: 'btn sm set-test', onclick: () => { s.close(); setTimeout(restoreDemo, 260); } }, '从这里还原'))))),
      h('div', { class: 'sheet-foot' }, h('span', { class: 'grow' }), h('button', { class: 'btn', onclick: () => s.close() }, '关闭'))], { width: 520 });
  }
  function backupNow() {
    if (st.backing) return;
    st.backing = 1; draw();
    const t = setInterval(() => {
      st.backing = Math.min(100, st.backing + 9);
      document.querySelectorAll('[data-backing] .set-bar i').forEach(i => { i.style.width = st.backing + '%'; });
      if (st.backing >= 100) { clearInterval(t); st.backing = 0; st.backups.forEach(b => { b.last = '刚刚'; }); draw(); toast('备份完成：上传了变化的 23 个文件（4.2MB）'); }
    }, 160);
  }
  function backup() {
    const head = [h('button', { class: 'btn sm', disabled: !!st.backing, onclick: backupNow }, st.backing ? [h('span', { class: 'spin' }), '正在备份'] : '立即备份'),
      more([{ label: '历史版本…', onClick: versions }, { label: '恢复演练', onClick: () => toast('恢复演练通过：随机还原 20 个文件，全部和原件一致') }, { sep: true }, { label: '从备份还原（演示）…', onClick: restoreDemo }], 200)];
    return [hero('备份'),
      group('备份目的地', [st.backups.map(b => h('div', { class: 'set-row', dataset: st.backing ? { backing: '1' } : {} },
        h('span', { class: 'set-tile sm' }, icon(destIcon(b.type), 16)),
        h('div', { class: 'set-text' }, h('div', { class: 'set-label' }, b.name), h('div', { class: 'set-desc' }, st.backing ? '正在上传变化的部分…' : `${b.type} · 上次备份 ${b.last}`), st.backing ? bar(st.backing) : null),
        testBtn('连接正常'), h('span', { class: 'set-dot ok', title: '连接正常' }),
        more([{ label: '编辑…', onClick: () => addDest(b) }, { sep: true }, { label: '移除', danger: true, onClick: () => { st.backups = st.backups.filter(x => x !== b); draw(); } }], 150))),
        addRow('添加目的地…', () => addDest(null))],
        '加密后再上传，只传新增和变化的部分。模型和缓存不备份，还原后会自动重新下载。', head),
      group('备份方式', [row('什么时候备份', null, popup(st.freq, ['电脑空闲时', '每 6 小时', '每天凌晨 3 点', '只手动'], v => { st.freq = v; })),
        row('只在插电时备份', null, sw(st.bplug, v => { st.bplug = v; })),
        row('保留多少历史', '按天、按周、按月各留一些', h('button', { class: 'btn plain sm', onclick: versions }, '查看历史版本')),
        row('备份密码', '已设置', h('button', { class: 'btn sm', onclick: () => toast('会打开修改备份密码的窗口') }, '修改…'))],
        '备份密码丢了，谁都打不开备份，包括你自己。请把它存进密码管理器。')];
  }

  // —— 浏览器插件
  const ext = () => [hero('浏览器插件'),
    group(null, [row('Chrome 插件「保存一切」', '已连接 · 版本 0.1 · 18 分钟前存过一条', h('span', { class: 'set-status' }, h('span', { class: 'set-dot ok' }), '已连接')),
      row('推文上的保存按钮', '每条推文的操作栏里多一个 himind 图标，点一下就存', sw(st.ext.button, v => { st.ext.button = v; })),
      row('保存时一起存评论区', '只存你打开时页面上已经显示出来的评论', sw(st.ext.comments, v => { st.ext.comments = v; }))],
      '插件只拿你已经打开的页面上的内容，不在后台抓取，也不碰你的账号。评论区只在你手动点「重新抓取」时更新，删除名单里的评论会跳过。'),
    group('能存哪些网站', [['X（推特）', '推文、推文串、评论区、原图'], ['Reddit', '帖子和评论，AI 翻译整理成阅读页'], ['Instagram、小红书', '图片、文字和评论区'], ['YouTube、抖音、哔哩哔哩', '标题、简介；打开语音识别后还有文字稿'], ['微信公众号', '正文和图片，阅读页面由 AI 按你的规范生成'], ['其他网页', '正文和图片；不在上面这些平台里的小众网站也算']].map(([n, d]) => row(n, d, h('span', { class: 'set-yes' }, icon('check', 14)))))];

  // —— 资料库：存储空间像系统设置里那样画一条分段的条
  function lib() {
    const parts = [['内容（正文、图片、阅读页面）', 6.8, 'a'], ['数据库', 1.2, 'b'], ['知识库', 0.012, 'c'], ['本地模型', st.semP >= 100 ? 5.6 : st.asrP >= 100 ? 1.5 : 0, 'd']];
    const total = parts.reduce((s, p) => s + p[1], 0);
    const fmt = gb => gb >= 1 ? gb.toFixed(1) + 'GB' : Math.round(gb * 1000) + 'MB';
    return [hero('资料库'),
      group(null, [row('位置', h('span', { class: 'set-mono' }, '~/himind资料库'), h('button', { class: 'btn sm', onclick: () => toast('会在访达里打开这个文件夹') }, '在访达中显示'), h('button', { class: 'btn sm', onclick: () => toast('会让你选新位置，然后整个文件夹搬过去') }, '更改…')),
        h('div', { class: 'set-store' }, h('div', { class: 'set-store-top' }, h('span', { class: 'set-label' }, '已用空间'), h('span', { class: 'set-val' }, fmt(total))),
          h('div', { class: 'set-store-bar' }, parts.filter(p => p[1] > 0).map(([n, gb, c]) => h('i', { class: 'p-' + c, title: `${n}：${fmt(gb)}`, style: { flexGrow: Math.max(gb, total * .01) } }))),
          h('div', { class: 'set-store-legend' }, parts.map(([n, gb, c]) => h('span', {}, h('i', { class: 'p-' + c }), n, h('b', {}, gb ? fmt(gb) : '未下载')))))],
        '资料库就是一个普通文件夹：每条内容一个文件夹，正文是 md 文件，可以直接交给 AI 读。换电脑时整个文件夹拷走就行。')];
  }

  const PAGES = { 'AI 模型': ai, 本地模型: local, 本地处理: queue, 图片: image, 备份: backup, 浏览器插件: ext, 资料库: lib };

  // —— 左边的分页列表：顶上一个「搜索设置」
  let scopeList = null, cur = 'AI 模型';
  window.WS.设置 = {
    noDetail: true,
    scope(el, path) {
      cur = PAGES[path[0]] ? path[0] : 'AI 模型';
      const input = h('input', { placeholder: '搜索设置' });
      scopeList = h('div', { class: 'scope-list' });
      const paint = () => {
        const k = input.value.trim().toLowerCase();
        const shown = TABS.filter(([n, , d, kw]) => !k || (n + d + kw).toLowerCase().includes(k));
        put(scopeList, shown.length ? shown.map(([n, ic]) => h('div', { class: 'scope-row' + (cur === n ? ' on' : ''), dataset: { key: n }, onclick: () => go('设置', [n]) }, h('span', { class: 'scope-lead' }, icon(ic, 16)), h('span', { class: 'scope-label' }, n)))
          : h('div', { class: 'set-scope-empty' }, `没有和「${input.value.trim()}」有关的设置`));
      };
      input.addEventListener('input', paint);
      input.addEventListener('keydown', e => { if (e.key === 'Enter') { const r = scopeList.querySelector('.scope-row'); r && r.click(); } if (e.key === 'Escape') { input.value = ''; paint(); input.blur(); } });
      put(el, h('div', { class: 'scope-top' }, h('label', { class: 'field scope-search' }, icon('search', 15), input)), scopeList);
      paint();
    },
    scopeUpdate(path) { cur = PAGES[path[0]] ? path[0] : 'AI 模型'; scopeList && scopeList.querySelectorAll('.scope-row').forEach(r => r.classList.toggle('on', r.dataset.key === cur)); },
    list(el, path, api) {
      const tab = PAGES[path[0]] ? path[0] : 'AI 模型';
      api.column({ w: 640, pad: 32 });
      api.toolbar({ t: tab, n: '' });
      api.setOrder([]);
      view = { tab, el, box: h('div', { class: 'settings' }) };
      put(el, view.box);
      draw();
    },
  };
})();
