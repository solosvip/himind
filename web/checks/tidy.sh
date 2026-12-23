# 网页检查：设置「备份」里的「整理备份」（browserCheck.sh 拼进来跑，备份整理第 04～07 张，照用户点过头的小样；假后台见 fakeTidy.ts）。
# 看：有差异时备份页一行「备份与本机有 N 处不同」，点「整理备份」弹出窗口；四类各几条和列出来的对得上；按来源、按类型筛；
# 全选只选筛出来的、去掉个别几条是半选；全选后从备份删除，原网站已没有的不跟着删；本机异常默认从备份恢复、备份中也没有的跳过；
# 只给看的两类没有勾；键盘能走完；确认那一步列出三件事和每一条，能选 7 天后删还是立即删；开始以后原地变成进度，做完写每一条成没成，
# 只发改了的；没成的回来能重试；等着删的那一行能撤销、能立即删除；旧后台、没连上后台、读不到时说清楚；
# 5000 处差异打开、全选不卡；量画出来的：两步里的字对成一条线、行高一样、换步时按钮不跳。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
B="window.__fakeShell.backup"
D="window.__fakeShell.backup.tidy"
ab eval "$(cat <<'JS'
window.__td = (() => {
  const $ = (s, root = document) => root.querySelector(s), $$ = (s, root = document) => [...root.querySelectorAll(s)];
  const box = (el) => el.getBoundingClientRect();
  const near = (a, b) => Math.abs(a - b) < 0.6;
  const DAY = 86400000;
  const sources = ['x', 'youtube', 'xhs', 'x', 'x'];
  // 编一条：仅在备份的第 3、13、23 条整条删了，第 7、17 条原网站也没了，第 0 条以前选了只留在备份；都在 T7，单数的也在 OSS
  const item = (kind, i) => {
    const source = sources[i % sources.length], video = source === 'youtube';
    return {
      kind, folder: `收藏/${kind}/${i}`, id: i % 10 === 3 ? undefined : 100 + i, source, title: `${kind} 第 ${i} 条收藏`,
      images: video ? 0 : (i % 4) + 1, videos: video ? 1 : 0, whole: kind === 'only' && i % 10 === 3, bytes: (i + 1) * 1_000_000,
      at: new Date(Date.now() - (i + 1) * DAY).toISOString(), lost: kind === 'only' && i % 10 === 7, places: i % 2 ? ['d1', 'd2'] : ['d1'],
      ...(kind === 'only' && i === 0 ? { choice: 'keep' } : {}),
    };
  };
  const make = (only = 30) => [
    ...Array.from({ length: only }, (_, i) => item('only', i)),
    { ...item('broken', 1), title: '丢了一张图' },
    { ...item('broken', 2), title: '备份里也没有', places: [] },
    ...Array.from({ length: 3 }, (_, i) => item('local', i)),
    item('updated', 0),
  ];
  const sheet = () => $('.sheet[aria-label="整理备份"]:not([data-leaving])');
  const body = () => $('.sheet-body.tidy', sheet() ?? undefined);
  // 四类一排：名字和后面的浅灰数字（数字画在 data-count 上）
  const kinds = () => $$('.tidy-stage > .segmented button', sheet()).map((b) => `${b.textContent.trim()}${b.dataset.count ?? ''}`);
  const rows = () => $$('.tidy-stage > .tidy-list .tidy-row', sheet());
  const titles = () => rows().map((r) => $('.tidy-row-title', r).textContent);
  const row = (title) => rows().find((r) => $('.tidy-row-title', r).textContent === title);
  const tag = (title) => $('.tidy-choice .tag-label', row(title))?.textContent ?? null;
  const pick = (title) => $('.tidy-row-main', row(title)).click();
  // 按着 ⇧ 点一行
  const shift = (title) => $('.tidy-row-main', row(title)).dispatchEvent(new MouseEvent('click', { bubbles: true, shiftKey: true }));
  const all = () => $('.tidy-all', sheet());
  // 这一类（筛过的）一共几条：照「全选 N 条」读（长列表只画看得见的几十行，数画出来的不算）
  const count = () => Number((all() ?? $('.tidy-total', sheet()))?.textContent.match(/\d+/)?.[0]);
  const bar = () => $('.tidy-bar-text', sheet())?.textContent ?? null;
  const act = (name) => $$('.tidy-bar button', sheet()).find((b) => b.textContent === name);
  const foot = () => $('.sheet-foot .sheet-note', sheet())?.textContent ?? '';
  const button = (name) => $$('.sheet-foot button', sheet()).find((b) => b.textContent.trim() === name);
  const kind = (name) => $$('.tidy-stage > .segmented button', sheet()).find((b) => b.textContent.startsWith(name));
  const select = (label) => $(`.sheet [aria-label^="${label}"]`);
  const steps = () => $$('.step-bar-step', sheet()).map((s) => s.dataset.state ?? '');
  const run = (name) => $(`.tidy-run-row[data-row="${name}"]`, sheet());
  const runText = (name) => $('.tidy-run-desc', run(name))?.textContent ?? null;
  const runMark = (name) => $('.status-mark', run(name))?.dataset.state ?? null;
  const plans = () => $$('.tidy-stage > .tidy-list .tidy-row', sheet()).map((r) => [$('.tidy-row-title', r).textContent, $('.tidy-plan', r).textContent]);
  const toasted = (text) => $$('.toast').some((t) => t.textContent.includes(text));
  const backupRow = (name) => $(`.settings [data-row="${name}"]`);
  const backupText = (name) => [backupRow(name)?.querySelector('.set-label')?.textContent, backupRow(name)?.querySelector('.set-desc')?.textContent];
  const sent = () => window.__fakeShell.backup.tidy.sent;
  // 窗口小的时候：列表至少露两行半，横着没有东西伸出去，三件事的小字没被截断、不压着右边的选择
  const roomy = (list) => box(list).height >= 2.5 * 52 + 8 - 0.5;
  const inside = () => {
    const s = sheet();
    return $$('*', s).every((el) => box(el).right <= box(s).right + 0.5 || !el.getClientRects().length || el.closest('.tidy-list'));
  };
  const whole = () => $$('.tidy-run-desc', sheet()).every((el) => el.scrollWidth <= el.clientWidth) && (() => {
    const seg = $('.tidy-run-row .segmented', sheet());
    return !seg || box($('.tidy-run-text', run('从备份删除'))).right <= box(seg).left + 0.5;
  })();
  // 确认那一步下面按怎么处理分开看的那一排
  const shownAs = () => $$('.tidy-tools .segmented button', sheet()).map((b) => `${b.textContent.trim()}${b.dataset.count ?? ''}`);
  const showAs = (name) => $$('.tidy-tools .segmented button', sheet()).find((b) => b.textContent.trim().startsWith(name)).click();
  const when = (name) => $$('.tidy-run-row .segmented button', sheet()).find((b) => b.textContent.trim() === name);
  // 7 天以后是哪天（照 dateText：不是今年的带年份）
  const day = () => {
    const at = new Date(Date.now() + 7 * DAY), year = at.getFullYear() === new Date().getFullYear() ? '' : `${at.getFullYear()}年`;
    return `${year}${at.getMonth() + 1}月${at.getDate()}日`;
  };
  // 窗口、内容、按钮那一排、最右那颗按钮的位置（换步时不能动）
  const frame = () => {
    const s = sheet(), right = $$('.sheet-foot button', s).at(-1);
    return JSON.stringify([s, $('.sheet-body', s), $('.sheet-foot', s), right].map((el) => {
      const b = box(el);
      return [b.top, b.bottom, el === right ? b.right : b.left];
    }));
  };
  // 这一步滑进来的那一下放完了（换步时新的一步从右边滑 --t-swap 那么久；机器慢时量在半路上差几像素）
  const settled = () => $('.sheet-stage', sheet())?.getAnimations().length === 0;
  // 一行里的勾、图标、右边的标签（或做完写的）都在行的正中，行 52 高
  const middle = (one) => {
    const r = box(one), mid = (r.top + r.bottom) / 2;
    const parts = ['.check-box', '.tidy-row-main > .icon', '.tidy-choice .tag', '.tidy-plan'].map((s) => $(s, one)).filter(Boolean);
    return near(r.height, 52) && parts.every((el) => near((box(el).top + box(el).bottom) / 2, mid));
  };
  // 来源、类型弹出来的菜单里的几项
  const menuItems = () => $$('.menu:not([data-leaving]) [role=menuitemradio], .menu:not([data-leaving]) [role=menuitem]');
  const menuItem = (text) => menuItems().find((m) => m.textContent.trim() === text);
  return { $, $$, box, near, make, item, sheet, body, kinds, rows, titles, row, tag, pick, shift, all, bar, act, foot, button, kind, select, steps,
    run, runText, runMark, plans, menuItems,
    toasted, backupRow, backupText, sent, menuItem, count, roomy, inside, whole, shownAs, showAs, when, day, frame, settled, middle };
})();
JS
)" >/dev/null
W="window.__td"
ab eval "const at = new Date(Date.now() - 3 * 3600e3).toISOString(); Object.assign($B, { password: true, destinations: [
  { id: 'd1', kind: 'folder', name: 'T7', location: '/Volumes/T7/himind备份', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok' },
  { id: 'd2', kind: 's3', name: 'OSS', location: '阿里云 OSS · cn-hangzhou · b/himind', reachable: true, last_at: at, last_ok_at: at, last_result: 'ok' } ] });
  $D.items = $W.make(); $D.restoreWait = 150" >/dev/null
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "打开设置" "!!$T.tab('备份')"
ab eval "$T.tab('备份').click()" >/dev/null
expect "备份页「备份状态」里一行「备份与本机有 31 处不同」，小字分开写仅在备份、本机异常各几条、只留在备份几条，有本机异常标黄（防：备份里还留着删了的东西、文件丢了，用户不知道）" \
  "JSON.stringify($W.backupText('整理备份')) === JSON.stringify(['备份与本机有 31 处不同', '仅在备份 29 条 · 本机异常 2 条 · 1 条只留在备份']) \
  && $W.backupRow('整理备份').querySelector('.set-desc [data-tone]')?.dataset.tone === 'warn' && !!$W.backupRow('整理备份').closest('[data-group=备份状态]')"
