// 地址：#/文件?d=fl07
// 拖进来的 MD 照 Obsidian 的写法排：开头属性区不显示；加粗、斜体、删除线、高亮、行内代码，段里换行；链接（网址用浏览器打开、#小标题 滑到那一节）；
// 双链（收过的点了打开那篇、没收过的淡一些）；表格（第二行定对齐）；待办（缩进是下一层）；分隔线；图片（网上的显示，笔记文件夹里的写「找不到图片」）；提示框（按类型配颜色和图标）
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const doc = () => $('.detail-box .entry');
  const bare = () => { const c = doc().cloneNode(true); c.querySelectorAll('code, pre').forEach(e => e.remove()); return c.textContent; };   // 行内代码、代码块里的记号是故意写出来的，不算
  const lastToast = () => (($$('.toast').pop() || {}).textContent || '');

  t.eq(($('.detail-box .fl-title') || {}).textContent, 'Obsidian 写法示例', '第一个 # 是标题，放在文件头上');
  t.ok(!/tags:|created:/.test(doc().textContent), '开头 --- 包起来的属性区不显示', doc().textContent.slice(0, 60));
  t.ok(['b', 'i', 's', 'mark', 'code'].every(tag => doc().querySelector(`p ${tag}`)), '一行里的加粗、斜体、删除线、高亮、行内代码都排出来');
  t.ok(!/\*\*|~~|==|\[\[|\]\]|\]\(|\[!|^\s*>/m.test(bare()), '正文里不露出 ** ~~ == [[ ]] [!类型] 这些记号', (bare().match(/.{0,16}(\*\*|~~|==|\[\[|\]\]|\]\(|\[!).{0,16}/) || [])[0]);
  t.ok(!!doc().querySelector('p br'), '同一段里换行就是换行（和 Obsidian 默认一样）');

  // 链接
  const links = $$('.detail-box .md-link'), web = links.find(a => a.textContent === 'Obsidian 帮助');
  t.ok(!!web && links.some(a => a.textContent === 'https://obsidian.md'), '[文字](网址) 和直接写的网址都是链接', links.map(a => a.textContent));
  web?.click(); await w(300);
  t.ok(/会用浏览器打开/.test(lastToast()), '点网址：用浏览器打开（原型里弹提示）', lastToast());
  links.find(a => a.textContent === '跳到表格')?.click(); await w(1000);
  const sec = $('.detail-box [id="sec-表格"]'), line = SH.detailScroll.getBoundingClientRect().top + (sec ? t.px('scroll-margin-top', sec) : 0);
  t.ok(!!sec && Math.abs(sec.getBoundingClientRect().top - line) <= 2, '点 [跳到表格](#表格)：滑到「表格」那一节，标题停在工具栏下面', sec && [Math.round(sec.getBoundingClientRect().top), Math.round(line)]);

  // 双链
  const wikis = $$('.detail-box .md-wiki'), find = s => wikis.find(a => a.textContent === s);
  t.ok(!!find('周报模板') && !find('周报模板').classList.contains('gone') && !!find('我的提示词') && !!find('还没写的想法') && find('还没写的想法').classList.contains('gone'),
    '双链：收过的是正常的链接色，没收过的淡一些；[[名字|别名]] 显示别名', wikis.map(a => a.textContent + (a.classList.contains('gone') ? '（淡）' : '')));
  find('还没写的想法')?.click(); await w(300);
  t.ok(/还没收/.test(lastToast()), '点没收过的双链：提示还没收这篇', lastToast());

  // 表格、待办、分隔线
  const table = $('.detail-box .md-table table');
  t.ok(!!table && table.querySelectorAll('thead th').length === 3 && table.querySelectorAll('tbody tr').length === 4, '表格：三列，一行表头、四行内容');
  t.eq(table?.querySelector('tbody td:nth-child(2)') && getComputedStyle(table.querySelector('tbody td:nth-child(2)')).textAlign, 'center', '表格第二列按 :---: 居中');
  const tasks = $$('.detail-box .md-task');
  t.ok(tasks.length === 5 && tasks.filter(x => x.classList.contains('done')).length === 2, '待办：五项，两项打了勾', tasks.map(x => x.className));
  t.ok(tasks.some(x => x.parentElement.closest('.md-task')), '待办缩进两格的，排在上一项下面一层');
  t.ok(!!doc().querySelector('hr'), '单独一行 --- 是一条分隔线');

  // 图片
  t.ok(!!doc().querySelector('img.md-img[src^="https://"]'), '网上的图直接显示');
  const gone = $$('.detail-box .md-img-gone').map(x => x.textContent);
  t.ok(gone.includes('找不到图片：读书脑图.png') && gone.includes('找不到图片：书页照片.jpg'), '![[图]] 和相对路径的图：写「找不到图片：文件名」', gone);

  // 提示框和引用
  const cos = $$('.detail-box .md-callout');
  t.ok(cos.length === 4 && ['tip', 'warning', 'danger'].every(k => cos.some(c => c.classList.contains(k))), '提示框：按类型配颜色', cos.map(c => c.className));
  t.ok(cos.some(c => c.querySelector('.en-callout-title')?.textContent === '笔记'), '没写标题的提示框，标题用类型的中文名', cos.map(c => c.querySelector('.en-callout-title')?.textContent));
  t.ok($$('.detail-box blockquote.en-quote').some(q => /普通引用/.test(q.textContent)), '没有 [!类型] 的还是普通引用');

  // 目录：标题 + 各节
  $('.tb-detail .cap-btn[title="目录"]')?.click(); await w(500);
  t.eq($$('.toc-pop .toc-list a').map(a => a.textContent), ['Obsidian 写法示例', '链接', '表格', '待办', '图片', '提示框'], '目录：第一项是标题，后面是各节');
  HM.closeFloat && HM.closeFloat(); await w(300);

  // 点收过的双链：打开那篇
  find('周报模板')?.click(); await w(1300);
  t.eq(t.opened(), 'fl05', '点收过的双链：打开那篇笔记');

  // 拖进来的 MD 取摘要：跳过属性区，去掉写法记号
  t.eq(HM.mdSummary('---\ntags: [a]\n---\n# 标题\n\n第一段**加粗**和[[某篇|链接]]。'), '第一段加粗和链接。', '拖进来的 MD 取一句摘要：跳过开头的属性区、去掉写法记号');

  // 原来的样例照样排
  await t.go('#/文件?d=fl04', 1300);
  t.ok($$('.detail-box .en-sec').length === 5 && !!$('.detail-box blockquote.en-quote') && !!$('.detail-box ul.en-list') && !!$('.detail-box ol.en-list') && $$('.detail-box h3').length === 3,
    '原来的样例照样排：五节、引用、列表、编号列表、三个小标题', { sec: $$('.detail-box .en-sec').length, h3: $$('.detail-box h3').length });

  // 容易排错的写法：直接交给排版，看排出来的样子
  const R = src => { const d = document.createElement('div'); d.append(HM.md(src).body); return d; };
  const rules = [
    ['Obsidian 用 Tab 缩进的三层列表，排成三层', '- a\n\t- b\n\t\t- c\n- d', d => (d.querySelector('ul > li > ul > li > ul > li') || {}).textContent === 'c' && d.querySelectorAll('.md-body > ul > li').length === 2],
    ['词中间的下划线（my_file_name）不算斜体', 'my_file_name 和 _斜体_', d => d.querySelectorAll('i').length === 1 && d.textContent.includes('my_file_name')],
    ['网址后面紧跟中文标点：标点不算进网址', '看：https://example.com/a?b=1，然后（https://x.org）。', d => [...d.querySelectorAll('.md-link')].map(x => x.textContent).join(' ') === 'https://example.com/a?b=1 https://x.org'],
    ['%% 注释 %%（一行里的、整行的、好几行的）不显示', '前面 %%悄悄话%% 后面\n\n%% 整行 %%\n\n%%\n好几行\n%%\n\n正文', d => !/悄悄话|整行|好几行/.test(d.textContent) && /后面/.test(d.textContent) && /正文/.test(d.textContent)],
    ['下一行是 === 的那段是标题（和 Obsidian 一样）', '# 题\n\n第一节\n===\n\n正文', d => (d.querySelector('section h2') || {}).textContent === '第一节'],
    ['表格里 \\| 是竖线、不分列，[[笔记\\|别名]] 照样是双链', '| a | b |\n|---|---|\n| x \\| y | [[周报模板\\|周报]] |', d => d.querySelectorAll('td').length === 2 && d.querySelector('td').textContent === 'x | y' && (d.querySelector('td .md-wiki') || {}).textContent === '周报'],
    ['同名的两节各有各的位置，目录点哪个到哪个', '## 小结\n\n一\n\n## 小结\n\n二', d => [...d.querySelectorAll('section')].map(x => x.id).join() === 'sec-小结,sec-小结 2'],
  ];
  rules.forEach(([what, src, ok]) => { const d = R(src); t.ok(ok(d), what, d.innerHTML.replace(/<svg[\s\S]*?<\/svg>/g, '').slice(0, 160)); });
  t.eq(HM.md('# 题\n# 一\n## 一点一\n### 更小\n# 二').toc.map(x => `${x.lv}${x.t}`), ['1一', '2一点一', '1二'], '文档用 # 分节时：# 是一节、## 是节里的小标题，再小的不进目录');
  const bad = R('![坏图](https://invalid.invalid/x.png)'); document.body.append(bad);
  // 网络错误到达时间不可控；直接触发这里要守住的图片降级，不能拿公网 DNS 时序当判据。
  bad.querySelector('.md-img')?.dispatchEvent(new Event('error'));
  t.eq(bad.textContent, '图片加载不出来：坏图', '网上的图加载不出来：留一块位置写「图片加载不出来」，不露出破图标');
  bad.remove();
  return t.done();
})()
