# 网页检查：助手替他点的、带他去的（助手第 13、14 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell 和 $S）。
# 撤不回来的先备好、点了才做，连点两下、取消、停下、没做成（1）；说了就做的当场变、能撤，设置那一页开着也跟着变（2）；
# 带他去哪一页、打开哪一条，走开了不拽（3）；后台说得出的每一页都走一遍（4）。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
deed_tools=$(cat <<'JS'
window.__dd = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const bar = () => S.$('.askbar'), grey = () => S.$('.askbar input').placeholder;
  const open = () => bar().hasAttribute('data-open'), busy = () => bar().hasAttribute('data-busy');
  const rows = () => S.$$('.ask-deed'), last = () => rows().at(-1), goes = () => S.$$('.ask-refs .ask-ref');
  const acts = (row = last()) => [...row.querySelectorAll('button')].map((one) => one.textContent);
  const told = (row = last()) => [row.dataset.state, ...[...row.querySelectorAll('b, small')].map((one) => one.textContent)].join('|');
  const act = (name, row = last()) => [...row.querySelectorAll('button')].find((one) => one.textContent === name).click();
  const say = (text) => {
    const input = S.$('.askbar input');
    // 展开着时 ⌘J 是收起来
    if (open()) input.focus();
    else window.dispatchEvent(new KeyboardEvent('keydown', { key: 'j', code: 'KeyJ', metaKey: true, bubbles: true, cancelable: true }));
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, text);
    input.dispatchEvent(new Event('input', { bubbles: true }));
    setTimeout(() => input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true })), 60); };
  const more = () => S.$('.askbar-more').click(), fold = () => S.$('.ask-bar [aria-label=收起]').click();
  const binned = () => F.items.filter((one) => one.source === 'x' && one.trashed).length;
  // 窗口现在画的是哪种纸（它自己记在本机的那份）
  const paper = () => JSON.parse(localStorage.getItem('himind.paper')).paper;
  const filter = () => S.$('.list-pane .segmented-option[aria-checked=true]')?.textContent ?? null;
  const go = (source) => S.$('.sb-nav [data-source="' + source + '"]').click();
  /** 一页页走：跟助手说一句，它带着去，记下停在哪一页 */
  const walk = async (pages) => {
    const at = {}, rest = (ms) => new Promise((done) => setTimeout(done, ms));
    for (const [n, { say: name, title, going }] of pages.entries()) {
      F.assistant.outcome = { answer: '到了。', deeds: [{ id: 9000 + n, title, state: 'done', going }] };
      const had = F.assistant.talk.length;
      say('带我去这一页，第 ' + (n + 1) + ' 页');
      for (let k = 0; k < 60 && (F.assistant.talk.length === had || busy()); k++) await rest(50);
      await rest(80);
      at[name] = S.title();
    }
    window.__walked = at;
  };
  return { S, F, bar, open, busy, grey, rows, last, goes, acts, told, act, say, more, fold, binned, paper, filter, go, walk };
})();
true
JS
)
D=window.__dd
open_deeds() {
  open_shell "$1"
  ab eval "$deed_tools; $D.F.ai.uses.assistant = 'm00000002'" >/dev/null
}

if section 1 点了才做; then
open_deeds "?sources=all"
ab eval "window.__bin = $D.binned(); $D.say('清空 X 的废纸篓')" >/dev/null
expect "撤不回来的先备好：框自己展开，写着做什么、为什么要点，两颗按钮，废纸篓一条没少（防：说一句就清空了，找不回来）" \
  "$D.open() && $D.told() === 'waiting|清空废纸篓：X|彻底删除后找不回来' && $D.acts().join() === '取消,执行' && $D.binned() === window.__bin && window.__bin > 0 \
  || JSON.stringify([$D.open(), $D.rows().length && $D.told(), $D.binned()])"
check "按钮排在右边、不折行，和指着的几样一样宽；字不碰按钮" "(() => {
  const row = $D.last(), [no, yes] = [...row.querySelectorAll('button')].map((one) => one.getBoundingClientRect()), box = row.getBoundingClientRect();
  const words = row.querySelector('.ask-deed-words').getBoundingClientRect();
  return Math.round(no.top) === Math.round(yes.top) && yes.right <= box.right && words.right <= no.left && box.height === 48
    || JSON.stringify([box.height, no.top, yes.top]); })()"
ab eval "$pace.hold('assistant'); $D.last().querySelectorAll('button')[1].click(); $D.last().querySelectorAll('button')[1].click()" >/dev/null
expect "点了执行：正在处理，能停；连点两下只算一下，也不弹出错（防：手快点两下，清两回）" \
  "$D.told() === 'doing|清空废纸篓：X|正在处理' && $D.acts().join() === '停止' && !$S.\$('.toast') || $D.told()"
