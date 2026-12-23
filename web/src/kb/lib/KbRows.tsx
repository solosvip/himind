// 知识库的条目列表（第 34 张工单，新原型 知识库.js 的 list、样式-知识库.css「条目列表」）：一条一块，最上面一行是条目类型、分类、收录于哪天；
// 衬线的标题、两行摘要；最下面是标签和从哪条收藏来的。点一条在右边打开（详情开着的那条是选中的灰块）。
// 一条都没有时说怎么才会有（这一段的条目都是进知识库来的）。
import type { ReactNode } from 'react';
import type { KbEntry } from '../../bridge';
import { Icon } from '../../icons';
import { EmptyState, ListRow, RowList, Tag } from '../../parts';
import { dayText } from './dayText';
import { typeIcon } from './kbList';
import './kb.css';

export interface KbRowsProps {
  entries: readonly KbEntry[];
  /** 详情开着的那条 */
  openId: number | null;
  /** 焦点在详情里：选中的灰块淡一档 */
  quiet: boolean;
  onOpen(entry: KbEntry): void;
  /** 这一页一条都没有时（不写是知识库还空着的那句） */
  empty?: ReactNode;
}

export function KbRows({ entries, openId, quiet, onOpen, empty }: KbRowsProps) {
  if (!entries.length) {
    return (
      empty ?? (
        <EmptyState icon="library" title="此分类中尚无条目" note="在任意收藏上点「进知识库」（或按 L），归入此分类的条目会显示在此处。" />
      )
    );
  }
  const now = new Date();
  return (
    <RowList className="kb-list" aria-label="知识库条目">
      {entries.map((entry) => (
        <ListRow key={entry.id} className="kb-row" data-id={entry.id} selected={entry.id === openId ? (quiet ? 'quiet' : true) : false} onClick={() => onOpen(entry)}>
          <div className="kb-row-top">
            <Tag icon={typeIcon(entry.type)}>{entry.type}</Tag>
            <span>{entry.dir}</span>
            <span className="kb-grow" />
            <span>{`收录于 ${dayText(entry.addedOn, now)}`}</span>
          </div>
          <div className="kb-row-title" data-content="">
            {entry.title}
          </div>
          <div className="kb-row-abs" data-content="">
            {entry.abstract}
          </div>
          {(entry.tags.length > 0 || entry.source) && (
            <div className="kb-row-foot">
              {entry.tags.map((tag) => (
                <span key={tag}>{`#${tag}`}</span>
              ))}
              {entry.source && (
                <span className="kb-src">
                  <Icon name="link" size="sm" />
                  {`来源：${entry.source.label}`}
                </span>
              )}
            </div>
          )}
        </ListRow>
      ))}
    </RowList>
  );
}
