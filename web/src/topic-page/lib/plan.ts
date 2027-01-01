// 主题页排哪些东西：正文照方面分成一节一节，节的名字就是方面的名字。开头是「结论」和「常见误解」（老的页是「要点」），「有争议」排在正文最后。
// 读收藏时直接写成一行一件事的（rows/），排在这一节 AI 写的那几段后面、用户自己添的前面。
// 开头写了结论的、行太多的，下面各节先收着，只露名字和一句话。正文里没提到的说法跟在它那一面最后一段后面；有误的单拎到开头，「常见误解」里讲到的除外。
// 按存入顺序看时（steps/），还没来的字先由 trim 拿掉。
import type { Claim, Past, Topic } from '../../bridge';
import { cited, isBrief, readBlocks, type Block } from './blocks';
import type { Line, Piece } from './prose';
import { MANY, rowsId, rowsOf, strayPast } from './rows/rows';
import { asChoices, asMyths } from './verdict/read';

export interface Part {
  id: string;
  blocks: readonly Block[];
  by: 'ai' | 'user';
  /** 用户自己添的，不是改过的 AI 正文 */
  own: boolean;
  stale: boolean;
  /** 这一段后面补列的说法 */
  more: readonly Claim[];
}

/** 排法不一样的几节 */
type Use = 'verdict' | 'myths' | 'points' | 'clashes';

/** 一节：一个方面的几段 */
export interface Section {
  /** 方面的号，左边的线接到这一节上；用户自己加的、不归哪一面的几段是 null */
  facet: string | null;
  /** 不写名字的是 null */
  name: string | null;
  use: Use | null;
  /** 收着时写的那一句，后台给的；没给的从正文里取 */
  line: string | null;
  parts: readonly Part[];
  /** 这一节里不算数了的、别处都没写着的几句 */
  gone: readonly Past[];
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
  /** 照新写法写的一页：正文一行一件事，每行写着谁说的。没什么可选的，「结论」一面是空的，也算；一步步看时，结论还没出来也算 */
  judged: boolean;
  /** 下面各节先收成一行：开头写了结论，或者行太多 */
  folded: boolean;
  /** 开头写了结论的，头一条在哪：一打开先选它，下面各节先收着。没写的是 null */
  verdict: Chosen | null;
  /** 单列着的几句里，助手刚改过字的那一句画成什么样（edited/placeEdited.ts） */
  redrawn?: { claim: string; pieces: readonly Piece[] };
}

/** 点中的是哪一句、页上哪一处（Say.tsx 的 data-spot，开头是那一段的号）；从别的页、从题目下面那排叶子来的不知道是哪一处，就算头一处 */
export interface Chosen {
  claim: string;
  spot: string | null;
  /** 点的是一整条结论：旁边列它由哪几句得来 */
  whole?: boolean;
}

/** 这几节排法不一样，后台写的时候也认它们（app/Sources/Agent/Knowledge/KnowledgeSections.swift）。里头装着说法的，是碰巧叫这个名字的一面 */
const USES: Record<string, Use> = { 结论: 'verdict', 常见误解: 'myths', 要点: 'points', 有争议: 'clashes' };
/** 从上到下的先后，平常的几节是 3 */
const PLACE = { verdict: 0, myths: 1, points: 2, clashes: 4 } as const;
/** 开头这几节说的话下面都有：一句话在几处时，先认下面的正文 */
export const BRIEF: ReadonlySet<Use | null> = new Set<Use | null>(['verdict', 'myths', 'points']);
/** 页上照这几节找字（thread.ts） */
export const BRIEF_SECTIONS = [...BRIEF].map((use) => `[data-use="${use}"]`).join(', ');

/** 页头写不写「仅一处来源」：收藏里只有一个人说过，上网也没查到别处 */
export const oneSource = ({ voices, claims }: Pick<Topic, 'voices' | 'claims'>) => voices === 1 && claims.every((claim) => !claim.checked.length);

/** 几条收藏说到这一句：移出知识库的、说的是原来那句的不算 */
export const heldBy = (claim: Claim) => new Set(claim.supports.filter((one) => !one.removed && !one.was).map((one) => one.item)).size;

const ids = (claims: readonly Claim[]) => claims.map((claim) => claim.id);
/** 一段里从上到下有哪几句 */
export const saidIn = (part: Part): string[] => [...part.blocks.flatMap(cited), ...ids(part.more)];

type Planned = Pick<Topic, 'claims' | 'paragraphs' | 'facets'> & Partial<Pick<Topic, 'past' | 'timeline'>>;
interface PlanOptions {
  /** 一步步看时，拿掉还没来的字 */
  trim?: ((blocks: Block[], by: 'ai' | 'user') => Block[]) | undefined;
  /** 日子照今天写；不给就原样留着 */
  now?: Date;
}

/** AI 写的一段；用户改过字的也算 */
const byAi = ({ by, ai }: Topic['paragraphs'][number]) => by === 'ai' || Boolean(ai);

