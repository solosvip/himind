// 一个条目是从哪条收藏来的：平台图标、作者、哪天存的。删掉的写明「原文已删」。点不点得开由用它的地方套按钮。
import type { Entry, SourceItem } from '../../bridge';
import { Icon } from '../../icons';
import { dateText } from '../../shared';
import { sourceById } from '../../sources';

const GONE = { here: null, trashed: '在废纸篓', archived: '已归档', deleted: '原文已删' } as const;

export function Source({ item }: { item: SourceItem }) {
  const source = sourceById(item.source);
  return (
    <span className="kb-from" data-gone={item.state !== 'here' || undefined}>
      <Icon name={source?.icon ?? 'doc'} size="sm" />
      <span>{item.author || source?.name || item.title}</span>
      <time>{GONE[item.state] ?? dateText(new Date(item.savedAt), new Date())}</time>
    </span>
  );
}

/** 原文还在：点得开 */
export const reachable = (item: SourceItem): boolean => item.state === 'here' && item.id !== null;

/** 去看原文时标出哪一句：它的头一处原话 */
export function firstQuote({ quotes, claims }: Pick<Entry, 'quotes' | 'claims'>): string | undefined {
  const first = quotes[0] ?? claims[0]?.quotes[0];
  return first?.now ?? first?.text;
}
