// 一条收藏拆出的东西怎么列：长到知识树上的照主题分，没长上去的、别的几样各一段；多的先收着。只有计算。
import type { Grown, GrownSay } from '../../bridge';

/** 树上的一共先列这么多句，几个主题分着用 */
const ROOM = 14;
/** 没长上去的、别的几样，各先列这么多 */
const FEW = 4;

export interface GrownTopic {
  id: string;
  name: string;
  says: readonly GrownSay[];
  /** 先列几句；0 是收着，只写名字和几句 */
  first: number;
}

/** 没长到树上的一句 */
export interface GrownLeft {
  id: string;
  text: string;
  /** 为什么没有、在等什么 */
  note: string;
  /** 在待归类里：点了去那里定它放哪 */
  waiting: boolean;
}

export interface GrownPlan {
  topics: readonly GrownTopic[];
  /** 树上一共几句 */
  onTree: number;
  left: readonly GrownLeft[];
  /** 有自己一页的那几份 */
  others: Grown['entries'];
}

/** 只多出一句的不收着，直接列出来 */
export const firstFew = (count: number, few = FEW) => (count - few === 1 ? count : Math.min(count, few));

/** 每个主题先列几句：平分，用不完的轮着给别人。一个分不到两句的全收着 */
export function share(counts: readonly number[], room = ROOM): number[] {
  const even = Math.floor(room / counts.length);
  if (even < 2) return counts.map(() => 0);
  const given = counts.map((count) => Math.min(count, even));
  let left = room - given.reduce((sum, one) => sum + one, 0);
  while (left > 0 && given.some((one, i) => one < counts[i]!)) {
    for (let i = 0; i < counts.length && left > 0; i++) {
      if (given[i]! >= counts[i]!) continue;
      given[i]! += 1;
      left -= 1;
    }
  }
  return counts.map((count, i) => firstFew(count, given[i]!));
}

function noteOf({ state, why }: GrownSay): string {
  if (state === 'waiting') return '待归类';
  if (state === 'pending') return '等待归入知识树';
  // 长上去过、那一句后来从树上删掉了；没写原因的是用户自己移除的
  return state === 'settled' ? '已从知识树移除' : (why ?? '已手动移除');
}

export function planGrown({ topics, says, entries }: Pick<Grown, 'topics' | 'says' | 'entries'>): GrownPlan {
  const grown = topics.map(({ id, name }) => ({ id, name, says: says.filter((say) => say.topic === id) })).filter((one) => one.says.length);
  // 句数多的在前；一样多的照先写进去的
  grown.sort((a, b) => b.says.length - a.says.length);
  const first = share(grown.map((one) => one.says.length));
  const on = new Set(grown.map((one) => one.id));
  const left = says.filter((say) => !say.topic || !on.has(say.topic));
  return {
    topics: grown.map((one, i) => ({ ...one, first: first[i]! })),
    onTree: says.length - left.length,
    left: left.map((say) => ({ id: say.id, text: say.text, note: noteOf(say), waiting: say.state === 'waiting' })),
    others: entries.filter((one) => !one.direction.onTree),
  };
}