/** 有没有哪一节是 AI 写成一段段正文的：开头那几节、「有争议」不算 */
export const hasProse = ({ paragraphs, facets }: Pick<Topic, 'paragraphs' | 'facets'>): boolean => {
  const prose = new Set(facets.filter(({ name }) => !USES[name] || USES[name] === 'points').map((one) => one.id));
  return paragraphs.some((one) => byAi(one) && one.facet !== null && prose.has(one.facet));
};

export function planTopic(topic: Planned, { trim, now }: PlanOptions = {}): TopicPlan {
  const byId = new Map(topic.claims.map((claim) => [claim.id, claim]));
  const names = new Map(topic.facets.map((facet) => [facet.id, facet.name])), filled = new Set(topic.claims.map((claim) => claim.facet));
  const useOf = (facet: string | null) => (facet && !filled.has(facet) ? (USES[names.get(facet) ?? ''] ?? null) : null);
  const rowed = new Map<string, Claim[]>();
  for (const claim of topic.claims) if (claim.row && claim.mark !== 'wrong') rowed.set(claim.facet, [...(rowed.get(claim.facet) ?? []), claim]);
  const judged = topic.facets.some((one) => useOf(one.id) === 'verdict') || (rowed.size > 0 && !hasProse(topic));
  const texts = topic.paragraphs.map((paragraph) => {
    const use = useOf(paragraph.facet), read = readBlocks(paragraph.text, use === 'myths' ? 'myths' : judged ? 'rows' : null);
    const blocks = trim ? trim(read, paragraph.by) : read;
    return { paragraph, use, blocks: use === 'verdict' ? blocks.map(asChoices) : use === 'myths' ? blocks.map(asMyths) : blocks };
  });
  const inBody = new Set(texts.flatMap((one) => one.blocks.flatMap(cited)));
  // 「常见误解」里已经讲到的，不再单拎一遍
  const told = new Set(texts.flatMap((one) => one.blocks).flatMap((block) => (block.kind === 'myths' ? block.rows.flatMap((row) => row.wrong) : [])));
  const wrong = topic.claims.filter((claim) => claim.mark === 'wrong' && !told.has(claim.id));
  const unused = topic.claims.filter((claim) => claim.unused && !claim.row && claim.mark !== 'wrong' && !inBody.has(claim.id));

  // 每一面的最后一段：没提到的说法跟在它后面
  const closes = new Map(topic.paragraphs.flatMap(({ facet }, i) => (facet ? [[facet, i] as const] : [])));
  const more = texts.map(() => [] as Claim[]);
  const loose: Claim[] = [];
  for (const claim of topic.claims) {
    if (inBody.has(claim.id) || claim.mark === 'wrong' || claim.unused || claim.row) continue;
    const at = closes.get(claim.facet) ?? texts.length - 1;
    (more[at] ?? loose).push(claim);
  }

  const stacked = texts.map(({ paragraph, use, blocks }, i) => {
    const { id, by, facet, stale } = paragraph;
    return { facet, use, ai: byAi(paragraph), part: { id, blocks, by, own: by === 'user' && !paragraph.ai, stale: stale ?? false, more: more[i]! } as Part };
    // 这一段的字都还没来：不留一截空的
  }).filter(({ part }) => !trim || part.blocks.length > 0 || part.more.length > 0);
  const rank = new Map(topic.facets.map((facet, i) => [facet.id, i]));
  const rankOf = (facet: string | null) => (facet === null ? Infinity : (rank.get(facet) ?? Infinity));
  for (const { id: facet } of topic.facets) {
    const claims = rowed.get(facet);
    if (!claims) continue;
    const mine = stacked.findIndex((one) => one.facet === facet), written = stacked.findLastIndex((one) => one.facet === facet && one.ai);
    const at = written >= 0 ? written + 1 : mine >= 0 ? mine : stacked.findLastIndex((one) => rankOf(one.facet) < rankOf(facet)) + 1;
    const part: Part = { id: rowsId(facet), blocks: [rowsOf(claims, now)], by: 'ai', own: false, stale: false, more: [] };
    stacked.splice(at, 0, { facet, use: useOf(facet), ai: true, part });
  }

  const lines = new Map(topic.facets.map((facet) => [facet.id, facet.line])), gone = strayPast(topic);
  const begun = (facet: string | null, use: Use | null, parts: Part[]) => ({
    facet, use, parts, name: use === 'points' || use === 'verdict' ? null : ((facet && names.get(facet)) ?? null),
    line: (facet && lines.get(facet)) ?? null, gone: gone.filter((one) => one.facet === facet),
  });
  const sections: (Section & { parts: Part[] })[] = [];
  for (const { facet, use, part } of stacked) {
    const last = sections.at(-1);
    if (last && last.facet === facet) last.parts.push(part);
    else sections.push(begun(facet, use, [part]));
  }
  // 整节都不算数了的，也留着节名
  for (const { id } of topic.facets) {
    if (!gone.some((one) => one.facet === id) || sections.some((one) => one.facet === id)) continue;
    sections.splice(sections.findLastIndex((one) => rankOf(one.facet) < rankOf(id)) + 1, 0, begun(id, null, []));
  }
  const place = ({ use }: Section) => (use ? PLACE[use] : 3);
  sections.sort((a, b) => place(a) - place(b));

  const body = sections.flatMap((one) => one.parts).flatMap(saidIn).filter((id) => byId.has(id));
  const order = [...new Set([...ids(wrong), ...body, ...ids(loose), ...ids(unused)])];
  // 要点只是几个数，一打开先选正文里头一句
  const reading = sections.filter((one) => one.use !== 'points').flatMap((one) => one.parts).flatMap(saidIn).find((id) => byId.has(id));
  const first = wrong[0]?.id ?? reading ?? body[0] ?? loose[0]?.id ?? null;
  const verdict = topOf(sections, byId), many = [...rowed.values()].reduce((sum, one) => sum + one.length, 0) >= MANY;
  return { sections, wrong, loose, unused, byId, order, first, judged, folded: verdict !== null || many, verdict };
}

