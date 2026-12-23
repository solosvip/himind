/* PROTOTYPE — 范围栏（各来源共用）：全部、分类、作者（置顶 + 最近 + 全部作者目录）、废纸篓。搜索在侧栏最上面（搜索.js），不在这里。
   分类和废纸篓都是拖放的落点；作者上千时这里只放置顶和最近的，其余去作者目录找 */
(function () {
  const { h, put, go, menu, avatar } = window.HM;
  // 侧栏是最上一层：从这里切过去不出返回按钮（外壳清掉返回记录）
  const goRoot = (ws, path = [], o = {}) => go(ws, path, { ...o, nav: 'root' });

  // 各种叫法看 来源.js：作者那一节的标题写明是哪个来源的（X 作者、小红书作者），换了来源一眼看得出；没有作者的来源（自己拖进来的视频、文件）没有这一节
  HM.scopeColumn = function (el, { ws, src, path }) {
    const { authorTitle, authorWord, word } = S.source(ws), allLabel = '全部' + word;
    let renaming = null, adding = false;
    const list = h('div', { class: 'scope-list' });

    const row = ({ key, label, lead, count, onclick, drop, sort, trailing, cls = '' }) => h('div', { class: 'scope-row ' + cls, dataset: Object.assign({ key }, drop ? { drop } : {}, sort ? { sort } : {}), onclick },
      lead ? h('span', { class: 'scope-lead' }, lead) : null, h('span', { class: 'scope-label' }, label), count ? h('span', { class: 'scope-count' }, String(count)) : null, trailing || null);
    // 删除分类：立即生效，里面的收藏不删、只是不再在这个分类里；提示条上、⌘Z 都能撤销（分类回到原位置，原来在里面的回到里面）
    const dropCat = c => { S.deleteCat(c.id); HM.toast(`已删除分类「${c.name}」`, { ic: 'trash', action: { label: '撤销', onClick: S.undoer() } }); };
    const sec = (title, ...extra) => h('div', { class: 'scope-sec' }, h('span', { class: 'grow' }, title), extra);

    function draw() {
      if (HM._renameCat) { renaming = HM._renameCat; HM._renameCat = null; }
      const C = S.C, authors = S.authorsOf(src);
      const pinned = authors.filter(a => a.pinned).sort((a, b) => b.last.localeCompare(a.last));
      const recent = authors.filter(a => !a.pinned).sort((a, b) => b.last.localeCompare(a.last));
      const many = authors.length > 14;
      const authorRow = a => row({ key: '作者/' + a.key, label: a.name, lead: avatar(a, 'xs'), count: a.count, cls: 'author', onclick: () => goRoot(ws, ['作者', a.key]),
        trailing: h('button', { class: 'scope-more', title: a.pinned ? '取消置顶' : '置顶到这里', onclick: e => { e.stopPropagation(); S.pinAuthor(src, a.key, !a.pinned); } }, icon('pin', 'md')) });
      const catEdit = (value, done) => h('input', { class: 'scope-edit', value, placeholder: '分类名称，回车保存', onkeydown: e => { if (e.key === 'Enter' && e.target.value.trim()) done(e.target.value.trim()); if (e.key === 'Escape') { renaming = null; adding = false; draw(); } }, onblur: () => setTimeout(() => { if (renaming || adding) { renaming = null; adding = false; draw(); } }, 120) });
      put(list,
        row({ key: '', label: allLabel, lead: icon('stack', 'md'), count: S.liveCount(src), onclick: () => goRoot(ws) }),
        sec('分类', h('button', { class: 'scope-sec-btn', title: '新建分类', onclick: () => { adding = true; draw(); } }, icon('plus', 'md'))),
        C.categories.map(c => renaming === c.id ? catEdit(c.name, v => { renaming = null; S.renameCat(c.id, v); })
          : row({ key: '分类/' + c.id, label: c.name, lead: icon('tag', 'md'), count: S.catCount(src, c.id), drop: 'cat:' + c.id, sort: c.id, cls: 'has-more', onclick: () => goRoot(ws, ['分类', c.id]),
            trailing: h('button', { class: 'scope-more', title: '更多', onclick: e => { e.stopPropagation(); menu(e.currentTarget, [{ label: '重命名', icon: 'pencil', onClick: () => { renaming = c.id; draw(); } }, { sep: true }, { label: '删除分类', icon: 'trash', danger: true, onClick: () => dropCat(c) }], { width: 160, align: 'end' }); } }, icon('more', 'md')) })),
        adding ? catEdit('', v => { adding = false; const c = S.addCat(v); goRoot(ws, ['分类', c.id]); }) : null,
        row({ key: '#new', label: '拖到这里新建分类', lead: icon('plus', 'md'), drop: 'newcat', cls: 'drop-only' }),
        authorTitle ? [sec(authorTitle, many ? h('span', { class: 'scope-sec-n' }, String(authors.length)) : null),
          pinned.length ? [h('div', { class: 'scope-sub' }, '置顶'), pinned.map(authorRow)] : null,
          many ? [h('div', { class: 'scope-sub' }, '最近收藏'), recent.slice(0, 8).map(authorRow),
            row({ key: '作者', label: `全部${authorWord}`, lead: icon('people', 'md'), cls: 'all-authors', onclick: () => goRoot(ws, ['作者']), trailing: icon('chevronR', 'md') })]
            : recent.map(authorRow)] : null,
        h('div', { class: 'scope-gap' }),
        row({ key: '废纸篓', label: '废纸篓', lead: icon('trash', 'md'), count: S.trashCount(src), drop: 'trash', cls: 'trash', onclick: () => goRoot(ws, ['废纸篓']) }));
      update(path);
      const ed = list.querySelector('.scope-edit'); if (ed) setTimeout(() => { ed.focus(); ed.select(); });
    }
    function update(p) {
      path = p;
      const key = p[0] === '搜索' ? '#search' : p.join('/');   // 在搜索结果里时哪一行都不高亮
      list.querySelectorAll('.scope-row').forEach(r => r.classList.toggle('on', r.dataset.key === key));
    }
    put(el, list);
    draw();
    // 分类按住那一行直接拖就能换位置（拖动排序.js）；正在改名或新建时不排
    HM.sortable(list, { blocks: () => list.querySelector('.scope-edit') ? [] : [...list.querySelectorAll('[data-sort]')].map(el => ({ els: [el] })), onDrop: (a, b) => S.moveCat(a, b) });
    // 数字跟着内容变（新收藏进来、移进废纸篓、放进分类）；正在给分类改名或新建时先不重画，免得输入框被换掉。这一栏换掉了就不再听
    const offs = ['items', 'arrive'].map(t => S.on(t, () => { if (!list.isConnected) return offs.forEach(off => off()); if (!renaming && !adding) draw(); }));
    return { update };
  };

  // 分类跟着换来源不动（外壳.js goSource），这个来源在这个分类里一条都没有时的空页面：告诉你哪些来源里有，点一下切过去（分类照样不动）；
  // 哪个来源都没有（比如刚新建的分类）就说怎么放进来。只管「全部」——切到未读、星标时没有，照各来源自己的说法
  HM.catEmpty = function (ws, id) {
    const c = S.C.categories.find(x => x.id === id); if (!c) return null;
    const others = SH.navOrder().filter(n => n !== ws && S.SRC[n]).map(n => [n, S.catCount(S.SRC[n], id)]).filter(([, k]) => k);
    return h('div', { class: 'empty' }, h('div', { class: 'empty-ic' }, icon('tag', 'xl')),
      h('div', { class: 'empty-t' }, HM.pangu(ws + '里') + `还没有「${c.name}」`),
      h('div', { class: 'empty-s' }, others.length ? '这些来源里有：' : '把内容拖到左边这个分类上，或者选中后按 T 放进来。'),
      others.length ? h('div', { class: 'empty-acts' }, others.map(([n, k]) => h('button', { class: 'btn sm', onclick: () => SH.goSource(n) }, icon(HM.search.IC[n], 'md'), n, h('span', { class: 'muted' }, String(k))))) : null);
  };
})();
