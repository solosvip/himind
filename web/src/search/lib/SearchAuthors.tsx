// 搜索结果最上面：名字、@账号或拼音首字母对得上的作者（第 18 张工单，新原型 推特.js 的 searchHead），按收藏多少排，最多 12 个，
// 一排横着滚；点一个去他的作者页。没有对得上的就不出这一块。
// 作者带着是哪个来源的（全部来源一起搜时是各来源的，搜索第 08 张），点了去他那个来源的作者页。
import { authorMatches, type SourcedAuthor } from '../../authors';
import { Avatar, Marked } from '../../parts';
import './search.css';

const MOST = 12;

export function SearchAuthors({ authors, q, onOpen }: { authors: readonly SourcedAuthor[]; q: string; onOpen(source: string, id: string): void }) {
  const t = q.trim().toLowerCase();
  const hits = t ? authors.filter((one) => authorMatches(one.author, t)).sort((a, b) => b.author.count - a.author.count) : [];
  if (!hits.length) return null;
  return (
    <section className="search-authors" aria-label="匹配的作者">
      <div className="search-authors-h">作者 · {hits.length}</div>
      <div className="search-authors-row">
        {hits.slice(0, MOST).map(({ source, author: one }) => (
          <button key={`${source}/${one.id}`} type="button" className="author-chip part-focus" data-content="" title={`${one.name} · ${one.count} 条`} onClick={() => onOpen(source, one.id)}>
            <Avatar src={one.avatar} name={one.name} seed={one.handle} size="sm" />
            <span className="author-chip-text">
              <b>
                <Marked text={one.name} words={[q.trim()]} />
              </b>
              <i>@{one.handle}</i>
            </span>
            <em>{one.count}</em>
          </button>
        ))}
      </div>
    </section>
  );
}