ab eval "$W.backupRow('整理备份').querySelector('button').click()" >/dev/null
expect "点「整理备份」：弹出窗口，页头右边三步、第 1 步在做；四类一排写着各几条，先看仅在备份（防：不知道哪类要自己定）" \
  "!!$W.sheet() && JSON.stringify($W.steps()) === JSON.stringify(['on', '', '']) && $W.count() === 30 \
  && JSON.stringify($W.kinds().map((k) => k.replace(/\\s+/g, ''))) === JSON.stringify(['仅在备份30', '本机异常2', '仅在本机3', '本机已更新1'])"
check "一条收藏一行：标题、哪个来源、几张图、多大、什么时候删的、在哪几个备份位置；整条删了的写整条收藏，原网站没了的标红（防：只看文件名不知道是什么）" \
  "$W.\$('.tidy-row-line', $W.row('only 第 1 条收藏')).textContent.startsWith('YouTube · 视频 1 个 · 2 MB · ') \
  && $W.\$('.tidy-row-line', $W.row('only 第 1 条收藏')).textContent.endsWith('从本机删除 · 在「T7」「OSS」') \
  && $W.\$('.tidy-row-line', $W.row('only 第 3 条收藏')).textContent.includes('整条收藏 · 图片 4 张') \
  && $W.\$('.tidy-lost', $W.row('only 第 7 条收藏'))?.textContent === '原网站已不存在'"
check "以前选了只留在备份的照样列着、右边写着（防：选过的再也改不了主意）；本机异常默认从备份恢复，页脚写这一回要恢复 1 条" \
  "$W.tag('only 第 0 条收藏') === '只留在备份' && $W.rows().filter((r) => r.querySelector('.tidy-choice')).length === 1 && $W.foot() === '恢复 1 条' \
  && !$W.button('下一步').disabled"

# —— 筛选、全选
ab eval "$W.select('来源').click()" >/dev/null
expect "来源只列这一类里有的几个（防：选了一个来源，一条都没有）" \
  "$W.menuItems().map((m) => m.textContent.trim()).join('|') === '全部来源|X|YouTube|小红书'"