/** 头一条结论：没有一句说法撑着的不算 */
function topOf(sections: readonly Section[], byId: TopicPlan['byId']): Chosen | null {
  for (const part of sections.filter((one) => one.use === 'verdict').flatMap((one) => one.parts)) {
    for (const [i, block] of part.blocks.entries()) {
      if (block.kind !== 'choices') continue;
      const row = block.rows.findIndex((one) => one.claims.some((id) => byId.has(id)));
      if (row >= 0) return { claim: block.rows[row]!.claims.find((id) => byId.has(id))!, spot: `${part.id}.${i}.${row}`, whole: true };
    }
  }
  return null;
}

const plainOf = (line: Line) => line.flatMap((run) => [...run.body, ...run.tail]).map((one) => one.text).join('');

/** 一节收着时，名字后面那一句：后台给了的照它写；没给的取段首加黑的半句，括号里的解释不写；几件争议写各自的题目；只有一行行的写有几句 */
export function briefOf({ line, parts }: Pick<Section, 'line' | 'parts'>): string {
  if (line) return line.replace(/[。.]$/, '');
  const blocks = parts.flatMap((part) => part.blocks), clashes = blocks.flatMap((block) => (block.kind === 'clash' ? [block.title] : []));
  if (clashes.length) return clashes.join('；');
  const text = blocks.flatMap((block) => (block.kind === 'p' ? [plainOf(block.lead) || plainOf(block.lines[0]!)] : [])).find(Boolean) ?? '';
  const many = blocks.reduce((sum, block) => sum + (block.kind === 'rows' ? block.rows.length : 0), 0);
  if (!text && many) return `${many} 句`;
  // 拿掉括号以后，英文、数字和汉字挨上了的空一格
  return text.replace(/（[^（）]*）/g, '\0').replace(/(?<=\w)\0(?=\p{Script=Han})|(?<=\p{Script=Han})\0(?=\w)/gu, ' ').replace(/\0/g, '').replace(/[。.]$/, '');
}

/** 收成一行时写在名字后面的那一句，正文里是头一段的第几块；展开以后不写第二遍。不是从正文里取的是 -1 */
export const toldIn = ({ line, parts }: Pick<Section, 'line' | 'parts'>): number => (!line && isBrief(parts[0]?.blocks[0]) ? 0 : -1);

/** 点着一整条结论时，它由哪几句得来；点的是一句话、那一条已经改没了的是 null */
export function basisOf(plan: TopicPlan, { spot, whole }: Chosen): readonly Claim[] | null {
  if (!whole || !spot) return null;
  const [id, block, row] = spot.split('.');
  const at = plan.sections.flatMap((one) => one.parts).find((part) => part.id === id)?.blocks[Number(block)];
  const held = at?.kind === 'choices' ? at.rows[Number(row)]?.claims.flatMap((one) => plan.byId.get(one) ?? []) : undefined;
  return held?.length ? held : null;
}

/** 点着的一整条结论写的是什么：什么情况，选什么，要付出什么 */
export function wordsOf(plan: TopicPlan, { spot, whole }: Chosen): string | undefined {
  const [id, block, row] = (whole && spot ? spot : '').split('.'), parts = plan.sections.flatMap((one) => one.parts);
  const at = parts.find((part) => part.id === id)?.blocks[Number(block)];
  const one = at?.kind === 'choices' ? at.rows[Number(row)] : undefined, text = (all: readonly Piece[]) => all.map((piece) => piece.text).join('');
  return one && [`${one.when.map(text).join('，')}：${text(one.pick)}`, text(one.cost)].filter(Boolean).join('，');
}

/** 点着的那一处在哪一块里：一段的号，或者 wrong、loose、unused 那几组。不知道是哪一处的先认正文里的，和 thread.ts 的 piecesOf 一样 */
export function blockOf(plan: TopicPlan, { claim, spot }: Chosen): string | null {
  const blocks = [
    { id: 'wrong', says: ids(plan.wrong), brief: false },
    ...plan.sections.flatMap(({ parts, use }) => parts.map((part) => ({ id: part.id, says: saidIn(part), brief: BRIEF.has(use) }))),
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
