// 框里放着的条件：一颗颗小胶囊，点 × 去掉。摆着一屏等他点的，写已经选了几项。先后是来源、分类、作者、收藏时间。拿着选中的一段字（⌘J）时只有它这一颗，带着页面上写好的标注时前面写有几处。
import { categoryIcon } from '../../categories';
import type { IconName } from '../../icons';
import { KB } from '../../nav';
import { Avatar, Tag } from '../../parts';
import { KIND_NAME, remove, type Conditions, type Kind, type PickData, type PickNames } from '../../search';
import { sourceById } from '../../sources';
import { dropQuote, type Quoted } from './bar';

/** 胶囊里最多放这么多字，再长也看不见 */
const SHOWN = 60;

export interface BarChipsProps {
  query: Conditions;
  quote: Quoted | null;
  /** 带着几处标注 */
  noted: number;
  /** 摆着的一屏里选了几项 */
  ticked: number;
  data: PickData;
  names: PickNames;
  onChange(query: Conditions): void;
}

export function BarChips({ query, quote, noted, ticked, data, names, onChange }: BarChipsProps) {
  const { source, category, author, time } = query, who = data.authors.find((one) => one.author.id === author)?.author;
  if (ticked) return <span className="askbar-noted">已选 {ticked} 项</span>;
  if (quote !== null || noted) {
    return (
      <>
        {noted > 0 && <span className="askbar-noted">{noted} 处标注</span>}
        {quote !== null && (
          <span className="askbar-chip" data-content="">
            <Tag icon="quote" keepFocus onRemove={dropQuote} removeLabel="移除选中的内容">{quote.text.replace(/\s+/g, ' ').slice(0, SHOWN)}</Tag>
          </span>
        )}
      </>
    );
  }
  // 分类、作者的名字是用户、作者自己起的（写法检查不管，data-content）
  const chip = (kind: Kind, label: string, icon: IconName) => (
    <span key={kind} className="askbar-chip" data-content={kind === 'author' || kind === 'category' ? '' : undefined}>
      <Tag
        icon={icon}
        lead={kind === 'author' && who ? <Avatar src={who.avatar} name={who.name} seed={who.handle} size="xs" /> : undefined}
        keepFocus
        onRemove={() => onChange(remove(query, kind))}
        removeLabel={`移除${KIND_NAME[kind]}：${label}`}
      >
        {label}
      </Tag>
    </span>
  );
  return (
    <>
      {source !== null && chip('source', names.source(source) ?? source, source === KB ? 'library' : (sourceById(source)?.icon ?? 'search'))}
      {category !== null && chip('category', names.category(category) ?? '分类', categoryIcon(data.categories.find((one) => one.id === category)))}
      {author !== null && chip('author', who?.name ?? names.author(author) ?? '作者', 'people')}
      {time !== null && chip('time', time, 'clock')}
    </>
  );
}
