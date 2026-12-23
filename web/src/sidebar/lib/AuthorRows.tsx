// 侧栏里作者那一节（第 14 张工单；界面整理第 04 张，2026-12-22 用户看小样定只留这些）：置顶的几个（最近收藏的在上），再一行「全部作者」去作者目录，
// 别的作者都在目录里找，在那里也能置顶到这里。没有小标题：头像和「全部作者」已经说明白了。
// 一个作者一行：小头像、名字、存了几条；悬停时数字的位置换成图钉（置顶到这里、取消置顶）。点了去他的作者页；侧栏是最上一层，不出「‹」。
// 来源没有作者（自己拖进来的视频、文件）就没有这一节；还一个作者都没有（只存了链接）也不出。
import type { Author } from '../../bridge';
import { pinnedAuthors, type Authors } from '../../authors';
import { authorPage, directoryPage, navGo, pageKey, type Page } from '../../nav';
import { Avatar, NavRow, RowButton } from '../../parts';
import { directoryTitle, type Source } from '../../sources';

export function AuthorRows({ page, source, authors }: { page: Page; source: Source; authors: Authors }) {
  const all = authors.list;
  const title = directoryTitle(source);
  if (!source.authorTitle || !title || !all || all.length === 0) return null;
  const here = pageKey(page);
  const go = (to: Page) => navGo(to, { root: true });
  const row = (author: Author) => {
    const to = authorPage(page.source, author.id);
    return (
      <div key={author.id} className="sb-cat sb-author" data-author-id={author.id}>
        <NavRow
          lead={<Avatar src={author.avatar} name={author.name} seed={author.handle} size="xs" />}
          label={author.name}
          count={author.count}
          // 名字是用户收的内容，界面写法的检查不管它（中英文之间空不空一格照原样）
          data-content=""
          data-scope={`作者/${author.id}`}
          selected={pageKey(to) === here}
          onClick={() => go(to)}
        />
        <RowButton
          className="sb-more"
          size="sm"
          icon="pin"
          label={author.pinned ? '取消置顶' : '置顶到此处'}
          pressed={author.pinned}
          onClick={() => authors.pin(author, !author.pinned)}
        />
      </div>
    );
  };
  const directory = directoryPage(page.source);
  const pinned = pinnedAuthors(all);
  // 正看着没置顶的作者、作者目录：都算在「全部作者」里
  const onPinned = pinned.some((one) => pageKey(authorPage(page.source, one.id)) === here);
  const inDirectory = pageKey(directory) === here || (page.path[0] === directory.path[0] && !onPinned);
  return (
    <div className="sb-scope-gap">
      {pinned.map(row)}
      <NavRow icon="people" label={title} count={all.length} data-scope="作者" selected={inDirectory} onClick={() => go(directory)} />
    </div>
  );
}
