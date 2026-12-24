// 相近的项目的检查（projectRelated.sh）在页面里用的小工具：打开项目、那一块里有哪几个、点过去以后停在哪。
window.__nr = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const d = (sel) => S.$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => [...S.$$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`)];
  const rect = (el) => el.getBoundingClientRect();
  const wall = () => S.$('.list-pane .scroller');
  const card = (name) => [...S.$$('.project-list .note-card')].find((one) => one.querySelector('.project-name').textContent === name);
  const ones = () => dd('.project-near-one');
  const says = () => ones().map((one) => one.querySelector('.project-name').textContent).join('|');
  const go = (name) => ones().find((one) => one.querySelector('.project-name').textContent === name).click();
  const name = () => d('.project-detail-name')?.textContent ?? null;
  const back = () => d('.tb [data-act="back"]');
  /** 开着哪个、工具栏「‹」写着退回哪个、墙上圈着哪个 */
  const where = () =>
    [name(), back()?.getAttribute('aria-label') ?? null, S.$('.project-list .note-card[data-selected] .project-name')?.textContent ?? null].join(' / ');
  const at = (text) => where() === text && !S.animating();
  /** 墙上圈着的那张整张露在眼里 */
  const seen = () => {
    const one = rect(S.$('.project-list .note-card[data-selected]')), box = rect(wall());
    return one.top >= box.top && one.bottom <= box.bottom;
  };
  /** 那一块夹在话题和说明书中间 */
  const between = () =>
    rect(d('.project-near')).top > rect(d('.project-detail-topics')).bottom && rect(d('.project-near')).bottom < rect(d('.project-readme')).top;
  /** 几个封面左边在几条线上：一列一条 */
  const columns = () => new Set(dd('.project-near-cover').map((one) => Math.round(rect(one).left))).size;
  /** 最左那条线和名字对齐，封面都是 2:1，字没有一个伸出这一栏 */
  const tidy = () => {
    const covers = dd('.project-near-cover').map(rect), left = Math.min(...covers.map((one) => one.left)), edge = rect(d('.project-detail')).right;
    return Math.abs(left - rect(d('.project-detail-name')).left) < 0.5 && covers.every((one) => Math.abs(one.width - 2 * one.height) < 0.5)
      && dd('.project-near-text').every((one) => rect(one).right <= edge + 0.5 && one.scrollWidth <= one.clientWidth);
  };
  /** 从现在起盯着：说明书画出来了、相近的还没出来，算一回 */
  const watch = () => {
    window.__early = 0;
    const look = () => d('.project-readme .md-body') && !d('.project-near') && (window.__early += 1);
    new MutationObserver(look).observe(S.$('.detail-pane'), { childList: true, subtree: true });
  };
  /** 从现在起一帧一帧盯着：详情有几帧不是铺满的 */
  const watchFull = () => {
    window.__left = 0;
    window.__frames = 0;
    const look = () => {
      window.__frames += 1;
      if (S.detail() !== 'full') window.__left += 1;
      requestAnimationFrame(look);
    };
    look();
  };
  const asked = () => F.sent.filter((one) => one.path?.startsWith('/v1/github/related')).length;
  const enter = () => S.$('.sb-nav [data-source="github"]').click();
  return { d, dd, wall, card, ones, says, go, name, back, where, at, seen, between, columns, tidy, watch, watchFull, asked, enter, F };
})(); true