check "在做和等着点的时候，那一行一样高（防：点一下，整个框往下缩一截）" "$D.last().getBoundingClientRect().height === 48"
ab eval "$pace.release('assistant')" >/dev/null
expect "做完：写着已完成，没有按钮了，废纸篓真的空了" "$D.told() === 'done|清空废纸篓：X|已完成' && !$D.acts().length && $D.binned() === 0 || $D.told()"
ab eval "$D.say('再清空一回')" >/dev/null
expect "（又备了一回）" "$D.rows().length === 2 && $D.told().startsWith('waiting') && !$D.busy()"
ab eval "$D.act('取消')" >/dev/null
expect "点了取消：写着已取消，按钮收起来（防：取消了还能点执行）" "$D.told() === 'declined|清空废纸篓：X|已取消' && !$D.acts().length"
ab eval "$D.say('第三回，清空')" >/dev/null
expect "（第三回备好了）" "$D.rows().length === 3 && $D.told().startsWith('waiting') && !$D.busy()"
ab eval "$pace.hold('assistant'); $D.act('执行')" >/dev/null
expect "（在做）" "$D.told().startsWith('doing')"
ab eval "$D.act('停止')" >/dev/null
expect "停得下来，写着已停止" "$D.told() === 'failed|清空废纸篓：X|已停止' || $D.told()"
ab eval "$pace.release('assistant')" >/dev/null
ab eval "$D.say('帮我断开 Telegram 机器人')" >/dev/null
expect "没做成的写原因（防：它说好了，其实没断开）" "$D.told() === 'failed|断开 Telegram|无法连接 Telegram，请检查网络' && $D.open() || $D.told()"
ab eval "$D.fold(); $pace.hold('assistant'); $D.say('清空 X 的废纸篓')" >/dev/null
expect "（在处理）" "$D.busy() && $D.F.assistant.talk.length === 5"
ab eval "$pace.step('assistant'); $D.go('xhs')" >/dev/null
expect "（走开了）" "$S.title() !== '全部推文' && $D.busy()"
ab eval "$pace.release('assistant')" >/dev/null
expect "备好的时候人走开了：不弹开，框上写着有一项等着点（防：看着别的，不知道还差他一下）" "!$D.busy() && !$D.open() && $D.grey() === '1 项操作待确认' || $D.grey()"
for width in 760 520; do
  ab set viewport $width 800 >/dev/null
  ab eval "$D.open() || $D.more()" >/dev/null
  expect "$width 宽：两颗按钮、那行字都在框里" "$D.open() && !$S.animating() && $D.last().scrollWidth <= $D.last().clientWidth && $D.acts().length === 2"
done
ab set viewport 1440 900 >/dev/null
no_page_errors "助手替他点：点了才做"
fi

if section 2 说了就做的; then
open_deeds "?sources=all"
ab eval "$D.say('把窗口换成米灰的纸')" >/dev/null
expect "说了就做：窗口当场换了纸，框收着写答的话，后面一颗「撤销」（防：后台改了，窗口还是旧的，要重开才变）" \
  "$D.paper() === 'mi' && !$D.open() && $D.grey() === '窗口已换成米灰的纸。' && !!$S.\$('.askbar-undo') || JSON.stringify([$D.paper(), $D.grey()])"
ab eval "$S.\$('.askbar-undo').click()" >/dev/null
expect "撤销：换回原来那种，写着已撤销" "$D.paper() === 'white' && $D.grey() === '已撤销修改' && !$S.\$('.askbar-undo') || JSON.stringify([$D.paper(), $D.grey()])"
ab eval "$S.\$('[data-foot=settings]').click(); setTimeout(() => $S.\$('.sb [data-tab=外观]').click(), 200)" >/dev/null
expect "（在设置的外观那一页）" "$S.title() === '外观' && !!$S.\$('.set-paper[aria-checked=true]')"
ab eval "window.__paper = $S.\$('.set-paper[aria-checked=true]').textContent; $D.say('换成米灰的纸')" >/dev/null
expect "开着设置那一页说：那一页选着的也跟着变（防：窗口变了，设置里还写着旧的）" \
  "(() => { const now = $S.\$('.set-paper[aria-checked=true]').textContent; return now !== window.__paper && now.includes('米灰') || now; })()"
ab eval "$D.more()" >/dev/null
expect "展开看：那一行后面是「撤销」" "$D.open() && $D.told() === 'done|改外观：米灰' && $D.acts().join() === '撤销' || $D.told()"
ab eval "$D.act('撤销')" >/dev/null
expect "在这里也撤得了" "$D.told() === 'undone|改外观：米灰|已撤销' && $D.paper() === 'white' || $D.told()"
no_page_errors "助手替他点：说了就做的"
fi

