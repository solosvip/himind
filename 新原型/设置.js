/* PROTOTYPE — 设置：照 macOS「系统设置」和 Craft 的做法——左边是分页，右边直接是玻璃内容板上的一组组浅灰分组块；组的说明紧跟在组标题下面；「添加…」在块里最后一行。
   七个分页：AI 模型、本地模型、本地处理、备份、浏览器插件、外观、资料库（图片存多清楚也在资料库里定）。改动只在内存里，刷新复原 */
(function () {
  const { h, put, go, toast, menu, sheet } = window.HM;
  // 每页：名字、图标、一句话、搜索用的词、在侧栏哪一组（AI、资料、其他，照 Craft 分组带组名）
  const TABS = [
    ['AI 模型', 'spark', '翻译整理、生成阅读页面、编译知识库条目会用到这些模型。', '模型 接口 openai claude gemini freetoken 密钥 钥匙串 功能分配 翻译 编译 测试', 'AI'],
    ['本地模型', 'chip', '语义搜索和语音识别，只在你的电脑上运行，内容不会发给任何人。', '语义搜索 向量 语音识别 下载 qwen 模型 删除 释放空间', 'AI'],
    ['本地处理', 'moon', '比较费电脑的活攒到夜里做，白天用电脑不卡、风扇不吵。', '队列 夜里 插电 慢速 内存 睡眠 风扇 现在开始', 'AI'],
    ['资料库', 'folder', '所有收藏都在一个普通文件夹里，看得见、拷得走；图片存多清楚也在这里定。', '位置 访达 空间 存储 文件夹 搬家 图片 质量 压缩 webp 清晰 无损 原图', '资料'],
    ['浏览器插件', 'globe', '插件「保存一切」负责把你正在看的内容存进来。', '插件 chrome 保存 评论区 X 推特 公众号 小红书', '资料'],
    ['备份', 'cloud', '加密后备份到云盘、NAS 或移动硬盘，随时能还原。', '备份 还原 阿里云 腾讯云 nas 硬盘 密码 历史版本 恢复演练', '资料'],
    ['外观', 'paintbrush', '收藏和知识库铺哪种纸、纸透不透。只换底色，字和按钮不变。', '外观 颜色 纸 纸色 收藏 知识库 米灰 白 淡蓝 侧栏 透明 不透明度 背景 主题', '其他'],
  ];
  const SECS = ['AI', '资料', '其他'];
  const st = {
    models: [{ id: 'm1', name: 'Gemini 轻量', url: 'https://openrouter.ai/api/v1', model: 'google/gemini-2.5-flash-lite' }, { id: 'm2', name: 'Claude 强', url: 'https://api.anthropic.com/v1', model: 'claude-opus-5-5' }, { id: 'm3', name: 'Freetoken 免费', url: 'http://127.0.0.1:8317/v1', model: 'auto' }],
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
  // 一组：组标题下面紧跟一行灰色说明（先说清楚再给操作），右边可以放按钮；组下面的小字只留真要提醒的话（warn）；off：眼下用不上，整组变灰、点不了
  const group = (title, desc, kids, { extra, warn, off } = {}) => h('section', { class: 'set-group' + (off ? ' off' : ''), inert: !!off },
    title || desc || extra ? h('div', { class: 'set-group-h' }, h('div', { class: 'grow' }, title ? h('div', { class: 'set-group-t' }, title) : null, desc ? h('div', { class: 'set-group-d' }, desc) : null), extra) : null,
    h('div', { class: 'set-card' }, kids), warn ? h('p', { class: 'set-foot' }, warn) : null);
  // 弹出按钮：宽度随内容，点开是菜单，当前项打勾
  function popup(val, opts, fn) {
    const labelOf = v => { const o = opts.find(o => (o.value || o) === v); return o ? (o.label || o) : v; };
    const label = h('span', {}, labelOf(val));
    const b = h('button', { class: 'select set-popup', onclick: () => menu(b, opts.map(o => ({ label: o.label || o, checked: (o.value || o) === val, onClick: () => { val = o.value || o; label.textContent = labelOf(val); fn(val); } })), { width: Math.max(180, b.offsetWidth + 28), align: 'end' }) }, label, icon('updown', 'sm'));
    return b;
  }
  // 块里最后一行「＋ 添加…」：加号和上面每行的图标块同一列、一样大，字和上面的名字对齐
  const addRow = (label, fn) => h('button', { class: 'set-add', onclick: fn }, h('span', { class: 'set-tile' }, icon('plus', 'sm')), label);
  const bar = (p, cls = '') => h('div', { class: 'set-bar ' + cls }, h('i', { style: { width: p + '%' } }));
  const seg = (val, opts, fn) => { const s = SH.segmented(opts.map(o => [o, o]), val, fn); s.classList.add('set-seg'); return s; };
  const more = (items, w = 190) => h('button', { class: 'icon-btn sm', title: '更多', onclick: e => menu(e.currentTarget, items, { width: w, align: 'end' }) }, icon('more', 'md'));
  // 「测试」按钮：悬停这一行才出现；点了原地转圈，再显示结果
  const testBtn = (ok, fail) => {
    const b = h('button', { class: 'btn sm set-test', onclick: e => {
      e.stopPropagation(); b.disabled = true; put(b, h('span', { class: 'proc-dot running' }));
      setTimeout(() => { b.classList.add('done'); put(b, icon('check', 'md'), ok); setTimeout(() => { b.disabled = false; b.classList.remove('done'); put(b, '测试'); }, 2200); }, 900);
    } }, '测试');
    return b;
  };
  const field = (label, attrs = {}) => h('label', { class: 'set-form-row' }, h('span', {}, label), h('input', { class: 'input', ...attrs }));

  // —— AI 模型
  function editModel(m) {
    const isNew = !m; m = m || { id: 'm' + Date.now(), name: '', url: '', model: '' };
    const f = { name: h('input', { class: 'input', value: m.name, placeholder: '比如：Claude 强' }), url: h('input', { class: 'input', value: m.url, placeholder: 'https://…/v1' }), model: h('input', { class: 'input', value: m.model, placeholder: '比如：claude-opus-5-5' }), key: h('input', { class: 'input', type: 'password', placeholder: isNew ? '保存在系统钥匙串里' : '已保存在钥匙串里，不改就留空' }) };
    const s = sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, isNew ? '添加模型' : `编辑「${m.name}」`)),
      h('div', { class: 'sheet-body' }, h('p', { class: 'set-sheet-lead' }, '接口是 OpenAI 通用格式的都能填进来：OpenRouter、Anthropic、本机的 Freetoken 都行。密钥存在系统的钥匙串里，不会写进资料库，也不会跟着备份出去。'),
        h('div', { class: 'set-form' }, [['名称', f.name], ['接口地址', f.url], ['模型名', f.model], ['密钥', f.key]].map(([l, i]) => h('label', { class: 'set-form-row' }, h('span', {}, l), i)))),
      h('div', { class: 'sheet-foot' }, testBtn('能用 · 0.8 秒'), h('span', { class: 'grow' }), h('button', { class: 'btn', onclick: () => s.close() }, '取消'),
        h('button', { class: 'btn primary', onclick: () => { m.name = f.name.value.trim() || '新模型'; m.url = f.url.value.trim(); m.model = f.model.value.trim(); if (isNew) st.models.push(m); s.close(); draw(); toast(isNew ? `已添加「${m.name}」` : '已保存'); } }, isNew ? '添加' : '保存'))], { width: 520 });
    setTimeout(() => f.name.focus(), 60);
  }
  // 模型一行只写好认的：平台、名字、用在几项功能；模型代号和接口地址是配置，收在编辑窗口里
  const PROVIDERS = [[/openrouter/, 'OpenRouter'], [/anthropic/, 'Anthropic'], [/openai\.com/, 'OpenAI'], [/googleapis/, 'Google'], [/127\.0\.0\.1|localhost/, '本机']];
  const provider = url => { const p = PROVIDERS.find(([re]) => re.test(url)); if (p) return p[1]; try { return new URL(url).hostname; } catch (e) { return '自定义接口'; } };
  const modelTile = pv => h('span', { class: 'set-tile' }, pv === '本机' ? icon('chip', 16) : h('b', { class: 'set-tile-t' }, pv[0].toUpperCase()));
  function modelRow(m) {
    const pv = provider(m.url), n = Object.values(st.assign).filter(id => id === m.id).length;
    return h('div', { class: 'set-row' }, modelTile(pv), h('div', { class: 'set-text' }, h('div', { class: 'set-label' }, m.name), h('div', { class: 'set-desc' }, `${pv} · ${n ? `用在 ${n} 项功能` : '还没分配功能'}`)),
      testBtn('能用 · 0.8 秒'),
      more([{ label: '编辑…', onClick: () => editModel(m) }, { label: '复制一份', onClick: () => { st.models.push({ ...m, id: 'm' + Date.now(), name: m.name + ' 副本' }); draw(); } }, { sep: true }, { label: '删除', danger: true, onClick: () => { st.models = st.models.filter(x => x !== m); draw(); } }], 160));
  }
  function ai() {
    return [group('模型', '翻译整理、生成阅读页面、编译知识库条目会用到这些模型', [st.models.map(modelRow), addRow('添加模型…', () => editModel(null))]),
      group('功能分配', '要求高的（编译知识库、生成阅读页面）用强模型，例行的用便宜或免费的', Object.keys(st.assign).map(k => row(k, ASSIGN_DESC[k], popup(st.assign[k], st.models.map(m => ({ value: m.id, label: m.name })), v => { st.assign[k] = v; draw(); }))))];
  }

  // —— 本地模型：每个模型一行——图标、名字、一句话说有什么用；右边按状态是「下载」按钮、下载进度，或下完以后的开关。
  // 打开前后的对比、要下多少、放哪、从哪下都在「了解更多」的窗口里；点「下载」先弹这个窗口说清楚，确认了才开始
  const MODELS = {
    semantic: { pk: 'semP', title: '语义搜索', ic: 'search', size: '5.6 GB', mem: '处理时约占 5～6 GB 内存，默认夜里处理', use: '用一句模糊的回忆就能搜到，中文也能搜到英文原文',
      pros: ['用一句模糊的回忆就能搜到，比如「我记得存过一篇讲……的」', '中文能搜到英文原文', '描述图片的样子就能搜到那张图', '能搜到视频里说过的话'], cons: ['用关键词搜索，要打出内容里出现过的字词', '不能按图片的样子搜', '其余功能都不受影响'],
      parts: [['运行环境（Python）', '0.4 GB'], ['PyTorch', '1.0 GB'], ['Qwen3-VL-Embedding-2B 模型', '4.2 GB']], mins: 8 },
    asr: { pk: 'asrP', title: '本地语音识别', ic: 'video', size: '1.5 GB', mem: '识别视频时约占 2 GB 内存', use: '把视频里说的话转成带时间的文字稿',
      pros: ['视频里说的话转成带时间的文字稿', '转完视频文件自动删除，只留文字'], cons: ['视频只保存标题和简介'], parts: [['中文语音识别模型', '1.5 GB']], mins: 3 },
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
    if (st[key + 'Paused']) return `已暂停在 ${p}%，随时接着下`;
    const k = Math.min(M.parts.length - 1, Math.floor(p / (100 / M.parts.length)));
    return `正在下载 ${M.parts[k][0]} · ${p}% · 断了能接着下`;
  }
  // 「了解更多」和点「下载」弹的是同一个窗口：还没下载时多一段要下哪些、底下是「下载并打开」；下完了底下能删除模型
  function aboutModel(key) {
    const M = MODELS[key], done = st[M.pk] >= 100, fresh = !done && !st[M.pk];
    const info = [['放在哪里', '~/资源库/Application Support/himind/模型（只放模型，不放你的资料）'], ['从哪里下', '魔搭社区（ModelScope），国内下载快'], ['大概多久', `100M 宽带约 ${M.mins} 分钟，断了能接着下`], ['占多少地方', `硬盘 ${M.size}；${M.mem}`], ['随时可删', '关掉以后模型还留着，再打开不用重下；不想要了可以删除，把空间要回来']];
    const s = sheet([h('div', { class: 'sheet-head' }, h('span', { class: 'set-tile' }, icon(M.ic, 16)), h('div', { class: 'sheet-title' }, M.title)),
      h('div', { class: 'sheet-body' },
        h('div', { class: 'set-pc' }, h('div', {}, h('div', { class: 'set-pc-t' }, '打开后'), h('ul', {}, M.pros.map(x => h('li', {}, x)))), h('div', {}, h('div', { class: 'set-pc-t' }, '不打开'), h('ul', {}, M.cons.map(x => h('li', {}, x))))),
        fresh ? [h('p', { class: 'set-sheet-lead' }, `要先把下面这些下载到这台电脑上，一共约 ${M.size}，下载完就能用：`), h('div', { class: 'set-card' }, M.parts.map(([n, sz]) => row(n, null, h('span', { class: 'set-val' }, sz))))] : null,
        h('dl', { class: 'set-facts' }, info.map(([k, v]) => [h('dt', {}, k), h('dd', {}, v)]))),
      h('div', { class: 'sheet-foot' },
        done ? h('button', { class: 'btn danger', onclick: () => { s.close(); st[key] = false; st[M.pk] = 0; draw(); toast(`已删除${M.title}的模型，释放 ${M.size}`, { ic: 'trash' }); } }, '删除模型') : null, h('span', { class: 'grow' }),
        h('button', { class: 'btn', onclick: () => s.close() }, fresh ? '先不用' : '好'),
        fresh ? h('button', { class: 'btn primary', onclick: () => { s.close(); st[key] = true; st[key + 'Paused'] = false; startDl(key); draw(); } }, `下载 ${M.size} 并打开`) : null)], { width: 560 });
  }
  function localRow(key) {
    const M = MODELS[key], p = st[M.pk], done = p >= 100, dling = !done && (st[key] || p > 0), paused = st[key + 'Paused'];   // 刚点了下载、还是 0% 时也算在下
    const ctl = done ? sw(st[key], v => { st[key] = v; toast(`${M.title}已${v ? '开启' : '关闭'}`); }, M.title)
      : dling ? [bar(p, 'set-dl-bar'), h('button', { class: 'btn sm', onclick: () => { st[key + 'Paused'] = !paused; st[key] = paused; if (paused) startDl(key); draw(); } }, paused ? '继续' : '暂停')]
      : h('button', { class: 'btn sm', onclick: () => aboutModel(key) }, `下载 ${M.size}`);
    return h('div', { class: 'set-row', dataset: dling ? { dl: key } : {} }, h('span', { class: 'set-tile' }, icon(M.ic, 16)),
      h('div', { class: 'set-text' }, h('div', { class: 'set-label' }, M.title), h('div', { class: 'set-desc' + (dling ? ' set-dl-t' : '') }, dling ? dlText(key) : [M.use, h('button', { class: 'btn plain set-more', onclick: () => aboutModel(key) }, '了解更多')])),
      ctl);
  }
  const local = () => [group('本地模型', '只在你的电脑上运行，内容不会发到网上去算；模型放在软件自己的目录里，不进资料库、不跟着备份', [localRow('semantic'), localRow('asr')])];

  // —— 本地处理
  // 本地处理只给打开了的本地模型干活：语义搜索要建索引，语音识别要转文字稿；两个都没打开时没有活可排，只告诉去哪打开，不给「现在开始」
  const n = x => x.toLocaleString('en-US');   // 条数写「18,240」，和别处的数字一样带千位逗号
  function queue() {
    const q = st.q, jobs = [st.semantic && '语义搜索要的索引', st.asr && '视频的文字稿'].filter(Boolean);
    if (!jobs.length) return [group('处理进度', null, [row('没有要在本地处理的内容', '语义搜索和本地语音识别都没打开；打开其中一个，要处理的内容才会在这里排队', h('button', { class: 'btn sm', onclick: () => HM.go('设置', ['本地模型']) }, '去打开'))]),
      ...schedule(q, true)];
    const num = h('div', { class: 'q-num' }), sub = h('div', { class: 'set-desc' }), b = bar(0, 'big');
    const paint = () => { const p = Math.round(q.done / q.total * 100); num.textContent = `${n(q.done)} / ${n(q.total)} 条`; sub.textContent = `${p}% · 还剩 ${n(q.total - q.done)} 条，约 ${Math.max(1, Math.round((q.total - q.done) * 1.4 / 3600))} 小时${q.run ? ' · 正在处理，电脑不会睡眠' : ''}`; b.firstChild.style.width = p + '%'; };
    const btn = h('button', { class: 'btn ' + (q.run ? '' : 'primary'), onclick: () => {
      q.run = !q.run;
      if (q.run) { q._t = setInterval(() => { q.done = Math.min(q.total, q.done + 121); paint(); }, 400); toast('开始处理：期间电脑不会睡眠，屏幕可以关'); }
      else { clearInterval(q._t); toast('已暂停，下次从这里接着跑'); }
      btn.className = 'btn ' + (q.run ? '' : 'primary'); btn.textContent = q.run ? '暂停' : '现在开始'; paint();
    } }, q.run ? '暂停' : '现在开始');
    paint();
    return [group('处理进度', `这里排着的是${jobs.join('和')}：按从新到旧一条一条处理，随时停下，下次从停下的地方接着跑`, [h('div', { class: 'q-card' }, h('div', { class: 'q-top' }, h('div', { class: 'grow' }, h('div', { class: 'set-label' }, '已处理'), num, sub), btn), b)]),
      ...schedule(q)];
  }
  function schedule(q, off) {
    const time = row('时间段', '到点自动开始，结束时间一到就停', h('div', { class: 'set-time' }, h('input', { class: 'input', value: q.from, 'aria-label': '开始时间' }), h('span', {}, '到'), h('input', { class: 'input', value: q.to, 'aria-label': '结束时间' })));
    time.hidden = q.mode !== '只在夜里';
    return [group('什么时候处理', '比较费电脑的活攒到夜里做，白天用电脑不卡、风扇不吵', [row('处理时间', null, seg(q.mode, ['只在夜里', '马上', '电脑空闲时'], v => { q.mode = v; time.hidden = v !== '只在夜里'; })), time,
      row('只在插电时处理', null, sw(q.plug, v => { q.plug = v; })), row('慢速模式', '每处理一条歇一下，风扇更安静，用时更长', sw(q.slow, v => { q.slow = v; }))],
      { off, warn: '处理时约占 5～6 GB 内存，期间电脑不会睡眠（屏幕可以关），处理完或者到点自动恢复。' })];
  }

  // —— 图片质量：放在资料库那一页（那一页讲的就是占多少空间）
  function image() {
    const val = h('div', { class: 'q-num sm' }), est = h('div', { class: 'set-desc' });
    const range = h('input', { type: 'range', class: 'set-range', min: 50, max: 100, value: st.quality, 'aria-label': '图片质量' });
    const paint = () => {
      const qv = st.quality;
      val.textContent = qv >= 100 ? '无损' : qv;
      est.textContent = qv >= 100 ? '无损：和原图一模一样，占空间最多' : `每张约 ${Math.round(330 * (.25 + qv / 160))} KB（原图约 330 KB）`;
      range.style.setProperty('--fill', ((qv - 50) / 50 * 100) + '%');
    };
    range.addEventListener('input', () => { st.quality = +range.value; paint(); });
    paint();
    return group('图片', '图片保持原尺寸存成 WebP；只影响以后新存的图片，识别图片时一律用原图', [row('图片质量', est, val), h('div', { class: 'set-range-row' }, range, h('div', { class: 'set-range-ends' }, h('span', {}, '50 · 更省空间'), h('span', {}, '100 · 无损')))]);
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
      put(body, h('p', { class: 'set-sheet-lead' }, '选一种存储，只需要填它要的那几项：'), h('div', { class: 'set-types' }, Object.keys(DEST).map(t => h('button', { class: 'set-type', onclick: () => form(t) }, h('span', { class: 'set-tile' }, icon(destIcon(t), 16)), t))));
      put(foot, h('span', { class: 'grow' }), h('button', { class: 'btn', onclick: () => s.close() }, '取消'));
    };
    const form = t => {
      const fs = DEST[t];
      put(body, h('div', { class: 'set-form-type' }, h('span', { class: 'set-tile' }, icon(destIcon(t), 16)), h('b', {}, t)),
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
            h('span', { class: 'set-val' }, p[i] >= 100 ? [icon('check', 'md'), '完成'] : `${(sz * p[i] / 100).toFixed(1)} / ${sz} ${u}`)), bar(p[i])))));
      put(foot, p[2] >= 100 ? h('span', { class: 'set-ok' }, icon('check', 'md'), '全部还原完成，逐个核对过：缺失 0 个') : null, h('span', { class: 'grow' }),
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
      if (st.backing >= 100) { clearInterval(t); st.backing = 0; st.backups.forEach(b => { b.last = '刚刚'; }); draw(); toast('备份完成：上传了变化的 23 个文件（4.2 MB）'); }
    }, 160);
  }
  function backup() {
    const head = [h('button', { class: 'btn sm', disabled: !!st.backing, onclick: backupNow }, st.backing ? [h('span', { class: 'proc-dot running' }), '正在备份'] : '立即备份'),
      more([{ label: '历史版本…', onClick: versions }, { label: '恢复演练', onClick: () => toast('恢复演练通过：随机还原 20 个文件，全部和原件一致') }, { sep: true }, { label: '从备份还原（演示）…', onClick: restoreDemo }], 200)];
    return [group('备份目的地', '加密后再上传，只传新增和变化的部分；模型和缓存不备份，还原后会自动重新下载', [st.backups.map(b => h('div', { class: 'set-row', dataset: st.backing ? { backing: '1' } : {} },
        h('span', { class: 'set-tile' }, icon(destIcon(b.type), 16)),
        h('div', { class: 'set-text' }, h('div', { class: 'set-label' }, b.name), h('div', { class: 'set-desc' }, st.backing ? '正在上传变化的部分…' : `上次备份 ${b.last} · ${b.type}`), st.backing ? bar(st.backing) : null),
        testBtn('连接正常'), h('span', { class: 'set-dot ok', title: '连接正常' }),
        more([{ label: '编辑…', onClick: () => addDest(b) }, { sep: true }, { label: '移除', danger: true, onClick: () => { st.backups = st.backups.filter(x => x !== b); draw(); } }], 150))),
        addRow('添加目的地…', () => addDest(null))], { extra: head }),
      group('备份方式', null, [row('什么时候备份', null, popup(st.freq, ['电脑空闲时', '每 6 小时', '每天凌晨 3 点', '只手动'], v => { st.freq = v; })),
        row('只在插电时备份', null, sw(st.bplug, v => { st.bplug = v; })),
        row('保留多少历史', '按天、按周、按月各留一些', h('button', { class: 'btn plain sm', onclick: versions }, '查看历史版本')),
        row('备份密码', '已设置', h('button', { class: 'btn sm', onclick: () => toast('会打开修改备份密码的窗口') }, '修改…'))],
        { warn: '备份密码丢了，谁都打不开备份，包括你自己。请把它存进密码管理器。' })];
  }

  // —— 浏览器插件
  const ext = () => [group('插件', '只拿你已经打开的页面上的内容，不在后台抓取，也不碰你的账号', [row('Chrome 插件「保存一切」', '已连接 · 版本 0.1 · 18 分钟前存过一条', h('span', { class: 'set-status' }, h('span', { class: 'set-dot ok' }), '已连接')),
      row('推文上的保存按钮', '每条推文的操作栏里多一个 himind 图标，点一下就存', sw(st.ext.button, v => { st.ext.button = v; })),
      row('保存时一起存评论区', '只存页面上已经显示出来的评论，之后只在你点「重新抓取」时更新', sw(st.ext.comments, v => { st.ext.comments = v; }))]),
    group('能存哪些网站', null, [['X（推特）', '推文、推文串、评论区、原图'], ['Reddit', '帖子和评论，AI 翻译整理成阅读页'], ['Instagram、小红书', '图片、文字和评论区'], ['YouTube、抖音、哔哩哔哩', '标题、简介；打开语音识别后还有文字稿'], ['微信公众号', '正文和图片，阅读页面由 AI 按你的规范生成'], ['其他网页', '正文和图片；不在上面这些平台里的小众网站也算']].map(([n, d]) => row(n, d, h('span', { class: 'set-yes' }, icon('check', 'md')))))];

  // —— 资料库：存储空间像系统设置里那样画一条分段的条
  function lib() {
    const parts = [['内容（正文、图片、阅读页面）', 6.8, 'a'], ['数据库', 1.2, 'b'], ['知识库', 0.012, 'c'], ['本地模型', st.semP >= 100 ? 5.6 : st.asrP >= 100 ? 1.5 : 0, 'd']];
    const total = parts.reduce((s, p) => s + p[1], 0);
    const fmt = gb => gb >= 1 ? gb.toFixed(1) + ' GB' : Math.round(gb * 1000) + ' MB';
    return [group('资料库文件夹', '所有收藏都在这一个普通文件夹里：每条内容一个文件夹，正文是 md 文件，可以直接交给 AI 读；换电脑时整个拷走就行', [row('位置', h('span', { class: 'set-mono' }, '~/himind资料库'), h('button', { class: 'btn sm', onclick: () => toast('会在访达里打开这个文件夹') }, '在访达中显示'), h('button', { class: 'btn sm', onclick: () => toast('会让你选新位置，然后整个文件夹搬过去') }, '更改…')),
        h('div', { class: 'set-store' }, h('div', { class: 'set-store-top' }, h('span', { class: 'set-label' }, '已用空间'), h('span', { class: 'set-val' }, fmt(total))),
          h('div', { class: 'set-store-bar' }, parts.filter(p => p[1] > 0).map(([n, gb, c]) => h('i', { class: 'p-' + c, title: `${n}：${fmt(gb)}`, style: { flexGrow: Math.max(gb, total * .01) } }))),
          h('div', { class: 'set-store-legend' }, parts.map(([n, gb, c]) => h('span', {}, h('i', { class: 'p-' + c }), n, h('b', {}, gb ? fmt(gb) : '未下载')))))]), image()];
  }

  // —— 外观：纸，收藏和知识库共用一种（有哪几种、每种的不透明度都在 纸.js）。上面一张样张照现在的纸画，拖不透明度时跟着变；
  // 选了「透明」就没有纸，不透明度那一组用不上、整组变灰
  function look() {
    const P = window.PAPER, cur = P.current, none = P.find(cur).种 === '透明';
    const demo = h('div', { class: 'set-paper-demo', 'aria-hidden': 'true' }, h('i'), h('div', {}, h('b', {}, '字直接写在纸上'), h('span', {}, '次要的小字也要看得清：收录于 10 月 18 日')));
    const papers = P.list.map(p => {
      const on = p.名 === cur, i = h('i');
      P.paint(i, p.名);
      return h('button', { class: 'set-paper' + (on ? ' on' : ''), role: 'radio', 'aria-checked': String(on), onclick: () => { P.choose(p.名); draw(); } }, i, p.名);
    });
    const val = h('div', { class: 'q-num sm' });
    const range = h('input', { type: 'range', class: 'set-range', min: P.MIN, max: P.MAX, value: P.alpha(cur), 'aria-label': cur + '的不透明度' });
    const paint = () => {
      const a = P.alpha(cur);
      val.textContent = none ? '—' : a + '%';
      range.style.setProperty('--fill', (a - P.MIN) / (P.MAX - P.MIN) * 100 + '%');
      P.paint(demo, cur); P.paint(papers[P.list.findIndex(p => p.名 === cur)].firstChild, cur);
    };
    range.addEventListener('input', () => { P.setAlpha(cur, +range.value); paint(); });
    paint();
    return [group('纸', '收藏和知识库都铺在这张纸上：列表是纸上的一块白，详情的字直接写在纸上；只换底色，字和按钮不变', [h('div', { class: 'q-card' }, demo, h('div', { class: 'set-papers', role: 'radiogroup', 'aria-label': '纸' }, papers))]),
      group('不透明度', none ? '选了「透明」就没有纸，用不上' : `调的是「${cur}」这一种；每种纸各记各的，第一次用是默认值，调过就记住`,
        [row(none ? '透明' : cur, '拉满是整张纸，往回拉透出底下的玻璃和桌面', val), h('div', { class: 'set-range-row' }, range, h('div', { class: 'set-range-ends' }, h('span', {}, P.MIN + '% · 最透'), h('span', {}, P.MAX + '% · 不透')))], { off: none })];
  }

  const PAGES = { 'AI 模型': ai, 本地模型: local, 本地处理: queue, 备份: backup, 浏览器插件: ext, 外观: look, 资料库: lib };

  // —— 左边的分页列表：顶上一个「搜索设置」
  let scopeList = null, cur = 'AI 模型';
  window.WS.设置 = {
    noDetail: true,
    listSurface: 'glass',
    scope(el, path) {
      cur = PAGES[path[0]] ? path[0] : 'AI 模型';
      const input = h('input', { placeholder: '搜索设置' });
      scopeList = h('div', { class: 'scope-list' });
      const paint = () => {
        const k = input.value.trim().toLowerCase();
        const shown = TABS.filter(([n, , d, kw]) => !k || (n + d + kw).toLowerCase().includes(k));
        const tabRow = ([n, ic]) => h('div', { class: 'scope-row' + (cur === n ? ' on' : ''), dataset: { key: n }, onclick: () => go('设置', [n]) }, h('span', { class: 'scope-lead' }, icon(ic, 'md')), h('span', { class: 'scope-label' }, n));
        // 搜着的时候只列找到的几页，不分组
        put(scopeList, !shown.length ? h('div', { class: 'set-scope-empty' }, `没有和「${input.value.trim()}」有关的设置`)
          : k ? shown.map(tabRow) : SECS.map(g => [h('div', { class: 'scope-sec' }, g), shown.filter(t => t[4] === g).map(tabRow)]));
      };
      input.addEventListener('input', paint);
      input.addEventListener('keydown', e => { if (e.key === 'Enter') { const r = scopeList.querySelector('.scope-row'); r && r.click(); } if (e.key === 'Escape') { input.value = ''; paint(); input.blur(); } });
      put(el, h('div', { class: 'scope-top' }, h('label', { class: 'field scope-search' }, icon('search', 'md'), input)), scopeList);
      paint();
    },
    scopeUpdate(path) { cur = PAGES[path[0]] ? path[0] : 'AI 模型'; scopeList && scopeList.querySelectorAll('.scope-row').forEach(r => r.classList.toggle('on', r.dataset.key === cur)); },
    list(el, path, api) {
      const tab = PAGES[path[0]] ? path[0] : 'AI 模型';
      api.column({ w: 864, pad: 32 });
      api.toolbar({ t: tab, n: '' });
      api.setOrder([]);
      view = { tab, el, box: h('div', { class: 'settings' }) };
      put(el, view.box);
      draw();
    },
  };
})();
