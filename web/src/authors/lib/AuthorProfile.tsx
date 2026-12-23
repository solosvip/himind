// 作者页最上面的资料卡（新原型 推特.js 的 profile）：横幅、大头像压在横幅上，右上「置顶」「打开主页」，名字、@账号、简介，
// 下面几条、最近收藏于什么时候。条数属于这个作者，写在这里、不写在工具栏；第一项跟着筛选变：全部时是收藏数，未读、星标时是那一类几条。
// 横幅还没有头图（以后下载 X 的头图再说），先把头像放大再糊成一片颜色，每个作者都不一样；连头像都没有的，铺头像的底色。
// 简介要了才有（useProfile）：没要到、没写简介，那一段就不画。
// 资料卡滚上去以后，工具栏上淡入头像和名字（外壳的 titleAfter 看 data-author-head）。
import type { Author, Filter, Profile } from '../../bridge';
import { Avatar, avatarTone, Button, Picture } from '../../parts';
import { agoText } from '../../shared';
import './authors.css';

const WORD: Record<Filter | 'all', string> = { all: '收藏', unread: '未读', starred: '星标', kb: '已入库' };

export interface AuthorProfileProps {
  author: Author;
  profile: Profile | null;
  filter?: Filter;
  /** 这张列表（跟着筛选）几条；还没要到时写作者一共几条 */
  count: number | null;
  onPin(author: Author, pinned: boolean): void;
  onOpenHome(url: string): void;
}

export function AuthorProfile({ author, profile, filter, count, onPin, onOpenHome }: AuthorProfileProps) {
  const shown = count ?? (filter ? null : author.count);
  return (
    <section className="profile" data-author-head="" aria-label={`${author.name}的资料`}>
      <div className="profile-banner" data-tone={avatarTone(author.handle)} aria-hidden>
        {author.avatar && <Picture className="profile-banner-blur" src={author.avatar} edge={false} />}
      </div>
      <div className="profile-body">
        <div className="profile-avatar">
          <Avatar src={author.avatar} name={author.name} seed={author.handle} size="xl" />
        </div>
        <div className="profile-actions">
          <Button icon="pin" data-act="pin" aria-pressed={author.pinned} onClick={() => onPin(author, !author.pinned)}>
            {author.pinned ? '取消置顶' : '置顶'}
          </Button>
          <Button icon="external" data-act="home" disabled={!profile} onClick={() => profile && onOpenHome(profile.url)}>
            打开主页
          </Button>
        </div>
        {/* 名字、简介是用户收的内容（界面写法的检查不管它） */}
        <h2 className="profile-name" data-content="">
          {author.name}
        </h2>
        <div className="profile-handle" data-content="">
          @{author.handle}
        </div>
        {profile?.bio && (
          <p className="profile-bio" data-content="">
            {profile.bio}
          </p>
        )}
        <div className="profile-stats">
          {shown !== null && (
            <span>
              <b>{shown}</b>
              {WORD[filter ?? 'all']}
            </span>
          )}
          <span className="profile-last">最近收藏于 {agoText(author.lastSaved, new Date())}</span>
        </div>
      </div>
    </section>
  );
}
