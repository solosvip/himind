// 主题页排哪些东西：正文照方面分成一节一节，节的名字就是方面的名字；「要点」提到最前、不写名字，「有争议」排在正文最后。
// 正文里没提到的说法跟在它那一面最后一段后面；有误的单拎到开头。按存入顺序看时（steps/），还没来的字先由 trim 拿掉。
import type { Claim, Topic } from '../../bridge';
import { cited, readBlocks, type Block } from './blocks';

export interface Part {
  id: string;
  blocks: readonly Block[];
  by: 'ai' | 'user';
  stale: boolean;
  /** 这一段后面补列的说法 */
  more: readonly Claim[];
}

/** 一节：一个方面的几段 */
export interface Section {
  /** 方面的号，左边的线接到这一节上；用户自己加的、不归哪一面的几段是 null */
  facet: string | null;
  /** 不写名字的是 null */
  name: string | null;
  use: 'points' | 'clashes' | null;
  parts: readonly Part[];
}

export interface TopicPlan {
  sections: readonly Section[];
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

/** 点中的是哪一句、页上哪一处（Say.tsx 的 data-spot，开头是那一段的号）；从别的页、从题目下面那排叶子来的不知道是哪一处，就算头一处 */
export interface Chosen {
  claim: string;
  spot: string | null;
}

/** 这两节排法不一样，后台写的时候也认它们（app/Sources/Agent/Knowledge/KnowledgeSections.swift）。里头装着说法的，是碰巧叫这个名字的一面 */
const USES: Record<string, Section['use']> = { 要点: 'points', 有争议: 'clashes' };
const PLACE = { points: 0, clashes: 2 } as const;

/** 页头写不写「仅一处来源」：收藏里只有一个人说过，上网也没查到别处 */
export const oneSource = ({ voices, claims }: Pick<Topic, 'voices' | 'claims'>) => voices === 1 && claims.every((claim) => !claim.checked.length);

/** 几条收藏说到这一句：移出知识库的不算 */
export const heldBy = (claim: Claim) => new Set(claim.supports.filter((one) => !one.removed).map((one) => one.item)).size;

const ids = (claims: readonly Claim[]) => claims.map((claim) => claim.id);
/** 一段里从上到下有哪几句 */
export const saidIn = (part: Part): string[] => [...part.blocks.flatMap(cited), ...ids(part.more)];

export function planTopic(topic: Pick<Topic, 'claims' | 'paragraphs' | 'facets'>, trim?: (blocks: Block[], by: 'ai' | 'user') => Block[]): TopicPlan {
  const byId = new Map(topic.claims.map((claim) => [claim.id, claim]));
  const names = new Map(topic.facets.map((facet) => [facet.id, facet.name])), filled = new Set(topic.claims.map((claim) => claim.facet));
  const texts = topic.paragraphs.map((paragraph) => {
    const blocks = readBlocks(paragraph.text);
    return { paragraph, blocks: trim ? trim(blocks, paragraph.by) : blocks };
  });
  const inBody = new Set(texts.flatMap((one) => one.blocks.flatMap(cited)));
  const wrong = topic.claims.filter((claim) => claim.mark === 'wrong');
  const unused = topic.claims.filter((claim) => claim.unused && claim.mark !== 'wrong' && !inBody.has(claim.id));

  // 每一面的最后一段：没提到的说法跟在它后面
  const closes = new Map(topic.paragraphs.flatMap(({ facet }, i) => (facet ? [[facet, i] as const] : [])));
  const more = texts.map(() => [] as Claim[]);
  const loose: Claim[] = [];
  for (const claim of topic.claims) {
    if (inBody.has(claim.id) || claim.mark === 'wrong' || claim.unused) continue;
    const at = closes.get(claim.facet) ?? texts.length - 1;
    (more[at] ?? loose).push(claim);
  }

  const sections: (Section & { parts: Part[] })[] = [];
  for (const [i, { paragraph, blocks }] of texts.entries()) {
    const { id, by, facet } = paragraph;
    const part: Part = { id, blocks, by, stale: paragraph.stale ?? false, more: more[i]! };
    // 这一段的字都还没来：不留一截空的
    if (trim && !blocks.length && !part.more.length) continue;
    const last = sections.at(-1);
    if (last && last.facet === facet) {
      last.parts.push(part);
      continue;
    }
    const name = facet ? (names.get(facet) ?? null) : null, use = facet && filled.has(facet) ? null : (USES[name ?? ''] ?? null);
    sections.push({ facet, name: use === 'points' ? null : name, use, parts: [part] });
  }
  const place = ({ use }: Section) => (use ? PLACE[use] : 1);
  sections.sort((a, b) => place(a) - place(b));

  const body = sections.flatMap((one) => one.parts).flatMap(saidIn).filter((id) => byId.has(id));
  const order = [...new Set([...ids(wrong), ...body, ...ids(loose), ...ids(unused)])];
  // 要点只是几个数，一打开先选正文里头一句
  const reading = sections.filter((one) => one.use !== 'points').flatMap((one) => one.parts).flatMap(saidIn).find((id) => byId.has(id));
  return { sections, wrong, loose, unused, byId, order, first: wrong[0]?.id ?? reading ?? body[0] ?? loose[0]?.id ?? null };
}

/** 点着的那一处在哪一块里：一段的号，或者 wrong、loose、unused 那几组。不知道是哪一处的先认正文里的，和 thread.ts 的 piecesOf 一样 */
export function blockOf(plan: TopicPlan, { claim, spot }: Chosen): string | null {
  const blocks = [
    { id: 'wrong', says: ids(plan.wrong), brief: false },
    ...plan.sections.flatMap(({ parts, use }) => parts.map((part) => ({ id: part.id, says: saidIn(part), brief: use === 'points' }))),
    { id: 'loose', says: ids(plan.loose), brief: false },
    { id: 'unused', says: ids(plan.unused), brief: false },
  ].filter((one) => one.says.includes(claim));
  const at = spot?.split('.')[0];
  return (blocks.find((one) => one.id === at) ?? blocks.find((one) => !one.brief) ?? blocks[0])?.id ?? null;
}

/** 点着的那一处是这一段的第几块；补列在后面的那几句排在最后，算多出来的一块 */
export function chunkOf(part: Part, { claim, spot }: Chosen): number {
  const says = part.blocks.map((block) => cited(block).includes(claim));
  // 改过字以后原来那一块可能没了、换了别的话：照现在写着它的那一块
  const at = spot?.startsWith(`${part.id}.`) ? Number(spot.split('.')[1]) : -1, nth = says[at] ? at : says.indexOf(true);
  return nth >= 0 ? nth : part.blocks.length;
}

/** 点着的那一处在哪一节；有误的、没写进正文的不在哪一节里，算它自己那一面 */
export function sectionOf(plan: TopicPlan, chosen: Chosen): string | null {
  const home = blockOf(plan, chosen);
  const section = plan.sections.find((one) => one.parts.some((part) => part.id === home));
  return section ? section.facet : (plan.byId.get(chosen.claim)?.facet ?? null);
}

/** 一节里有哪几句：写到的，和归这一面、但排在别处的（有误的、没写进正文的） */
export function heldIn(plan: TopicPlan, section: Section): Claim[] {
  const said = new Set(section.parts.flatMap(saidIn));
  return [...plan.byId.values()].filter((claim) => said.has(claim.id) || claim.facet === section.facet);
}
