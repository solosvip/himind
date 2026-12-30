// 框里放着的条件：一颗颗小胶囊，点 × 去掉。先后是来源、分类、作者、收藏时间。
import { categoryIcon } from '../../categories';
import type { IconName } from '../../icons';
import { KB } from '../../nav';
import { Avatar, Tag } from '../../parts';
import { KIND_NAME, remove, type Conditions, type Kind, type PickData, type PickNames } from '../../search';
import { sourceById } from '../../sources';

export interface BarChipsProps {
  query: Conditions;
  data: PickData;
  names: PickNames;
  onChange(query: Conditions): void;
}

export function BarChips({ query, data, names, onChange }: BarChipsProps) {
  const { source, category, author, time } = query, who = data.authors.find((one) => one.author.id === author)?.author;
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
