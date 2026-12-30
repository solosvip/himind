// 一处来源怎么写：平台图标、作者、哪天存的。去那条收藏的，原文还在才点得开；always 是去看它的原文，删掉的也点得开。删掉的写明「原文已删」。
import type { SourceItem } from '../../bridge';
import { Icon } from '../../icons';
import { dateText } from '../../shared';
import { sourceById } from '../../sources';
import type { SourceName } from './sourceNames';

export const GONE = { here: null, trashed: '在废纸篓', archived: '已归档', deleted: '原文已删' } as const;

/** 去得了那条收藏 */
export const reachable = (item: SourceItem) => item.state === 'here' && item.id !== null;
/** 这条收藏叫什么：作者，没有的写平台、标题 */
export const nameOf = (item: SourceItem) => item.author || sourceById(item.source)?.name || item.title;

interface FromProps {
  item: SourceItem;
  now: Date;
  onOpen?(item: SourceItem): void;
  always?: boolean;
  /** 日子写在别处了 */
  dated?: boolean;
  /** 几条列在一起时怎么写才分得开（sourceNames.ts）；不给就写作者 */
  called?: SourceName | undefined;
}

export function From({ item, now, onOpen, always = false, dated = true, called }: FromProps) {
  const { name, title } = called ?? { name: nameOf(item) }, whole = called && item.author && item.title ? `${item.author}：${item.title}` : item.title;
  const inside = (
    <>
      <Icon name={sourceById(item.source)?.icon ?? 'doc'} size="sm" />
      <span>{name}</span>
      <time>{GONE[item.state] ?? (dated && dateText(new Date(item.savedAt), now))}</time>
      {title && <small>{title}</small>}
    </>
  );
  return onOpen && (always || reachable(item)) ? (
    <button type="button" className="tp-from part-focus" title={whole} data-gone={item.state !== 'here' || undefined} onClick={() => onOpen(item)}>
      {inside}
    </button>
  ) : (
    <div className="tp-from" title={whole} data-gone={item.state !== 'here' || undefined}>
      {inside}
    </div>
  );
}
