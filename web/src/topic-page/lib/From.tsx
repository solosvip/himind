// 一处来源怎么写：平台图标、作者、哪天存的。原文还在才点得开；删掉的写明「原文已删」。
import type { SourceItem } from '../../bridge';
import { Icon } from '../../icons';
import { dateText } from '../../shared';
import { sourceById } from '../../sources';

const GONE = { here: null, trashed: '在废纸篓', archived: '已归档', deleted: '原文已删' } as const;

export function From({ item, now, onOpen }: { item: SourceItem; now: Date; onOpen?(item: SourceItem): void }) {
  const source = sourceById(item.source);
  const inside = (
    <>
      <Icon name={source?.icon ?? 'doc'} size="sm" />
      <span>{item.author || source?.name || item.title}</span>
      <time>{GONE[item.state] ?? dateText(new Date(item.savedAt), now)}</time>
    </>
  );
  return onOpen && item.state === 'here' && item.id !== null ? (
    <button type="button" className="tp-from part-focus" title={item.title} onClick={() => onOpen(item)}>
      {inside}
    </button>
  ) : (
    <div className="tp-from" title={item.title} data-gone={item.state !== 'here' || undefined}>
      {inside}
    </div>
  );
}
