// 只存了链接、内容还没拿到的一条（第 24 张：手机交来的链接后台补不全时，列表里标「待补全」）。
// 照 DESIGN.md「状态安静」：不画红点、不换底色，只把正文换成一句浅色的说明和「打开原帖」；
// 认得账号的放那个人的单字头像、名字那一行写 @账号，不认得的放方一点的链接图标块。
// 用插件再存一次，后台说这条变了，列表重新要回来就是一条普通推文（TweetRow）。改了这里的样子，rowHeight.ts 照着改。
import type { Item } from '../../bridge';
import { Avatar, TextLink } from '../../parts';
import { agoText, PENDING_NOTE, pendingTitle } from '../../shared';

export function PendingTweet({ item, now }: { item: Item; now: Date }) {
  const known = item.authorHandle !== '';
  return (
    <>
      {known ? (
        <Avatar className="item-row-avatar" src={null} name={item.authorHandle} seed={item.authorHandle} size="md" />
      ) : (
        <Avatar className="item-row-avatar" src={null} name="" icon="link" size="md" />
      )}
      <div className="item-row-body">
        <div className="item-row-head">
          <span className="item-row-name">{pendingTitle(item.authorHandle)}</span>
          <span className="item-row-facts" data-stay="">
            <time className="item-row-time" dateTime={item.publishedAt.toISOString()}>
              {agoText(item.publishedAt, now)}
            </time>
          </span>
        </div>
        <p className="item-row-rest item-row-pending">{PENDING_NOTE}</p>
        <TextLink className="item-row-open" href={item.url} onClick={(event) => event.stopPropagation()}>
          打开原帖
        </TextLink>
      </div>
    </>
  );
}
