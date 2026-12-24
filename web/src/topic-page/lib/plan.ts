// 主题页排哪些东西：正文每段切开；正文里没提到的说法跟在它那一面最后一段后面；有误的单拎到开头；
// 每一面从哪一段开始（左边的线接到那一段上）。
import type { Claim, Topic } from '../../bridge';
import { cited, readBlocks, type Block } from './prose';

export interface Part {
  id: string;
  blocks: readonly Block[];
  /** 这一面从这一段开始 */
  facet: string | null;
  by: 'ai' | 'user';
  stale: boolean;
  /** 这一段后面补列的说法 */
  more: readonly Claim[];
}

export interface TopicPlan {
  parts: readonly Part[];
  wrong: readonly Claim[];
  /** 正文一段都没有时，说法全列在这里 */
  loose: readonly Claim[];
  /** 没写进正文的：后台给了原因，单列一组 */
  unused: readonly Claim[];
  byId: ReadonlyMap<string, Claim>;
  /** 页上从上到下一句一句的先后 */
  order: readonly string[];
  /** 一打开先选哪一句：有误的第一句，没有就是正文里第一句 */
  first: string | null;
}

/** 页头写不写「仅一处来源」：收藏里只有一个人说过，上网也没查到别处 */
export const oneSource = ({ voices, claims }: Pick<Topic, 'voices' | 'claims'>) => voices === 1 && claims.every((claim) => !claim.checked.length);

export function planTopic(topic: Pick<Topic, 'claims' | 'paragraphs'>): TopicPlan {
  const byId = new Map(topic.claims.map((claim) => [claim.id, claim]));
  const blocks = topic.paragraphs.map((paragraph) => ({ paragraph, blocks: readBlocks(paragraph.text) }));
  const inBody = new Set(blocks.flatMap((one) => one.blocks.flatMap(cited)));
  const wrong = topic.claims.filter((claim) => claim.mark === 'wrong');
  const unused = topic.claims.filter((claim) => claim.unused && claim.mark !== 'wrong' && !inBody.has(claim.id));

  // 每一面的第一段和最后一段
  const opens = new Map<string, number>(), closes = new Map<string, number>();
  blocks.forEach(({ paragraph, blocks: inside }, i) => {
    const facet = paragraph.facet ?? byId.get(inside.flatMap(cited)[0] ?? '')?.facet;
    if (!facet) return;
    if (!opens.has(facet)) opens.set(facet, i);
    closes.set(facet, i);
  });
  const more = blocks.map(() => [] as Claim[]);
  const loose: Claim[] = [];
  for (const claim of topic.claims) {
    if (inBody.has(claim.id) || claim.mark === 'wrong' || claim.unused) continue;
    const at = closes.get(claim.facet) ?? blocks.length - 1;
    (more[at] ?? loose).push(claim);
  }

  const parts = blocks.map(({ paragraph, blocks: inside }, i): Part => ({
    id: paragraph.id,
    blocks: inside,
    facet: [...opens].find(([, at]) => at === i)?.[0] ?? null,
    by: paragraph.by,
    stale: paragraph.stale ?? false,
    more: more[i]!,
  }));
  const first = wrong[0]?.id ?? blocks.flatMap((one) => one.blocks.flatMap(cited)).find((id) => byId.has(id)) ?? loose[0]?.id ?? null;
  const ids = (claims: readonly Claim[]) => claims.map((claim) => claim.id);
  const body = parts.flatMap((part) => [...part.blocks.flatMap(cited).filter((id) => byId.has(id)), ...ids(part.more)]);
  const order = [...new Set([...ids(wrong), ...body, ...ids(loose), ...ids(unused)])];
  return { parts, wrong, loose, unused, byId, order, first };
}
