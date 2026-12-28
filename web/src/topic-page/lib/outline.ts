// 页上有哪几节：正文照它写节题，左边的目录照它列，两处一个名字。
import type { Topic } from '../../bridge';
import type { TopicPlan } from './plan';

/** 正文以外的几节，照页上的先后 */
export const HEADS = {
  loose: '说法',
  unused: '未写入正文',
  raw: '相关收藏',
  gaps: '待补充',
  related: '相关主题',
  entries: '知识库里的相关条目',
  history: '更新记录',
} as const;

export interface Head {
  /** 节题上的 data-head：正文里是方面的号 */
  key: string;
  name: string;
}

/** 这几条说法拆自哪几份条目：号和标题，移出知识库的不算 */
export const entriesOf = (topic: Pick<Topic, 'claims'>): [string, string][] => [
  ...new Map(topic.claims.flatMap((claim) => claim.supports.filter((one) => !one.removed).map((one) => [one.entry, one.title]))),
];

export function outlineOf(topic: Topic, plan: TopicPlan): Head[] {
  const shown: Record<keyof typeof HEADS, boolean> = {
    loose: plan.loose.length > 0,
    unused: plan.unused.length > 0,
    raw: !topic.written && topic.sources.length > 0,
    gaps: topic.gaps.length > 0,
    related: topic.related.length > 0,
    entries: entriesOf(topic).length > 0,
    history: topic.history.length > 0,
  };
  return [
    ...plan.sections.flatMap(({ facet, name }) => (facet && name ? [{ key: facet, name }] : [])),
    ...(Object.keys(HEADS) as (keyof typeof HEADS)[]).filter((key) => shown[key]).map((key) => ({ key, name: HEADS[key] })),
  ];
}
