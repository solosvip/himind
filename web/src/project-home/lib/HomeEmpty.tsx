// 墙空着的时候说什么（GitHub这条线第 11 张，照搬 HiGitHub 的 empty）：几样条件放在一起对不上时，逐个试试放宽哪一样就有结果，写在按钮上；
// 贴的网址没收过的，按一下就收（GitHub这条线第 12 张）；贴的不是项目的说清楚；一个都没收过的，去设置里填用户名。
import type { ReactNode } from 'react';
import { Button, EmptyState } from '../../parts';
import type { HomeView } from './derive';
import type { HomeFeed } from './homeFeed';
import type { Incoming } from './incoming';

export interface HomeEmptyProps {
  feed: HomeFeed;
  view: HomeView;
  /** 贴的这个项目已经在收了：走到哪了 */
  going: Incoming | undefined;
  /** 现在在哪个分类，写给人看 */
  categoryName: string | null;
  /** 这个分类里还没有的（只在这个分类里、没别的条件） */
  emptyCategory: ReactNode;
  onAnyTime(): void;
  onAnyCategory(): void;
  onAnyText(): void;
  onReset(): void;
  onVisit(url: string): void;
  /** 收这个项目 */
  onAdd(url: string): void;
  onStars(): void;
}

export function HomeEmpty(props: HomeEmptyProps) {
  const { feed, view, going, categoryName, emptyCategory, onAnyTime, onAnyCategory, onAnyText, onReset, onVisit, onAdd, onStars } = props;
  const { status, message, items } = feed.data.core.state;
  // 一个都没装着：还在取、后台没开时不能说「尚无项目」
  if (items.length === 0 && status === 'failed') return <EmptyState icon="alert" title="无法载入项目" note={message} />;
  if (items.length === 0 && status !== 'ready') return null;
  const { address, time, rest, narrowed, total } = view;
  const { filter } = feed.scope;
  if (address?.project) {
    const { owner, name, url } = address.project;
    const { state, why } = going?.fetch ?? {};
    const failed = state === 'failed', waiting = state !== undefined && !failed;
    return (
      <EmptyState
        icon="github"
        title={`${waiting ? '正在收藏' : failed ? '未能收藏' : '尚未收藏'} ${owner}/${name}`}
        note={waiting ? '完成后自动显示在这里。' : failed ? (why ?? '') : '按 ↩ 收藏，项目页的内容自动存到本机。'}
      >
        {!waiting && (
          <Button variant="primary" onClick={() => onAdd(url)}>
            {failed ? '重试' : '收藏此项目'}
          </Button>
        )}
        <Button icon="external" onClick={() => onVisit(url)}>
          在 GitHub 上打开
        </Button>
      </EmptyState>
    );
  }
  if (address) {
    const title = address.account ? `这是 ${address.account} 的主页，不是项目` : '这不是 GitHub 项目的网址';
    const note = address.account ? '打开其中一个项目，粘贴那一页的网址即可收藏。' : '粘贴 GitHub 项目主页的网址即可收藏。';
    return (
      <EmptyState icon="github" title={title} note={note}>
        <Button onClick={onReset}>清除</Button>
      </EmptyState>
    );
  }
  if (total === 0 && filter === undefined) {
    return (
      <EmptyState icon="github" title="尚无 GitHub 项目" note="填写 GitHub 用户名后，标过星的项目全部自动收藏，之后标星的也会自动收藏。">
        <Button variant="primary" onClick={onStars}>
          填写用户名
        </Button>
      </EmptyState>
    );
  }
  if (!narrowed) {
    return filter === 'unread' ? (
      <EmptyState icon="unread" title="没有未读的项目" note="新收藏的项目为未读，打开后标为已读。" />
    ) : (
      <EmptyState icon="star" title="没有星标的项目" note="在项目上点星形按钮或按 S 标星，已标星的显示在此处。" />
    );
  }
  if (emptyCategory && !time && !rest.trim() && !filter) return emptyCategory;
  const anyTime = time ? feed.relaxed(time.said ? { text: rest, range: null } : { range: null }) : 0;
  const anyCategory = categoryName === null ? 0 : feed.relaxed({ anyCategory: true });
  const anyText = rest.trim() && (time || categoryName !== null) ? feed.relaxed({ text: time?.said ?? '' }) : 0;
  const said = [rest.trim(), time?.label, categoryName].filter((one): one is string => Boolean(one));
  return (
    <EmptyState
      icon="search"
      title={said.length > 1 ? '没有同时符合这些条件的项目' : '没有找到项目'}
      note={said.length > 1 ? said.map((one) => `「${one}」`).join('、') : '可以描述用途、名称中的几个字母，或收藏的大致时间。'}
    >
      {anyTime > 0 && (
        <Button icon="clock" onClick={onAnyTime}>
          不限时间（{anyTime} 个）
        </Button>
      )}
      {anyCategory > 0 && (
        <Button icon="grid" onClick={onAnyCategory}>
          不限分类（{anyCategory} 个）
        </Button>
      )}
      {anyText > 0 && (
        <Button icon="search" onClick={onAnyText}>
          不限关键词（{anyText} 个）
        </Button>
      )}
      <Button variant="plain" onClick={onReset}>
        清除全部条件
      </Button>
    </EmptyState>
  );
}
