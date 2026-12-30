// 一页上以前的事，各处都用得着的合在一起：哪几句不算数了、哪几句是那天发生的事、当时是谁哪天说的。
import type { Claim, Past, SourceItem, Topic } from '../../../bridge';
import { saidBy } from '../verdict/bylines';
import { happenedOn } from './rows';

export interface Ages {
  now: Date;
  past: ReadonlyMap<string, Past>;
  /** 时间线上写着的那天，就是这几句自己的日子 */
  happened: ReadonlySet<string>;
  /** 旧的一句当时是谁哪天说的 */
  saidThen(old: Past): string[];
  /** 看那条收藏的原文，点中这一句 */
  onOpenOriginal(item: string, claim?: string): void;
  /** 去页上那一句 */
  onGo(claim: string): void;
}

type Asked = Pick<Ages, 'now' | 'onOpenOriginal' | 'onGo'>;

export function agesOf(topic: Topic, sources: ReadonlyMap<string, SourceItem>, { now, ...asked }: Asked): Ages {
  return {
    ...asked,
    now,
    past: new Map(topic.past.map((one) => [one.id, one])),
    happened: happenedOn(topic.timeline, topic.claims),
    saidThen: ({ support }) => (support ? saidBy([{ supports: [support] }], sources, now) : []),
  };
}

/** 一句原来是哪几句，新的在前 */
export const oldsOf = ({ was }: Pick<Claim, 'was'>, { past }: Pick<Ages, 'past'>): Past[] => was.flatMap((id) => past.get(id) ?? []);
