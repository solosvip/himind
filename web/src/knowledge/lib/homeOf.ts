// 点一份条目去哪。拆出来的都长在知识树上的那一样（自带的「知识点」）没有自己的一页：去它长进的头一个主题。
import type { DirectionRef, Ref } from '../../bridge';

/** 有自己一页的、一句都没长到树上的是 undefined：照旧去条目页 */
export const homeOf = ({ direction, topics }: { direction: Pick<DirectionRef, 'onTree'>; topics: readonly Ref[] }): Ref | undefined =>
  direction.onTree ? topics[0] : undefined;