ab eval "$W.menuItem('YouTube').click()" >/dev/null
expect "按来源筛：只剩 YouTube 的 6 条，全选写 6 条" \
  "$W.rows().length === 6 && $W.titles().every((t) => /第 (1|6|11|16|21|26) 条/.test(t)) && $W.all().textContent === '全选 6 条'"
ab eval "$W.all().click()" >/dev/null
expect "点全选：6 条都勾上，全选是勾着的；下面写已选几条多大（防：全选了不知道选了多少）" \
  "$W.all().getAttribute('aria-checked') === 'true' && $W.rows().every((r) => r.dataset.picked !== undefined) && $W.bar() === '已选 6 条 · 87 MB'"
ab eval "$W.pick('only 第 6 条收藏')" >/dev/null
expect "去掉一条：全选是半选（横线），下面写 5 条（防：「除了这条都删」做不到）" \
  "$W.all().getAttribute('aria-checked') === 'mixed' && !!$W.all().querySelector('.check-box[data-on] .icon') && $W.bar() === '已选 5 条 · 80 MB'"
ab eval "$W.act('从备份删除').click()" >/dev/null
expect "从备份删除：勾着的 5 条都定成删除、右边写着（垃圾桶是红的），勾都去掉，按钮灰了（YouTube 里没有原网站已不存在的）（防：定了看不出定没定上）" \
  "['only 第 1 条收藏', 'only 第 11 条收藏', 'only 第 16 条收藏', 'only 第 21 条收藏', 'only 第 26 条收藏'].every((t) => $W.tag(t) === '从备份删除') && $W.tag('only 第 6 条收藏') === null \
  && $W.bar() === '选择要处理的内容' && $W.act('从备份删除').disabled \
  && getComputedStyle($W.\$('.tidy-choice .tag > .icon', $W.row('only 第 1 条收藏'))).color === $T.color('--c-danger-text')"
ab eval "$W.select('来源').click()" >/dev/null
expect "再打开来源" "!!$W.menuItem('小红书')"
ab eval "$W.menuItem('小红书').click()" >/dev/null
expect "换成小红书：6 条，刚才定好的 YouTube 那几条不在这里" "$W.rows().length === 6 && $W.all().getAttribute('aria-checked') === 'false'"
ab eval "$W.all().click()" >/dev/null
ab eval "$W.act('从备份删除').click()" >/dev/null
expect "全选以后从备份删除：原网站已没有的 3 条（第 7、17、27 条）不跟着删、还勾着，下面说跳过了几条、怎么单独删（防：顺手删掉备份里的最后一份）" \
  "['only 第 7 条收藏', 'only 第 17 条收藏', 'only 第 27 条收藏'].every((t) => $W.tag(t) === null && $W.row(t).dataset.picked !== undefined) \
  && $W.rows().filter((r) => r.dataset.picked !== undefined).length === 3 && $W.bar() === '已跳过 3 条原网站已不存在的内容，如需删除请单独选择' \
  && $W.tag('only 第 2 条收藏') === '从备份删除'"
for n in 17 27 7 7; do ab eval "$W.pick('only 第 $n 条收藏')" >/dev/null; done
expect "只留自己点上的第 7 条" \
  "$W.rows().filter((r) => r.dataset.picked !== undefined).map((r) => r.querySelector('.tidy-row-title').textContent).join() === 'only 第 7 条收藏'"
ab eval "$W.act('从备份删除').click()" >/dev/null
expect "自己点上的那条原网站已没有的，再点从备份删除：照办（防：想删最后一份也删不掉）" "$W.tag('only 第 7 条收藏') === '从备份删除' && $W.tag('only 第 17 条收藏') === null"
ab eval "$W.select('来源').click()" >/dev/null
expect "再打开来源" "!!$W.menuItem('全部来源')"
ab eval "$W.menuItem('全部来源').click()" >/dev/null
expect "回到全部来源：30 条" "$W.count() === 30"
ab eval "$W.pick('only 第 0 条收藏')" >/dev/null
ab eval "$W.act('恢复到本机').click()" >/dev/null
expect "以前只留在备份的改成恢复到本机：右边换成恢复到本机（防：选过一回就改不了）" "$W.tag('only 第 0 条收藏') === '恢复到本机'"
ab eval "$W.row('only 第 2 条收藏').querySelector('.tidy-choice [aria-label^=取消]').click()" >/dev/null
expect "点标签上的 ×：这一条不处理了（防：定错了改不回来）" "$W.tag('only 第 2 条收藏') === null"
check "页脚写这一回要做的：恢复 2 条（第 0 条、默认的本机异常），删除 8 条" "$W.foot() === '恢复 2 条，删除 8 条'"


# —— 最小的窗口（520×400）
ab set viewport 520 400 >/dev/null
expect "窗口最小时：列表至少露两行半，整块内容能往下滚，横着没有东西伸出窗口（防：窗口一小列表被挤没了）" \
  "$W.roomy($W.\$('.tidy-stage > .tidy-list', $W.sheet())) && $W.inside() \
  && $W.\$('.sheet-body', $W.sheet()).scrollHeight > $W.\$('.sheet-body', $W.sheet()).clientHeight"
ab eval "$W.button('下一步').click()" >/dev/null
expect "确认那一步：三件事的小字折行、不截断，不压着右边的 7 天后删除；下面的清单也露两行半（防：「之后从所有备份版本中删除」只露一半）" \
  "!!$W.run('从备份删除') && $W.whole() && $W.inside() && $W.roomy($W.\$('.tidy-stage > .tidy-list', $W.sheet()))"
ab eval "$W.button('返回修改').click()" >/dev/null
ab set viewport 1440 900 >/dev/null
expect "窗口摆回来，回到第 1 步" \
  "JSON.stringify($W.steps()) === JSON.stringify(['on', '', '']) && $W.count() === 30 \
  && $W.\$('.sheet-body', $W.sheet()).scrollHeight <= $W.\$('.sheet-body', $W.sheet()).clientHeight"

