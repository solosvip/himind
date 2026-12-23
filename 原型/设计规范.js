/* PROTOTYPE — 设计规范页（第四版）：把当时的 设计方向.md（已删，git 标签 v0.1.0 里还有）和 设计令牌.css 画出来、做成能点的样子。
   数值一律现读令牌，和原型用的是同一套；在这里改强调色、放慢动效，整个原型都跟着变 */
(function () {
  const { h, put, toast, menu, sheet, go } = window.HM;
  const root = document.documentElement;
  const v = name => getComputedStyle(root).getPropertyValue(name).trim();

  // macOS「系统设置 → 外观 → 强调色」里的八种颜色
  const ACCENTS = [['蓝色', '#007AFF'], ['紫色', '#953D96'], ['粉色', '#F74F9E'], ['红色', '#E0383E'], ['橙色', '#F7821B'], ['黄色', '#FFC726'], ['绿色', '#62BA46'], ['石墨色', '#8C8C8C']];
  let accent = '#007AFF', speed = 1, native = false;
  function setAccent(hex) {
    accent = hex;
    const [r, g, b] = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16));
    const d = c => Math.round(c * .86);
    root.style.setProperty('--color-primary', hex);
    root.style.setProperty('--color-primary-hover', `rgb(${d(r)}, ${d(g)}, ${d(b)})`);
    root.style.setProperty('--color-primary-soft', `rgba(${r}, ${g}, ${b}, .12)`);
    root.style.setProperty('--color-primary-tint', `rgba(${r}, ${g}, ${b}, .08)`);
  }

  const COLORS = [
    ['--color-surface', 'surface', '正文底色：列表、详情、阅读页'], ['--color-surface-column', 'surface-column', '范围栏'], ['--color-surface-sunken', 'surface-sunken', '嵌在正文里的信息块、设置页底'], ['--color-canvas', 'canvas', '铺满窗口阅读时纸张下面的底'],
    ['--color-on-surface', 'on-surface', '正文文字'], ['--color-on-surface-variant', 'on-surface-variant', '次要信息：账号、时间、计数、说明、小标题'], ['--color-on-surface-faint', 'on-surface-faint', '占位、禁用、图标和装饰；要读的字不用它（白底上对比度只有约 2.2:1）'], ['--color-hairline', 'hairline', '发丝线，0.5 像素'],
  ];
  const STATUS = [['--color-success', 'success', '完成、连接正常'], ['--color-warning', 'warning', '提醒'], ['--color-error', 'error', '删除、失败'], ['--color-star', 'star', '标星']];
  const TYPES = [['--type-headline-lg', 'headline-lg', '知识库条目和长文标题（衬线体）', '一人公司第一年的复盘'], ['--type-headline-md', 'headline-md', '大标题、作者名', '工具箱阿木'], ['--type-headline-sm', 'headline-sm', '区块标题、文章列表标题', '普通人用 AI 做旅行规划'],
    ['--type-body-lg', 'body-lg', '详情正文', '把会议录音直接拖进去，3 分钟出纪要。'], ['--type-body-md', 'body-md', '信息流正文', '把会议录音直接拖进去，3 分钟出纪要。'], ['--type-body-sm', 'body-sm', '界面文字（macOS 标准 13）', '搜索作者或内容'],
    ['--type-label-md', 'label-md', '按钮、分组标题', '确认入库'], ['--type-label-sm', 'label-sm', '小分组标题', '收藏'], ['--type-caption', 'caption', '时间、计数、说明', '18 分钟前 · 28 条']];
  const SPACES = ['xs', 'sm', 'md', 'lg', 'xl', 'xxl', 'xxxl'];
  const RADII = [['xs', '勾选框'], ['sm', '小控件'], ['md', '按钮、输入框、列表选中块'], ['lg', '卡片、信息块'], ['xl', '推文图片'], ['window', '浮动侧栏'], ['full', '头像、胶囊按钮']];
  const MOTION = [['布局', 'layout', 'ease-layout', '详情滑出与让位、侧栏收起、卡片重排、删行后合拢', '起步柔和，不回弹'], ['控件', 'control', 'ease-control', '分段选择、开关、菜单出现、拖放落下', '带一点点回弹'],
    ['庆祝', 'celebrate', 'ease-out', '标星、放进分类、入库完成', '1 → 1.28 → 0.96 → 1'], ['换内容', 'swap', 'ease-out', '详情里换成另一条（按上下方向）', '淡出淡入，各走 12 像素'], ['悬停', 'fast', 'ease-out', '行和按钮的悬停底色', '只变颜色']];

  const sec = (id, n, title, desc, ...body) => h('section', { class: 'ds-sec', id: 'ds-' + id }, h('div', { class: 'ds-sec-head' }, h('span', { class: 'ds-n' }, n), h('h2', {}, title)), desc ? h('p', { class: 'ds-desc' }, desc) : null, body);
  const swatch = ([name, label, use]) => h('div', { class: 'ds-sw' }, h('div', { class: 'ds-sw-chip', style: { background: `var(${name})` } }), h('div', { class: 'ds-sw-name' }, label), h('div', { class: 'ds-sw-hex' }, v(name)), h('div', { class: 'ds-sw-use' }, use));

  // —— 01 颜色：强调色跟随系统
  function colors() {
    const label = h('span', { class: 'ds-accent-name' });
    const paint = () => { const a = ACCENTS.find(x => x[1] === accent); label.textContent = `${a[0]} · ${accent}`; };
    const dots = ACCENTS.map(([n, hex]) => { const b = h('button', { class: 'ds-accent' + (hex === accent ? ' on' : ''), title: n, 'aria-label': n, onclick: e => { setAccent(hex); dots.forEach(d => d.classList.toggle('on', d === e.currentTarget)); paint(); MO.celebrate(e.currentTarget); } }); b.style.setProperty('--c', hex); return b; });
    const demo = h('div', { class: 'ds-accent-demo' },
      h('button', { class: 'btn primary' }, '确认入库'), h('button', { class: 'switch on', 'aria-label': '开关', tabindex: -1 }, h('i')),
      h('span', { class: 'ds-accent-link' }, '链接文字'));
    const card = h('div', { class: 'ds-accent-card' },
      h('div', { class: 'ds-accent-top' }, h('div', { class: 'grow' }, h('div', { class: 'ds-accent-t' }, '强调色跟随系统'), h('div', { class: 'ds-accent-s' }, '正式版自动跟着「系统设置 → 外观 → 强调色」变。这里点一下，就能预览整个原型换成这个颜色的样子。')), label),
      h('div', { class: 'ds-accents' }, dots), demo);
    paint();
    return sec('color', '01', '颜色', '一个强调色，其余都是中性灰。强调色只出现在主按钮、链接、开关、勾选框、侧栏图标、菜单里指着的那一项上；未读不打点，只看侧栏的浅灰数字；列表里选中的一条垫白托盘，不用强调色；X 的链接蓝、小红书红这些来源原色只留在内容里面。',
      card, h('div', { class: 'ds-sub' }, '中性色'), h('div', { class: 'ds-swatches' }, COLORS.map(swatch)), h('div', { class: 'ds-sub' }, '状态色'), h('div', { class: 'ds-swatches' }, STATUS.map(swatch)));
  }

  // —— 04 层次与玻璃
  function glass() {
    const lines = Array.from({ length: 14 }, (_, i) => h('div', { class: 'ds-g-line', style: { width: (52 + (i * 37) % 44) + '%' } }));
    return sec('glass', '04', '层次与玻璃', '默认是平的，靠留白和发丝线分层；浮起来的只有菜单、提示条、弹出窗口和拖动中的卡片。玻璃只用在外框（侧栏、工具栏按钮、浮动按钮），正文一律不透明——玻璃压在要读的字上就伤眼睛。',
      h('div', { class: 'ds-elev' }, [['--elevation-control', '控件', '按钮、选择框'], ['--elevation-menu', '菜单', '弹出菜单、浮层'], ['--elevation-sheet', '弹出窗口', '从窗口顶部滑下来'], ['--elevation-drag', '拖动中', '跟着光标走的卡片']].map(([e, n, use]) => h('div', { class: 'ds-elev-card', style: { boxShadow: `var(${e})` } }, h('b', {}, n), h('span', {}, use)))),
      h('div', { class: 'ds-glass' },
        h('div', { class: 'ds-g-side' }, h('div', { class: 'ds-g-dots' }, h('i'), h('i'), h('i')), ['X', 'Reddit', '公众号', '小红书'].map((x, i) => h('div', { class: 'ds-g-item' + (i ? '' : ' on') }, x)), h('div', { class: 'ds-g-tag' }, '侧栏 · 玻璃')),
        h('div', { class: 'ds-g-main' },
          h('div', { class: 'ds-g-scroll' }, h('div', { class: 'ds-g-content' }, lines.slice(0, 5), h('div', { class: 'ds-g-img', style: { backgroundImage: 'url("https://picsum.photos/id/1015/800/400")' } }), lines.slice(5), lines.slice(0, 5))),
          h('div', { class: 'ds-g-edge' }),
          h('div', { class: 'ds-g-bar' }, h('span', { class: 'ds-g-cap' }, icon('sidebar', 14)), h('span', { class: 'grow' }), h('span', { class: 'ds-g-cap wide' }, h('b', {}, '全部'), h('span', {}, '未读'), h('span', {}, '星标'))),
          h('div', { class: 'ds-g-tag top' }, '工具栏按钮 · 玻璃'), h('div', { class: 'ds-g-tag body' }, '正文 · 不透明'))));
  }

  // —— 05 动效：一条规则、三种动法、可以整体放慢
  function motion() {
    // 布局：点一行，右边滑出详情，列表让位
    const det = h('div', { class: 'ds-m-detail-in' });
    const split = h('div', { class: 'ds-m-split' });
    const rows = ['会议录音 3 分钟出纪要', '黄昏街拍提示词', '一人公司第一年复盘', '免费抠图网站'].map((t, i) => h('div', { class: 'ds-m-row', onclick: () => {
      const same = split.dataset.open === String(i);
      split.dataset.open = same ? '' : String(i);
      rows.forEach((r, k) => r.classList.toggle('on', !same && k === i));
      if (!same) put(det, h('button', { class: 'ds-m-x', title: '关闭', onclick: e => { e.stopPropagation(); split.dataset.open = ''; rows.forEach(r => r.classList.remove('on')); } }, icon('close', 12)), h('b', {}, t), h('span', {}, '详情从右边滑出来，列表往左让位；点 × 或再点这一行，滑回去。'));
    } }, h('i'), h('span', {}, t)));
    put(split, h('div', { class: 'ds-m-list' }, rows), h('div', { class: 'ds-m-detail' }, det));
    // 控件：分段选择 + 开关
    const segEl = SH.segmented([['全部', '全部'], ['未读', '未读'], ['星标', '星标']], '全部', () => {});
    segEl.classList.add('ds-seg');
    const swEl = h('button', { class: 'switch on', role: 'switch', 'aria-label': '开关', onclick: () => swEl.classList.toggle('on') }, h('i'));
    // 庆祝：标星弹一下，计数翻上去
    let n = 12;
    const cnt = h('span', { class: 'ds-m-n' }, String(n));
    const star = h('button', { class: 'ds-m-star', 'aria-label': '标星', onclick: () => { const on = !star.classList.contains('on'); star.classList.toggle('on', on); put(star, icon(on ? 'starFill' : 'star', 24)); if (on) MO.celebrate(star); n += on ? 1 : -1; MO.roll(cnt, n); } }, icon('star', 24));
    const demo = (name, t, sub, body, hint) => h('div', { class: 'ds-m-card' }, h('div', { class: 'ds-m-head' }, h('b', {}, name), h('span', {}, t)), h('div', { class: 'ds-m-sub' }, sub), h('div', { class: 'ds-m-stage' }, body), h('div', { class: 'ds-m-hint' }, hint));
    const ms = k => Math.round(parseFloat(v('--t-' + k)) * speed) + ' 毫秒';
    const speedVal = h('b', { class: 'ds-speed-v' }, speed + '×');
    const table = h('div', { class: 'ds-mtable' }, MOTION.map(([nm, k, e, use, feel]) => h('div', { class: 'ds-mrow' }, h('b', {}, nm), h('span', { class: 'ds-mono', dataset: { ms: k } }, ms(k)), h('span', { class: 'ds-mono faint' }, v('--' + e).startsWith('linear(') ? '弹簧（临界阻尼）' : v('--' + e)), h('span', {}, use), h('span', { class: 'muted' }, feel))));
    const slider = h('input', { type: 'range', class: 'ds-range', min: 1, max: 10, step: 1, value: speed, 'aria-label': '整体放慢' });
    const paintSpeed = () => { speedVal.textContent = speed + '×'; slider.style.setProperty('--fill', ((speed - 1) / 9 * 100) + '%'); table.querySelectorAll('[data-ms]').forEach(x => { x.textContent = ms(x.dataset.ms); }); };
    slider.addEventListener('input', () => { speed = +slider.value; root.style.setProperty('--motion-scale', speed); paintSpeed(); });
    paintSpeed();
    return sec('motion', '05', '动效', null,
      h('div', { class: 'ds-rule' }, h('span', { class: 'ds-rule-k' }, '一条规则'), h('div', {}, h('b', {}, '位置变了、出现或消失的东西，必须动；只是颜色或文字变了的，不动。'), h('span', { class: 'muted' }, '东西是「挪过去」的，不会凭空出现、凭空消失——苹果设备上的灵动感，大部分来自这一条。'))),
      h('div', { class: 'ds-motion' },
        demo('布局', '0.46 秒 · 起步柔和不回弹', '详情滑出、列表让位、侧栏收起', split, '点一行试试'),
        demo('控件', '0.24 秒 · 带一点回弹', '分段选择的滑块、开关', h('div', { class: 'ds-m-ctl' }, segEl, swEl), '点「未读」「星标」，再点开关'),
        demo('庆祝', '0.42 秒 · 轻弹一下', '标星、放进分类、入库完成', h('div', { class: 'ds-m-cel' }, star, h('div', {}, h('div', { class: 'ds-m-l' }, '已标星'), cnt, h('span', { class: 'ds-m-l' }, ' 条'))), '点星星')),
      h('div', { class: 'ds-speed' }, h('div', { class: 'grow' }, h('b', {}, '整体放慢'), h('span', {}, '往右拖，所有动画都慢下来，方便看清每一帧；换到别的页面也一样慢，拖回 1× 就恢复。')), slider, speedVal),
      table,
      h('p', { class: 'ds-note' }, '不做的：首屏一条条错落入场、视差、超过 0.5 秒的动画、布局变化时回弹。系统打开「减少动态效果」时，所有位移和弹跳都换成淡入淡出。'));
  }

  // —— 06 外框与内容
  function frame() {
    const sw = h('button', { class: 'switch' + (native ? ' on' : ''), role: 'switch', 'aria-label': '标出系统提供的部分', onclick: () => {
      native = !native; sw.classList.toggle('on', native); document.body.classList.toggle('show-native', native);
      toast(native ? '已用橙色虚线标出正式版由系统提供的部分' : '已取消标注', { ic: native ? 'eye' : 'check' });
    } }, h('i'));
    const col = (title, sub, ic, items, cls) => h('div', { class: 'ds-frame-col ' + cls }, h('div', { class: 'ds-frame-head' }, h('span', { class: 'ds-frame-ic' }, icon(ic, 18)), h('div', {}, h('div', { class: 'ds-frame-t' }, title), h('div', { class: 'ds-frame-s' }, sub))), h('ul', {}, items.map(x => h('li', {}, x))));
    return sec('frame', '06', '外框与内容', '正式版这样分：最能让人觉得「这是苹果设备上的应用」的外框，用系统自带的部件，自动就是液态玻璃，自动跟随系统颜色和深色模式；最适合网页的内容，用网页做。原型里的外框是网页仿出来的。',
      h('div', { class: 'ds-frame-switch' }, h('div', { class: 'grow' }, h('b', {}, '在原型上标出「正式版由系统提供」的部分'), h('span', {}, '打开后，带橙色虚线框的地方，正式版里由系统来画')), sw, h('button', { class: 'btn sm', onclick: () => go(S.source('tweet').n) }, '去 X 页看看')),
      h('div', { class: 'ds-frame' },
        col('系统提供', 'Swift 原生', 'command', ['窗口，和左上角的红黄绿按钮', '侧栏（浮起来的玻璃）', '工具栏和上面的玻璃按钮', '菜单、右键菜单', '弹出窗口', '快捷键（挂在顶部的系统菜单里）'], 'native'),
        col('网页做的', 'WKWebView，和 Safari 同一个引擎', 'globe', ['推文信息流，文章、笔记、视频列表', '右侧详情', '长文阅读页、知识库条目', '作者目录、⌘K 面板', '设置页里的内容', '这一页设计规范'], 'web')));
  }

  // —— 08 组件
  function comps() {
    const seg = SH.segmented([['全部', '全部'], ['未读', '未读'], ['星标', '星标'], ['已入库', '已入库']], '全部', () => {});
    let pick = '电脑空闲时';
    const pop = h('button', { class: 'select', onclick: () => menu(pop, ['电脑空闲时', '每 6 小时', '每天凌晨 3 点', '只手动'].map(x => ({ label: x, checked: x === pick, onClick: () => { pick = x; put(pop, h('span', {}, x), icon('updown', 12)); } })), { width: 180 }) }, h('span', {}, pick), icon('updown', 12));
    const row = (k, ...c) => h('div', { class: 'ds-comp-row' }, h('span', { class: 'ds-k' }, k), h('div', { class: 'ds-comp-v' }, c));
    const toggle = on => h('button', { class: 'switch' + (on ? ' on' : ''), role: 'switch', 'aria-label': '开关', onclick: e => e.currentTarget.classList.toggle('on') }, h('i'));
    return sec('comp', '08', '组件', '同一种控件全应用只有一个样子。这里都能点。',
      h('div', { class: 'ds-comp' },
        row('按钮', h('button', { class: 'btn primary' }, '确认入库'), h('button', { class: 'btn' }, '取消'), h('button', { class: 'btn', disabled: true }, '不可用'), h('button', { class: 'btn plain' }, '文字按钮')),
        row('玻璃胶囊', SH.cap(SH.capBtn('star', '标星', b => { const on = !b.classList.contains('on'); b.classList.toggle('on', on); put(b, icon(on ? 'starFill' : 'star', 17)); if (on) MO.celebrate(b); }, { cls: 'star' }), SH.capBtn('tag', '放进分类', () => {}), SH.capBtn('book', '进知识库', () => {}), SH.capBtn('copy', '复制给 AI', () => toast('已复制文件路径，粘贴给 AI 就能读', { ic: 'copy' }))), SH.cap(SH.capBtn('more', '更多', () => {})), h('span', { class: 'ds-k2' }, '只用在工具栏和浮动按钮上')),
        row('分段选择', seg),
        row('开关', toggle(true), toggle(false)),
        row('搜索框', h('label', { class: 'field ds-field' }, icon('search', 15), h('input', { placeholder: '点一下：聚焦时白底加一条细边，没有彩色光圈' }))),
        row('弹出按钮', pop, h('span', { class: 'ds-k2' }, '宽度随内容，点开是菜单，当前项打勾')),
        row('菜单', h('button', { class: 'btn', onclick: e => menu(e.currentTarget, [{ label: '标为已读', shortcut: 'U' }, { label: '标星', shortcut: 'S', checked: true }, { label: '放进分类…', shortcut: 'T' }, { sep: true }, { label: '复制路径给 AI', shortcut: '⌘C' }, { sep: true }, { label: '移到废纸篓', shortcut: '⌘⌫', danger: true }], { width: 220 }) }, '点我打开', icon('chevronD', 12)),
          h('span', { class: 'ds-ctx', oncontextmenu: e => { e.preventDefault(); menu({ x: e.clientX, y: e.clientY }, [{ label: '打开', shortcut: '空格' }, { label: '标星', shortcut: 'S' }, { sep: true }, { label: '移到废纸篓', shortcut: '⌘⌫', danger: true }], { width: 200 }); } }, '在这里点右键')),
        row('提示条', h('button', { class: 'btn', onclick: () => toast('已复制文件路径，粘贴给 AI 就能读', { ic: 'copy' }) }, '弹一个提示'), h('span', { class: 'ds-k2' }, '浅色玻璃，出现在内容区底部正中，2 秒多自己消失')),
        row('弹出窗口', h('button', { class: 'btn', onclick: () => { const s = sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, '弹出窗口')), h('div', { class: 'sheet-body' }, h('p', { class: 'ds-sheet-p' }, '照 Mac 的做法，从窗口顶部滑下来，背后轻轻压暗；右上角没有叉，用按钮或者 Esc 关。')), h('div', { class: 'sheet-foot' }, h('button', { class: 'btn', onclick: () => s.close() }, '取消'), h('button', { class: 'btn primary', onclick: () => s.close() }, '好'))], { width: 460 }); } }, '打开看看'))));
  }

  function page() {
    return h('div', { class: 'ds' },
      h('header', { class: 'ds-hero' },
        h('div', { class: 'ds-eyebrow' }, 'himind 设计规范 · 第四版原型 · 定稿后整理成正式的 DESIGN.md'),
        h('h1', {}, '一间只属于你的安静图书馆'),
        h('p', {}, '收进来的推文、文章、笔记、视频都在这里：读得舒服、找得到、能交给 AI，精华沉淀进知识库。外框像 macOS 26 自带的应用一样精确、灵动，把舞台让给内容。'),
        h('div', { class: 'ds-principles' }, [
          ['内容是主角，界面退后', '外框用玻璃，正文不透明；全应用只有一个强调色，跟随系统。'],
          ['一切都在一个空间里', '详情从右边滑出，列表让位；东西是挪过去的，不会凭空出现或消失。'],
          ['常用操作一步到位', '行内按钮、键盘、右键、拖放、触控板轻扫，哪种顺手用哪种。'],
          ['每种内容保留母语', '推文像 X，小红书像小红书，长文像一张纸；外面是 himind 统一的框。'],
        ].map(([t, d], i) => h('div', { class: 'ds-pr' }, h('div', { class: 'ds-pr-n' }, '0' + (i + 1)), h('div', { class: 'ds-pr-t' }, t), h('div', { class: 'ds-pr-d' }, d))))),
      colors(),
      sec('type', '02', '文字', '界面文字 13 像素（macOS 标准）；信息流正文 15/24，中文需要更松的行距；知识库和长文标题用衬线体，读起来像一本书。',
        h('div', { class: 'ds-types' }, TYPES.map(([name, label, use, sample]) => h('div', { class: 'ds-type' },
          h('div', { class: 'ds-type-meta' }, h('div', { class: 'ds-type-name' }, label), h('div', { class: 'ds-type-spec' }, v(name).split(' ').slice(0, 2).join(' ') + (/ui-serif|New York/.test(v(name)) ? ' · 衬线体' : ' · 系统字体')), h('div', { class: 'ds-type-use' }, use)),
          h('div', { class: 'ds-type-sample', style: { font: `var(${name})` } }, sample))))),
      sec('space', '03', '间距与圆角', '间距全部取 4 的倍数阶梯；圆角按元素大小递增，浮动侧栏和窗口角是同心的。',
        h('div', { class: 'ds-two' },
          h('div', { class: 'ds-spaces' }, SPACES.map(s => h('div', { class: 'ds-space' }, h('span', { class: 'ds-space-name' }, s), h('span', { class: 'ds-space-bar', style: { width: `var(--space-${s})` } }), h('span', { class: 'ds-space-v' }, v('--space-' + s))))),
          h('div', { class: 'ds-radii' }, RADII.map(([r, use]) => h('div', { class: 'ds-radius' }, h('div', { class: 'ds-radius-box', style: { borderRadius: `var(--radius-${r})` } }),
            h('div', { class: 'ds-space-name' }, r, h('span', { class: 'ds-r-v' }, v('--radius-' + r) === '9999px' ? '全圆' : v('--radius-' + r))), h('div', { class: 'ds-sw-use' }, use)))))),
      glass(),
      motion(),
      frame(),
      sec('icons', '07', '图标', '统一线条风格：线宽 1.75，圆端点圆拐角；尺寸 14 / 16 / 18 / 20。正式版外框里的图标换成系统自带的 SF Symbols。',
        h('div', { class: 'ds-icons' }, (window.ICONS || []).map(n => h('div', { class: 'ds-icon', title: n }, icon(n, 22), h('span', {}, n))))),
      comps(),
      sec('dos', '09', '要与不要', '每做完一个页面，拿这几条对照一遍。',
        h('div', { class: 'ds-dos' },
          h('div', { class: 'ds-do' }, h('div', { class: 'ds-do-t ok' }, icon('check', 14), '要'), h('ul', {}, ['常用操作一步做到：标星、分类、进知识库、复制给 AI', '位置变了、出现或消失的东西要动，而且随时能被打断', '同一层级的文字只用一种字号和颜色，对齐到同一条竖线', '悬停、按下、选中、禁用、加载、出错都做出来', '按上千条的数据量来设计，不按四五条样例', '能用留白分开就不用线，能用一条细线就不用色块'].map(x => h('li', {}, x)))),
          h('div', { class: 'ds-do' }, h('div', { class: 'ds-do-t no' }, icon('close', 14), '不要'), h('ul', {}, ['一屏出现第二个主色，彩色标签、彩色提示框满屏', '玻璃压在要读的字上', '给矩形单独一条边加彩色粗边', '用 emoji 当图标', '为了动而动：超过 0.5 秒、逐条错落入场、视差', '整页跳转打断阅读；为了「像原生」硬加彩色光圈'].map(x => h('li', {}, x)))))));
  }

  const SECTIONS = [['color', '颜色'], ['type', '文字'], ['space', '间距与圆角'], ['glass', '层次与玻璃'], ['motion', '动效'], ['frame', '外框与内容'], ['icons', '图标'], ['comp', '组件'], ['dos', '要与不要']];
  window.WS.设计 = {
    noDetail: true,
    // 侧栏中间放本页目录，点一下滚到那一节
    scope(el) {
      put(el, h('div', { class: 'scope-list' }, h('div', { class: 'scope-sec' }, h('span', { class: 'grow' }, '设计规范')),
        SECTIONS.map(([id, n], i) => h('div', { class: 'scope-row', dataset: { key: id }, onclick: () => { const sc = SH.listScroll, s = sc.querySelector('#ds-' + id); if (s) sc.scrollTo({ top: s.offsetTop - 64, behavior: MO.reduced() ? 'auto' : 'smooth' }); } },
          h('span', { class: 'scope-lead ds-toc-n' }, String(i + 1).padStart(2, '0')), h('span', { class: 'scope-label' }, n)))));
    },
    list(el, path, api) {
      api.column({ w: 1000, pad: 32 });
      api.toolbar({ t: '设计规范',
        r: api.cap(api.capBtn('toc', '跳到某一节', b => menu(b, SECTIONS.map(([id, n], i) => ({ label: `0${i + 1}　${n}`, onClick: () => { const s = el.querySelector('#ds-' + id); if (s) el.scrollTo({ top: s.offsetTop - 64, behavior: 'smooth' }); } })), { width: 200, align: 'end' }))) });
      api.setOrder([]);
      put(el, page());
    },
  };
})();
