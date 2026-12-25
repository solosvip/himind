// 收件箱那一页（公众号这条线第 09、17 张，样子照第 12 张 2026-12-09 看定的）：列表那一栏一条一行，左边是哪个来源的图标，中间是「公众号文章」
// 或「@账号 的推文」、「网页 · 网站名」（手机只发来链接，标题要打开才知道；推文是 himind 拿不全的那几条），下面一行小字是什么时候从哪儿发来的、链接；
// 右边「在 Chrome 中打开」和「更多」（拷贝链接、移出收件箱）。
// GitHub 的项目（GitHub这条线第 05 张）、哔哩哔哩的视频和动态、专栏（哔哩哔哩这条线第 10 张）、Instagram 的帖子（Instagram这条线第 08 张）himind 自己去收：小字最前面写走到哪了（FetchNote），
// 没收成的写为什么，右边是「重试」，「在 Chrome 中打开」收进「更多」；再试也没用、要在 Chrome 里打开才存得了的，右边直接是「在 Chrome 中打开」。
// 插件存好了，那一行自己移走。空着时写清楚这里放什么。没处点保存的地址不进来，哪儿都不提。
import type { WaitingLink, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Button, EmptyState, ListRow, openMenu, RowButton, RowList, showToast } from '../../parts';
import { agoText } from '../../shared';
import { sourceById } from '../../sources';
import { FetchNote } from './FetchNote';
import type { InboxHandle } from './useInbox';
import './inbox.css';

/** 要用户自己在 Chrome 里打开的：himind 不去收的，和收不了、再试也没用的 */
const needsChrome = ({ fetch }: WaitingLink) => !fetch || (fetch.state === 'failed' && !fetch.canRetry);

const linkText = (url: string) => url.replace(/^https?:\/\/(www\.)?/, '');

/**
 * 这一行的标题：公众号写「公众号文章」，小红书「小红书笔记」，抖音「抖音视频」，Reddit「Reddit 帖子」，YouTube「YouTube 视频」；
 * 推文写「@账号 的推文」，链接里没有账号的（x.com/i/status/…）写「推文」；GitHub 写「GitHub 项目 · 名字」；普通网页写「网页 · 网站名」；
 * 哔哩哔哩写「哔哩哔哩视频」「哔哩哔哩专栏」（老专栏的网址）「哔哩哔哩动态」（现在专栏和动态的网址一个写法，打开才分得出）；
 * Instagram 写「Instagram 帖子」「Instagram 短视频」（分享链接里也写着是哪种）
 */
export function waitingTitle(one: Pick<WaitingLink, 'source' | 'url' | 'site'>): string {
  if (one.source === 'wechat') return '公众号文章';
  if (one.source === 'xhs') return '小红书笔记';
  // 抖音的图文作品（第 06 张）记的是图文页 /note/：写「抖音图文」；作品页、短链接写「抖音视频」
  if (one.source === 'douyin') return one.url.startsWith('https://www.douyin.com/note/') ? '抖音图文' : '抖音视频';
  if (one.source === 'reddit') return 'Reddit 帖子';
  if (one.source === 'youtube') return 'YouTube 视频';
  if (one.source === 'github') return `GitHub 项目 · ${one.url.split('/').pop() ?? ''}`;
  if (one.source === 'ins') return `Instagram ${/\/reel\//.test(one.url) ? '短视频' : '帖子'}`;
  if (one.source === 'bili') return `哔哩哔哩${one.url.includes('/video/') ? '视频' : one.url.includes('/read/') ? '专栏' : '动态'}`;
  if (one.source === 'web') return one.site ? `网页 · ${one.site}` : '网页';
  if (one.source === 'x') {
    const handle = /^https:\/\/x\.com\/([A-Za-z0-9_]{1,15})\/status\//.exec(one.url)?.[1];
    return handle && handle !== 'i' ? `@${handle} 的推文` : '推文';
  }
  return sourceById(one.source)?.name ?? '';
}

export function InboxPage({ shell, inbox }: { shell: WindowShell; inbox: InboxHandle }) {
  const now = new Date();
  if (inbox.links.length === 0)
    return (
      <div className="inbox-empty">
        <EmptyState icon="inboxIn" title="收件箱是空的" note="手机发来、尚未保存的链接，以及未能保存的 GitHub 星标会放在这里，保存后自动移出。" />
      </div>
    );

  const fail = (what: string, message: string) => showToast(`${what}：${message}`, { icon: 'alert' });
  const open = async (one: WaitingLink) => {
    const result = await shell.phone.openInChrome(one.url);
    if (!result.ok) showToast(result.message, { icon: 'alert' });
  };
  const restore = async (one: WaitingLink) => {
    const result = await inbox.restore(one.url);
    if (!result.ok) fail('未能撤销', result.message);
  };
  const retry = async (one: WaitingLink) => {
    const result = await inbox.retry(one.url);
    if (!result.ok) fail('未能重试', result.message);
  };
  const remove = async (one: WaitingLink) => {
    const result = await inbox.remove(one.url);
    if (!result.ok) return fail('未能移出收件箱', result.message);
    showToast('已移出收件箱', { actions: [{ label: '撤销', onClick: () => void restore(one) }] });
  };
  const more = (one: WaitingLink, at: HTMLElement) =>
    openMenu(
      at,
      [
        ...(!needsChrome(one) ? [{ label: '在 Chrome 中打开', onSelect: () => void open(one) }] : []),
        { label: '拷贝链接', onSelect: () => (shell.copyText(one.url), showToast('已拷贝链接')) },
        { label: '移出收件箱', onSelect: () => void remove(one) },
      ],
      { align: 'end' },
    );

  return (
    <RowList className="inbox-list" aria-label="收件箱">
      {inbox.links.map((one) => {
        const source = sourceById(one.source);
        return (
          <ListRow key={one.url} className="inbox-row" data-url={one.url}>
            <span className="inbox-site">{source && <Icon name={source.icon} size="md" />}</span>
            <div className="inbox-body">
              <div className="inbox-title">{waitingTitle(one)}</div>
              <div className="inbox-meta">
                {one.fetch && <FetchNote fetch={one.fetch} now={now} />}
                <span>{agoText(one.receivedAt, now)}</span>
                <span>来自 {one.from}</span>
                <span className="inbox-link" data-content="">
                  {linkText(one.url)}
                </span>
              </div>
            </div>
            <div className="inbox-acts">
              {needsChrome(one) && (
                <Button size="sm" onClick={() => void open(one)}>
                  在 Chrome 中打开
                </Button>
              )}
              {one.fetch?.canRetry && (
                <Button size="sm" onClick={() => void retry(one)}>
                  重试
                </Button>
              )}
              <RowButton icon="more" label="更多" aria-haspopup="menu" onClick={(event) => more(one, event.currentTarget)} />
            </div>
          </ListRow>
        );
      })}
    </RowList>
  );
}