# —— 确认
check "选择这一步：每行 52 高，勾、图标、右边的标签都在行的正中；全选的勾和每行的勾左边对齐（防：差一两个像素看着歪）" \
  "$W.rows().every($W.middle) && $W.near($W.box($W.\$('.tidy-all .check-box', $W.sheet())).left, $W.box($W.\$('.check-box', $W.rows()[1])).left)"
# 记下位置、量换步以后对不对齐，都等那一步滑进来放完：机器慢时前面「返回修改」那一下还在滑，记下的和换步后量的各在半路上的不同处，
# 差几像素就报没对齐（2026-12-06 待定第 124 张：CI 虚拟机里整套跑 4 回 4 回都是这样，摆稳以后两步其实一样齐）
expect "第 1 步摆稳了" "$W.settled()"
ab eval "window.__tdFrame = $W.frame(); window.__tdBox = $W.box($W.\$('.check-box', $W.rows()[1])).left" >/dev/null
ab eval "$W.button('下一步').click()" >/dev/null
expect "下一步：第 1 步打勾、第 2 步在做；上面按先后三件事，各写几条多大（防：点开始以前不知道会做什么）" \
  "JSON.stringify($W.steps()) === JSON.stringify(['done', 'on', '']) && $W.\$('.tidy-run-sum', $W.run('恢复到本机'))?.textContent === '2 条 · 3 MB' \
  && $W.\$('.tidy-run-sum', $W.run('从备份删除'))?.textContent === '8 条 · 124 MB' && !$W.\$('.tidy-run-sum', $W.run('备份'))"
expect "第 2 步摆稳了" "$W.settled()"
check "换步时窗口不动：窗口、内容、按钮那一排、最右那颗按钮一点不挪（防：点了下一步按钮跳一下）" \
  "$W.frame() === window.__tdFrame || JSON.stringify({ was: window.__tdFrame, now: $W.frame() })"
check "三件事的序号圈和下面每条的图标左边对齐、名字和标题对齐，也和上一步的勾对齐；每行 52 高、在正中（防：两块各对各的，看着乱）" \
  "$W.near($W.box($W.\$('.tidy-run-no', $W.run('恢复到本机'))).left, $W.box($W.\$('.tidy-row-main > .icon', $W.rows()[0])).left) \
  && $W.near($W.box($W.\$('.tidy-run-name', $W.run('恢复到本机'))).left, $W.box($W.\$('.tidy-row-title', $W.rows()[0])).left) \
  && $W.near($W.box($W.\$('.tidy-row-main > .icon', $W.rows()[0])).left, window.__tdBox) && $W.rows().every($W.middle)"
check "默认 7 天后删除：备份那一行画浅、写到期删除以前先备份到哪；删除那一行写哪天以前能撤销（防：以为点了就马上删掉）" \
  "$W.when('7 天后删除').getAttribute('aria-checked') === 'true' && $W.run('备份').dataset.none !== undefined && $W.run('恢复到本机').dataset.none === undefined \
  && $W.runText('备份') === \`\${$W.day()}删除前，先备份到「T7」「OSS」\` && $W.runText('从备份删除') === \`\${$W.day()}前可撤销；之后从所有备份版本中删除，无法恢复\` \
  && $W.runText('恢复到本机') === '从备份取回，放到资料库中原来的位置'"
check "要删的里有原网站已没有的：红字说删了就永久丢失（防：不小心删掉最后一份）" "$W.\$('.tidy-warn', $W.sheet())?.textContent === '要删除的内容中有 1 条的原网站已不存在，删除后将永久丢失。'"
check "下面列出这一回要处理的 10 条，删除的排最前；能按怎么处理分开看（防：点开始以前看不到到底是哪几条）" \
  "JSON.stringify($W.shownAs()) === JSON.stringify(['全部10', '删除8', '恢复2']) && $W.rows().length === 10 \
  && $W.plans().slice(0, 8).every(([, p]) => p === '从备份删除') \
  && JSON.stringify($W.plans().slice(8)) === JSON.stringify([['only 第 0 条收藏', '恢复到本机'], ['丢了一张图', '从备份恢复']])"
ab eval "$W.showAs('恢复')" >/dev/null
expect "只看恢复：2 条" "$W.rows().length === 2"
ab eval "$W.showAs('全部')" >/dev/null
ab eval "$W.when('立即删除').click()" >/dev/null
expect "选立即删除：备份那一行不再浅、写先备份到哪；删除那一行写马上删、删了无法恢复（防：不知道立即删除比 7 天后删多了什么风险）" \
  "$W.rows().length === 10 && $W.run('备份').dataset.none === undefined && $W.runText('备份') === '备份到「T7」「OSS」' && $W.runText('从备份删除') === '立即从所有备份版本中删除，无法恢复'"
ab eval "$W.when('7 天后删除').click()" >/dev/null
ab eval "$W.button('返回修改').click()" >/dev/null
expect "返回修改：回到第 1 步，定好的都还在（防：回去改一条，前面定的全没了）" \
  "JSON.stringify($W.steps()) === JSON.stringify(['on', '', '']) && $W.tag('only 第 1 条收藏') === '从备份删除' && $W.foot() === '恢复 2 条，删除 8 条'"
ab eval "$W.button('下一步').click()" >/dev/null
expect "再下一步：还是 7 天后删除" "$W.when('7 天后删除')?.getAttribute('aria-checked') === 'true'"

# —— 开始整理（7 天后删）：丢了一张图恢复不成
# 恢复、备份、从备份删这几步先停住（$B.hold），看到了再放开，不靠赶上那一下（待定第 115 张那一类）
ab eval "$B.hold('restore')" >/dev/null
ab eval "$D.restoreWait = 1500; $D.restoreFail = { [$D.items.find((one) => one.title === '丢了一张图').folder]: '备份中没有此文件，可从原网站重新下载' }; $D.sent = []" >/dev/null
ab eval "$W.button('开始整理').click()" >/dev/null
expect "开始整理：原地变成进度，第 3 步在做，恢复那一行转圈写恢复到第几条；只剩关闭，写着关了也接着做（防：以为关了窗口就停了）" \
  "JSON.stringify($W.steps()) === JSON.stringify(['done', 'done', 'on']) && $W.runMark('恢复到本机') === 'progress' \
  && /^正在恢复 \\d \\/ 2 条$/.test($W.runText('恢复到本机')) \
  && $W.\$\$('.sheet-foot button', $W.sheet()).map((b) => b.textContent).join() === '关闭' && $W.foot() === '关闭窗口后，整理将在后台继续' && $W.frame() === window.__tdFrame"