if section 3 带他去; then
open_deeds "?sources=all&projects=12&prompts=12&films=6"
ab eval "$D.say('帮我打开备份设置')" >/dev/null
expect "说一句，窗口换到那一页，框收着写到哪了（防：只告诉他在哪，还要自己去翻）" "$S.title() === '备份' && !$D.busy() && !$D.open() && $D.grey().startsWith('已打开') || $S.title()"
ab eval "$S.\$('.sb-back, .sb-scope [data-back], .sb-nav [data-back]')?.click(); $S.navKey('back')" >/dev/null
expect "「‹」退得回来" "$S.title() === '全部推文' || $S.title()"
ab eval "$pace.hold('assistant'); $D.say('帮我打开外观设置')" >/dev/null
expect "（在处理）" "$D.busy()"
ab eval "$D.go('xhs')" >/dev/null
expect "（走开看别的了）" "$S.title() !== '全部推文' && $S.title() !== ''"
ab eval "window.__title = $S.title(); $pace.release('assistant')" >/dev/null
expect "它才答完：不拽回去（防：正看着小红书，窗口自己跳走）" "!$D.busy() && $S.title() === window.__title"
ab eval "$D.more()" >/dev/null
expect "展开，那一行还在" "$D.open() && $D.goes().at(-1).textContent === '设置 › 外观'"
ab eval "$D.goes().at(-1).click()" >/dev/null
expect "点它就去" "$S.title() === '外观'"
ab eval "$D.fold(); $D.say('去看看标了星的')" >/dev/null
expect "去来源的一页，先定好只看星标（防：到了那一页还要自己再点一下）" "$S.title() === '全部推文' && $D.filter() === '星标' && !$D.busy() || JSON.stringify([$S.title(), $D.filter()])"
ab eval "$S.\$\$('.list-pane .segmented-option')[0].click()" >/dev/null
expect "（换回全部）" "$D.filter() === '全部' && $S.rows().length > 2"
ab eval "$D.say('去看看标了星的')" >/dev/null
expect "本来就在那一页的，当场换成星标" "$D.filter() === '星标' && !$D.busy() && $S.rows().length > 0"
ab eval "$D.say('打开视频提示词')" >/dev/null
expect "提示词那一页，停在视频那一类" \
  "$S.title().startsWith('提示词') && $S.\$('[role=tab][data-kind=video]')?.getAttribute('aria-selected') === 'true' && !$D.busy() || $S.title()"
ab eval "$D.go('x')" >/dev/null
expect "（回到推文）" "$S.title() === '全部推文' && $S.rows().length > 0"
ab eval "$S.rows()[0].click()" >/dev/null
expect "（开着一条）" "$S.detail() === 'split' && !$S.animating()"
ab eval "$D.say('在浏览器里打开这条')" >/dev/null
expect "（说的是正开着的这条）" "(window.__opened = $D.F.assistant.places.at(-1).item) > 0 && !$D.busy()"
expect "在浏览器里打开原来那一页，窗口不动" "$S.sentLast('open')?.url === $D.F.items.find((one) => one.id === window.__opened).url && $S.title() === '全部推文' \
  || JSON.stringify([$S.sentLast('open'), window.__opened])"
ab eval "$D.say('在访达里显示这条')" >/dev/null
expect "在访达里显示它" "$D.F.revealed.at(-1) === window.__opened || JSON.stringify($D.F.revealed)"
no_page_errors "助手替他点：带他去"
fi

if section 4 每一页都去得了; then
open_deeds "?sources=all&projects=12&prompts=12&films=6"
ab eval "void $D.walk($(<$here/../../app/Tests/Samples/AssistantPages.json))" >/dev/null
expect "后台说得出的每一页都走到了，没有一页是空标题（防：说「打开给其他 AI 用」，窗口停着不动）" \
  "!!window.__walked && Object.values(window.__walked).every(Boolean) || JSON.stringify(window.__walked)"
check "设置的十二页各到各的" "(() => {
  const wrong = Object.entries(window.__walked).filter(([name, title]) => name.startsWith('设置/') && title !== (name === '设置/ai功能' ? 'AI 功能' : name.slice(3)));
  return !wrong.length || JSON.stringify(wrong); })()"
check "知识库、提示词、收件箱、报告、改动、每日检查各到各的" "(() => {
  const at = window.__walked, all = ['知识库/待归类', '知识库/最近更新', '提示词/废纸篓', '收件箱', '报告', '报告/废纸篓', '改动', '每日检查', 'X/没分类', 'X/废纸篓', 'X/作者'];
  return new Set(all.map((one) => at[one])).size >= all.length - 1 || JSON.stringify(all.map((one) => [one, at[one]])); })()"
no_page_errors "助手替他点：每一页"
fi
