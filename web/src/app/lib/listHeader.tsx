// 列表最上面摆什么（从 App.tsx 拆出来）：搜索结果是对得上的作者、只搜到比较接近的时那一句，废纸篓是说明和「清空」，归档是一句说明，一个分类里是「找出可能属于这里的」那一行，
// 作者页是资料卡；别的没有。回 null 就是没有：列表照它有没有定第一条从哪排起，所以不做成组件。
import type { ReactNode } from 'react';
import { AuthorProfile, type AuthorProfileProps, type SourcedAuthor } from '../../authors';
import type { Binned, WindowShell } from '../../bridge';
import type { FeedScope, FeedState } from '../../item-list';
import { authorPage, navGo } from '../../nav';
import { SearchAuthors, type SearchQuery } from '../../search';
import { ArchiveNote, NearNote, TrashNote } from './TrashNote';

export interface ListHeaderInput {
  shell: WindowShell;
  search: SearchQuery | null;
  found: readonly SourcedAuthor[];
  trash: Binned;
  onEmpty(): void;
  scope: FeedScope;
  filter: AuthorProfileProps['filter'];
  items: FeedState;
  findNote(category?: number): ReactNode;
  author: AuthorProfileProps['author'] | undefined;
  profile: AuthorProfileProps['profile'];
  onPin: AuthorProfileProps['onPin'];
}

export function listHeader({ shell, search, found, trash, onEmpty, scope, filter, items, findNote, author, profile, onPin }: ListHeaderInput): ReactNode {
  const ready = items.status === 'ready';
  if (search) {
    return (
      <>
        <SearchAuthors authors={found} q={search.q} onOpen={(from, id) => navGo(authorPage(from, id))} />
        {items.near && items.total > 0 && <NearNote />}
      </>
    );
  }
  if (trash === 'archived') return items.total > 0 && <ArchiveNote />;
  if (trash) return items.total > 0 && <TrashNote onEmpty={onEmpty} />;
  if (scope.category === 'none' || (scope.category !== undefined && (filter || (ready && items.total > 0)))) {
    return findNote(scope.category === 'none' ? undefined : scope.category);
  }
  if (!author) return null;
  return (
    <AuthorProfile author={author} profile={profile} filter={filter} count={ready ? items.total : null}
      onPin={onPin} onOpenHome={(url) => shell.openLink(url)} />
  );
}