check "只把改了的 10 条记给后台：第 0 条从只留在备份改成恢复、默认恢复的本机异常、8 条删除；7 天后删的不叫后台马上删（防：没改的也送去，把以前定的冲掉）" \
  "$W.sent().length === 1 && $W.sent()[0].path === '/v1/backup/tidy/decide' \
  && JSON.stringify($W.sent()[0].body.decisions.map((d) => \`\${d.folder}=\${d.choice}\`).sort()) \
  === JSON.stringify(['收藏/broken/1=restore', '收藏/only/0=restore', ...[1, 11, 12, 16, 21, 22, 26, 7].map((n) => \`收藏/only/\${n}=delete\`)].sort())"
check "7 天后删的：删除那一行不打勾（还没删）、写哪天删、在此之前能在「备份」里撤销；备份那一行还是浅的序号（防：以为已经删了）" \
  "!$W.runMark('从备份删除') && $W.runText('从备份删除') === \`\${$W.day()}删除，在此之前可在「备份」中撤销\` && !$W.runMark('备份')"
ab eval "$B.release('restore')" >/dev/null
expect "做完：恢复那一行标红，说恢复了 1 条、1 条没成能重试；第 3 步打勾，按钮换成完成（防：没成的被当成成了）" \
  "$W.runMark('恢复到本机') === 'failed' && $W.runText('恢复到本机') === '已恢复 1 条，1 条未能恢复，可在「整理备份」中重试' \
  && $W.\$('.tidy-run-desc', $W.run('恢复到本机')).dataset.tone === 'error' && JSON.stringify($W.steps()) === JSON.stringify(['done', 'done', 'done']) \
  && $W.\$\$('.sheet-foot button', $W.sheet()).map((b) => b.textContent).join() === '完成' && $W.foot() === '整理完成'"
expect "每一条右边写成没成：第 0 条已恢复，丢了一张图未能恢复、小字后面红字写原因，要删的写哪天删（防：不知道是哪条没成）" \
  "$W.plans().find(([t]) => t === 'only 第 0 条收藏')[1] === '已恢复' && $W.plans().find(([t]) => t === '丢了一张图')[1] === '未能恢复' \
  && $W.\$('.tidy-lost', $W.row('丢了一张图'))?.textContent === '备份中没有此文件，可从原网站重新下载' && $W.row('丢了一张图').querySelector('.tidy-plan').dataset.done === 'failed' \
  && $W.plans().filter(([, p]) => p === \`\${$W.day()}删除\`).length === 8"
expect "备份页跟着变：一行写有 22 处不同、1 条未能恢复标红；多一行写 8 条哪天从备份删除、多大，能撤销、能立即删除（防：关了窗口不知道还有事没完）" \
  "JSON.stringify($W.backupText('整理备份')) === JSON.stringify(['备份与本机有 22 处不同', '仅在备份 21 条 · 本机异常 1 条 · 1 条未能恢复']) \
  && $W.backupRow('整理备份').querySelector('.set-desc [data-tone]').dataset.tone === 'error' \
  && JSON.stringify($W.backupText('等着删')) === JSON.stringify([\`8 条将于 \${$W.day()}从备份删除\`, '约 124 MB，删除前可撤销']) \
  && $W.\$\$('button', $W.backupRow('等着删')).map((b) => b.textContent).join() === '撤销,立即删除' \
  && $W.backupRow('等着删').previousElementSibling === $W.backupRow('整理备份')"

# —— 关上再开：没成的能重试
ab eval "$W.button('完成').click()" >/dev/null
expect "点完成：窗口关上" "!$W.sheet()"
ab eval "$D.restoreFail = {}; $D.restoreWait = 150; $W.backupRow('整理备份').querySelector('button').click()" >/dev/null
expect "整理完以后再打开是新的一回：回到第 1 步，仅在备份 29 条，要删的 8 条右边写着从备份删除（防：再打开还停在上一回做完的样子）" \
  "JSON.stringify($W.steps()) === JSON.stringify(['on', '', '']) && $W.kinds()[0] === '仅在备份29' && $W.tag('only 第 1 条收藏') === '从备份删除' \
  && $W.foot() === '尚未选择处理方式'"
ab eval "$W.kind('本机异常').click()" >/dev/null
expect "没恢复成的那条在本机异常里，右边写未能恢复（红叹号）、小字后面红字写原因，下一步点不了（防：写着从备份恢复，其实不会再试）" \
  "$W.tag('丢了一张图') === '未能恢复' && $W.\$('.tidy-lost', $W.row('丢了一张图'))?.textContent === '备份中没有此文件，可从原网站重新下载' && $W.button('下一步').disabled \
  && getComputedStyle($W.\$('.tidy-choice .tag > .icon', $W.row('丢了一张图'))).color === $T.color('--c-danger-text')"
ab eval "$W.pick('丢了一张图')" >/dev/null
expect "勾上" "!$W.act('从备份恢复').disabled"
ab eval "$W.act('从备份恢复').click()" >/dev/null
expect "勾上它再点从备份恢复：右边换成从备份恢复，页脚写恢复 1 条（防：没成的只能干看着）" "$W.tag('丢了一张图') === '从备份恢复' && $W.foot() === '恢复 1 条'"
ab eval "$W.button('下一步').click()" >/dev/null
expect "下一步：只有恢复 1 条，备份、删除两行画浅；备份那一行写恢复完自动备份一次（防：只重试一条也说要删；写着无需备份，其实后台接着备份）" \
  "$W.rows().length === 1 && $W.run('备份').dataset.none !== undefined && $W.runText('备份') === '恢复完成后自动备份一次' \
  && $W.run('从备份删除').dataset.none !== undefined && $W.runText('从备份删除') === '没有要删除的内容' && !$W.when('立即删除')"
ab eval "$D.sent = []; $W.button('开始整理').click()" >/dev/null
expect "开始：这回成了，恢复那一行打勾写已恢复，那一条写已恢复（防：重试了也不知道成没成）" \
  "$W.runMark('恢复到本机') === 'done' && $W.runText('恢复到本机') === '已恢复 1 条' && $W.plans()[0]?.[1] === '已恢复' && $W.foot() === '整理完成'"
check "重试只送那一条" "JSON.stringify($W.sent().map((s) => s.body.decisions)) === JSON.stringify([[{ kind: 'broken', folder: '收藏/broken/1', choice: 'restore' }]])"
ab eval "$W.button('完成').click()" >/dev/null

# —— 备份页那一行：撤销
expect "备份页：未能恢复的没了，只剩仅在备份、本机异常" "JSON.stringify($W.backupText('整理备份')) === JSON.stringify(['备份与本机有 22 处不同', '仅在备份 21 条 · 本机异常 1 条'])"
ab eval "$D.sent = []; $W.backupRow('等着删').querySelector('button').click()" >/dev/null
expect "点撤销：提示条说留在备份里，那一行没了，8 条回到仅在备份（防：选错了 7 天里改不回来）" \
  "$W.toasted('已撤销，内容继续保留在备份中') && !$W.backupRow('等着删') && JSON.stringify($W.backupText('整理备份')) === JSON.stringify(['备份与本机有 30 处不同', '仅在备份 29 条 · 本机异常 1 条']) \
  && $W.sent().length === 1 && $W.sent()[0].body.decisions.length === 8 && $W.sent()[0].body.decisions.every((d) => d.choice === null)"

# —— 立即删除：先备份再删
ab eval "$W.backupRow('整理备份').querySelector('button').click()" >/dev/null
expect "再打开" "$W.count() === 29"
ab eval "$W.pick('only 第 1 条收藏')" >/dev/null
expect "勾上第 1 条" "$W.bar().startsWith('已选 1 条')"
ab eval "$W.pick('only 第 2 条收藏')" >/dev/null
expect "再勾上第 2 条" "$W.bar().startsWith('已选 2 条')"
ab eval "$W.act('从备份删除').click()" >/dev/null
ab eval "$W.button('下一步').click()" >/dev/null
expect "下一步" "!!$W.when('立即删除')"
ab eval "$W.when('立即删除').click()" >/dev/null
ab eval "$B.hold('upload'); $B.hold('erase'); $D.sent = []; $D.eraseWait = 1500; $W.button('开始整理').click()" >/dev/null
expect "立即删除：先叫后台记下，再叫它马上删这两条（防：只记了 7 天后删）" \
  "$W.sent().map((s) => s.path).join() === '/v1/backup/tidy/decide,/v1/backup/tidy/erase' \
  && JSON.stringify($W.sent()[1].body.folders) === JSON.stringify(['收藏/only/1', '收藏/only/2'])"
expect "先备份：备份那一行转圈、写正在备份到哪；删除那一行等着（防：没备份就删，最新的改动跟着丢）" \
  "$W.runMark('备份') === 'progress' && $W.runText('备份') === '正在备份到「T7」「OSS」' && $W.runMark('从备份删除') === 'idle' && $W.runText('从备份删除') === '备份完成后开始删除'"
ab eval "$B.release('upload')" >/dev/null
expect "再删：备份那一行打勾，删除那一行转圈写百分之几；备份页等着删那一行的撤销、立即删除点不了（防：删到一半撤销，后台不收）" \
  "$W.runMark('备份') === 'done' && $W.runMark('从备份删除') === 'progress' && /^正在从备份删除 · \\d+%$/.test($W.runText('从备份删除')) \
  && $W.\$\$('button', $W.backupRow('等着删')).every((b) => b.disabled)"
ab eval "$B.release('erase')" >/dev/null
expect "删完：删除那一行打勾写腾出多少，两条写已删除；备份页没有等着删的那一行（防：删没删完不知道）" \
  "$W.runMark('从备份删除') === 'done' && $W.runText('从备份删除') === '已删除，释放约 5 MB' && $W.plans().every(([, p]) => p === '已删除') && $W.foot() === '整理完成' \
  && !$W.backupRow('等着删')"
ab eval "$W.button('完成').click()" >/dev/null

# —— 备份页那一行：立即删除
ab eval "$W.backupRow('整理备份').querySelector('button').click()" >/dev/null
expect "再打开" "$W.count() === 27"
ab eval "$W.pick('only 第 3 条收藏')" >/dev/null
expect "勾上第 3 条" "$W.bar().startsWith('已选 1 条')"
ab eval "$W.act('从备份删除').click()" >/dev/null
ab eval "$W.button('下一步').click()" >/dev/null
expect "下一步" "!!$W.button('开始整理')"
ab eval "$W.button('开始整理').click()" >/dev/null
expect "7 天后删一条：做完" "$W.foot() === '整理完成'"
ab eval "$W.button('完成').click()" >/dev/null
expect "备份页多一行：1 条哪天删、约 4 MB" "JSON.stringify($W.backupText('等着删')) === JSON.stringify([\`1 条将于 \${$W.day()}从备份删除\`, '约 4 MB，删除前可撤销'])"
ab eval "$D.sent = []; $W.\$\$('button', $W.backupRow('等着删')).find((b) => b.textContent === '立即删除').click()" >/dev/null
expect "点立即删除：先问一句，写几条多大、删了恢复不了，红按钮（防：一点就删、回不去）" \
  "/立即从备份删除？/.test(document.querySelector('.confirm')?.textContent ?? '') && /1 条/.test(document.querySelector('.confirm').textContent) \
  && /约 4 MB/.test(document.querySelector('.confirm').textContent) && document.querySelector('.confirm [data-answer=yes]').textContent === '立即删除'"
ab eval "document.querySelector('.confirm [data-answer=yes]').click()" >/dev/null
expect "确认：叫后台马上删那一条，提示条说正在删；删完那一行没了（防：点了没反应）" \
  "$W.toasted('正在从备份删除 1 条内容') && JSON.stringify($W.sent().map((s) => s.body.folders)) === JSON.stringify([['收藏/only/3']])"
expect "删完那一行没了" "!$W.backupRow('等着删') && !$B.running"

# —— ⇧ 连着选、记决定时就被拒的、删不掉的
ab eval "$W.backupRow('整理备份').querySelector('button').click()" >/dev/null
expect "再打开" "$W.count() === 26"
ab eval "$W.pick('only 第 6 条收藏')" >/dev/null
expect "勾上第 6 条" "$W.bar().startsWith('已选 1 条')"
ab eval "$W.shift('only 第 8 条收藏')" >/dev/null
expect "按着 ⇧ 点第 8 条：连着勾上 6、7、8" "$W.bar().startsWith('已选 3 条')"
ab eval "$W.act('从备份删除').click()" >/dev/null
expect "⇧ 连着选的和全选一样：原网站已没有的第 7 条不跟着删、还勾着，下面说跳过了（防：⇧ 选一大段顺手删掉最后一份）" \
  "$W.tag('only 第 6 条收藏') === '从备份删除' && $W.tag('only 第 8 条收藏') === '从备份删除' && !$W.tag('only 第 7 条收藏') \
  && $W.row('only 第 7 条收藏').dataset.picked !== undefined && $W.bar() === '已跳过 1 条原网站已不存在的内容，如需删除请单独选择'"
ab eval "$W.pick('only 第 7 条收藏')" >/dev/null
expect "去掉第 7 条的勾" "$W.row('only 第 7 条收藏').dataset.picked === undefined"
ab eval "$W.pick('only 第 9 条收藏')" >/dev/null
expect "勾上第 9 条" "$W.bar().startsWith('已选 1 条')"
ab eval "$W.act('恢复到本机').click()" >/dev/null
ab eval "$W.button('下一步').click()" >/dev/null
expect "下一步" "!!$W.when('立即删除')"
ab eval "$W.when('立即删除').click()" >/dev/null
ab eval "$D.refuse = { '收藏/only/9': '此收藏已重新收藏，无法整条恢复' }; $D.eraseFail = '「T7」：此位置不允许删除文件，可能已开启防删除保护'; \
  $W.button('开始整理').click()" >/dev/null
expect "后台记决定时就不让恢复第 9 条：恢复那一行标红写 1 条没成，那一条写未能恢复、原因标红（防：其实没恢复，写着已恢复）" \
  "$W.runMark('恢复到本机') === 'failed' && $W.runText('恢复到本机') === '1 条未能恢复，可在「整理备份」中重试' \
  && $W.plans().find(([t]) => t === 'only 第 9 条收藏')?.[1] === '未能恢复' && $W.\$('.tidy-lost', $W.row('only 第 9 条收藏'))?.textContent === '此收藏已重新收藏，无法整条恢复'"
expect "删不掉（存储桶开了防删除）：删除那一行标黄、写后台说的原因和会再试，不算做完（防：一直写备份完成后开始删除，以为在删）" \
  "$W.runMark('从备份删除') === 'attention' && $W.runText('从备份删除') === '「T7」：此位置不允许删除文件，可能已开启防删除保护，稍后自动重试' \
  && $W.\$('.tidy-run-desc', $W.run('从备份删除')).dataset.tone === 'warn' && $W.foot() === '关闭窗口后，整理将在后台继续' \
  && getComputedStyle($W.\$('.tidy-run-desc', $W.run('从备份删除'))).color === $T.color('--c-warn-text')"
ab eval "$W.button('关闭').click()" >/dev/null
expect "关上：备份页等着删那一行标黄写删不掉的原因（防：只写着下次备份时删）" \
  "!$W.sheet() && JSON.stringify($W.backupText('等着删')) === JSON.stringify(['2 条等待从备份删除', '「T7」：此位置不允许删除文件，可能已开启防删除保护，稍后自动重试']) \
  && $W.backupRow('等着删').querySelector('.set-desc [data-tone]').dataset.tone === 'warn'"
ab eval "$D.refuse = {}; $D.eraseFail = null; $W.\$\$('button', $W.backupRow('等着删')).find((b) => b.textContent === '立即删除').click()" >/dev/null
expect "关了防删除再点立即删除：先问一句" "!!document.querySelector('.confirm [data-answer=yes]')"
ab eval "document.querySelector('.confirm [data-answer=yes]').click()" >/dev/null
expect "这回删掉了：等着删那一行没了" "!$W.backupRow('等着删') && !$B.running"

# —— 读不到、旧后台、没连上后台
ab eval "$D.absent = true; $W.backupRow('整理备份').querySelector('button').click()" >/dev/null
expect "读不到差异：窗口里说读不到、为什么，给重试；下一步点不了（防：一片空白，以为备份和本机一样）" \
  "$W.\$('.empty-state', $W.sheet())?.textContent.includes('无法读取备份与本机的差异') && !!$W.\$('.empty-state button', $W.sheet()) && $W.button('下一步').disabled"
ab eval "$D.absent = false; $W.\$('.empty-state button', $W.sheet()).click()" >/dev/null
expect "点重试：列出来了" "$W.count() === 24"
ab eval "$W.button('取消').click()" >/dev/null
expect "取消：关上" "!$W.sheet()"
ab eval "$D.absent = true; $T.tab('统计').click()" >/dev/null
ab eval "setTimeout(() => $T.tab('备份').click(), 100)" >/dev/null
expect "旧后台（备份的回话里没有差异）：备份页不出这一行（防：旧后台上点了只会报错）" "$T.title() === '备份' && !!$T.row('立即备份') && !$W.backupRow('整理备份') && !$W.backupRow('等着删')"
ab eval "$D.absent = false; $T.tab('统计').click()" >/dev/null
ab eval "setTimeout(() => $T.tab('备份').click(), 100)" >/dev/null
expect "新后台：又有了" "!!$W.backupRow('整理备份')"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：整理备份点不了（防：点了什么都读不到）" "$W.backupRow('整理备份').querySelector('button').disabled"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台开了：能点" "!$W.backupRow('整理备份').querySelector('button').disabled"

# —— 键盘
ab eval "$W.backupRow('整理备份').querySelector('button').click()" >/dev/null
expect "再打开" "$W.count() === 24"
ab eval "$W.\$('.tidy-row-main', $W.rows()[0]).focus()" >/dev/null
ab press ArrowDown >/dev/null
expect "↓ 换到下一行（防：用键盘只能一行行 Tab）" "document.activeElement === $W.\$('.tidy-row-main', $W.rows()[1])"
ab press Space >/dev/null
expect "空格勾上这一行" "$W.rows()[1].dataset.picked !== undefined && $W.bar().startsWith('已选 1 条')"
ab press Shift+ArrowDown >/dev/null
expect "⇧↓ 连着勾到下一行" \
  "$W.rows()[2].dataset.picked !== undefined && $W.bar().startsWith('已选 2 条') && document.activeElement === $W.\$('.tidy-row-main', $W.rows()[2])"
ab press Meta+a >/dev/null
expect "⌘A 全选" "$W.all().getAttribute('aria-checked') === 'true' && $W.bar().startsWith('已选 24 条')"
check "列表里只有一行能 Tab 停（防：Tab 要按 24 下才出列表）" "$W.rows().filter((r) => r.querySelector('.tidy-row-main').tabIndex === 0).length === 1"
ab press Escape >/dev/null
expect "Esc 关上窗口" "!$W.sheet()"

# —— 5000 处差异（备份整理第 04 张：打开、滚动、全选都不卡）。本机量的 2026-12-05：打开 37 毫秒、滚动最慢一帧 19、全选 34、定删除 32；
# 原来一下画全 5000 行，2000 行打开就要 2 秒、5000 行卡死，换成长列表只画看得见的几十行。上限给 CI 虚拟机留了余量。
# 滚动看 95% 的帧（和 listScale.sh 的快速滚动一样）：只看最慢的一帧，几个浏览器同时跑时偶尔顿一下就算没过（待定第 205 张）；帧帧都慢照样拦
ab eval "$D.items = $W.make(5000); window.__tdScale = null; (async () => { try {
  const frame = () => new Promise((done) => requestAnimationFrame(done));
  const t0 = performance.now();
  $W.backupRow('整理备份').querySelector('button').click();
  while (!($W.sheet() && $W.kinds()[0] === '仅在备份5000' && $W.rows().length >= 10) && performance.now() - t0 < 20000) await frame();
  await frame();
  const open = performance.now() - t0;
  const list = $W.\$('.tidy-stage > .tidy-list', $W.sheet());
  let last = performance.now();
  const dts = [];
  for (let i = 0; i < 60; i++) { list.scrollTop += 600; await frame(); const now = performance.now(); dts.push(now - last); last = now; }
  dts.sort((a, b) => a - b);
  const t1 = performance.now();
  $W.all().click();
  while ($W.all().getAttribute('aria-checked') !== 'true' && performance.now() - t1 < 20000) await frame();
  await frame();
  const all = performance.now() - t1;
  const t2 = performance.now();
  $W.act('从备份删除').click();
  while (!$W.bar().startsWith('已跳过') && performance.now() - t2 < 20000) await frame();
  await frame();
  const decide = performance.now() - t2;
  const t3 = performance.now();
  $W.button('下一步').click();
  while (!($W.run('从备份删除') && $W.rows().length >= 5) && performance.now() - t3 < 20000) await frame();
  await frame();
  window.__tdScale = JSON.stringify({ open: Math.round(open),
    scroll: Math.round(dts[Math.floor(dts.length * 0.95)]), worst: Math.round(dts.at(-1)),
    all: Math.round(all), decide: Math.round(decide),
    next: Math.round(performance.now() - t3), rows: $W.rows().length, plan: $W.\$('.tidy-run-sum', $W.run('从备份删除'))?.textContent });
} catch (e) { window.__tdScale = JSON.stringify({ error: e.message }); } })(); true" >/dev/null
expect "量完 5000 处" "window.__tdScale !== null"
print -r -- "  量到的：$(ab eval 'window.__tdScale')" # 过了也印：下回变慢，翻前几回的记录比
check "5000 处差异：打开 1 秒内、滚动 95% 的帧 0.1 秒内、全选和定从备份删除 0.3 秒内、到确认 0.5 秒内；只画看得见的几十行，原网站已没有的 500 条没跟着删（防：差异一多就卡住）" \
  "(() => { const m = JSON.parse(window.__tdScale); return m.open < 1000 && m.scroll < 100 && m.all < 300 && m.decide < 300 && m.next < 500 && m.rows < 60 \
  && m.plan === '4500 条 · 11251 GB'; })()"
ab eval "$W.button('返回修改').click()" >/dev/null
expect "返回修改" "!!$W.all()"
ab eval "$W.\$('.tidy-stage > .tidy-list', $W.sheet()).scrollTop = 0" >/dev/null
expect "滚回最上面" "$W.rows()[0]?.dataset.index === '0'"
ab eval "$W.\$('.tidy-row-main', $W.rows()[0]).focus()" >/dev/null
for i in {1..40}; do ab press ArrowDown >/dev/null; done
expect "按 40 下 ↓：焦点到第 41 行，那一行滚进眼里（防：只画着几十行，往下走到没画的就丢了焦点）" \
  "document.activeElement?.parentElement?.dataset.index === '40' \
  && (() => { const l = $W.box($W.\$('.tidy-stage > .tidy-list', $W.sheet())), r = $W.box(document.activeElement); return r.top >= l.top - 0.5 \
  && r.bottom <= l.bottom + 0.5; })()"
ab eval "$W.\$('.tidy-stage > .tidy-list', $W.sheet()).scrollTop = 100000" >/dev/null
expect "用触控板滚到很远：还是只有一行能 Tab 停，就在眼前（防：Tab 停的那行没画，Tab 进不了列表）" \
  "(() => { const stops = $W.rows().filter((r) => r.querySelector('.tidy-row-main').tabIndex === 0); if (stops.length !== 1) return false; \
  const l = $W.box($W.\$('.tidy-stage > .tidy-list', $W.sheet())), r = $W.box(stops[0]); return r.bottom > l.top && r.top < l.bottom; })()"
ab press Escape >/dev/null
expect "Esc 关上" "!$W.sheet()"
