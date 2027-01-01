// 按存入顺序看：这一页是怎么一条收藏一条收藏长出来的。每一步的样子不另存，照「哪条收藏撑着哪一句」现算：
// 一句最早是第几条带来的，那之前就不在页上；后来换掉了的，从它自己那条来，到换掉它的那条为止还在页上。
// 最后一步是查证，没有收藏撑着、只有查过的网页的那几句是它补上的。
import type { Claim, ClaimMark, Past, SourceItem, Support, Topic } from '../../../bridge';
import type { Block } from '../blocks';
import { sitesOf } from '../sites';
import { pruner } from './prune';

/** 一步：存进来的那条收藏；null 是查证 */
export type Step = SourceItem | null;

/** 这一步给一句带来了什么。存一条：头一回有（new）、换掉了原来的说法（turned）、早就有了又说到（again）、说法对不上（clash）；查证：改正、补充、证实、对不上 */
export type Fresh = 'new' | 'turned' | 'again' | 'clash' | 'fixed' | 'added' | 'proved';

/** 右边一组一组写什么、谁先谁后 */
export const GROUPS: Record<'item' | 'check', readonly (readonly [Fresh, string])[]> = {
  item: [['new', '新增'], ['turned', '更新'], ['again', '重合'], ['clash', '有争议']],
  check: [['fixed', '改正'], ['added', '补充'], ['clash', '有争议'], ['proved', '证实']],
};

/** 页上怎么画：垫红的、垫绿的、叶子底下垫一小块绿的、只亮叶子旁那个数的。一处挂着几句，照写在前面的画 */
const LOOKS = {
  clash: 'clash', fixed: 'new', added: 'new', new: 'new', turned: 'new', proved: 'proved', again: 'again',
} as const satisfies Record<Fresh, string>;

/** 挂着这几句的一处该怎么画；看着整页、这一步没动到的是 undefined */
export function lookOf(ids: readonly string[], fresh: ReadonlyMap<string, Fresh> | null): (typeof LOOKS)[Fresh] | undefined {
  const kind = fresh && (Object.keys(LOOKS) as Fresh[]).find((one) => ids.some((id) => fresh.get(id) === one));
  return kind ? LOOKS[kind] : undefined;
}

export interface StepView {
  /** 走到这一步，这一页有什么 */
  topic: Topic;
  /** 这一步动到了哪几句（说法的号） */
  fresh: ReadonlyMap<string, Fresh>;
  /** 正文里还没来的字先拿掉；最后一步都到齐了，是 undefined */
  trim: ((blocks: Block[], by: 'ai' | 'user') => Block[]) | undefined;
}

/** 移出知识库的不算 */
const live = (claim: Claim) => claim.supports.filter((one) => !one.removed);

/** 一步一步是哪几条收藏（后台照存入先后排好的），查过的最后多一步查证。还没写成正文、不到两条收藏的没得分步看 */
export function stepsOf(topic: Topic): readonly Step[] {
  const held = new Set([...topic.claims, ...topic.past.map((one) => asClaim(one))].flatMap(live).map((one) => one.item));
  const items = topic.sources.filter((one) => held.has(one.key));
  if (!topic.written || items.length < 2) return [];
  return topic.claims.some((claim) => claim.checked.length > 0) ? [...items, null] : items;
}

/** 不算数了的一句，那时在页上是什么样。类别照换成了的那一句 */
const asClaim = (old: Past, past: readonly Past[] = [], now?: Claim): Claim => ({
  id: old.id, facet: old.facet, kind: now?.kind ?? '事实', text: old.text, label: old.label, short: old.short, mark: old.mark, why: old.why,
  supports: old.support ? [old.support] : [], checked: [], editedFields: [], ai: null, unused: null, row: true,
  holds: null, since: null, until: null, doubt: null, newer: null, whole: false, also: [],
  // 中间换过的：它又是从哪一句改来的
  was: past.filter((one) => one.became === old.id && one.state !== 'ended').map((one) => one.id),
});

/** 走过的每一句：原来的排在换成了的那一句前面，没换成哪一句的排在最后 */
function everyClaim({ claims, past }: Topic): Claim[] {
  const byId = new Map(past.map((one) => [one.id, one])), left = new Set(past.filter((one) => one.support && !one.support.removed).map((one) => one.id));
  const before = (claim: Claim) => claim.was.toReversed().flatMap((id) => (left.delete(id) ? [asClaim(byId.get(id)!, past, claim)] : []));
  const all = claims.flatMap((claim) => [...before(claim), claim]);
  return [...all, ...[...left].map((id) => asClaim(byId.get(id)!, past))];
}

const bare = (name: string) => name.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');

/** 走到第 n 步（从 1 数）时这一页是什么样 */
export function stepAt(topic: Topic, steps: readonly Step[], n: number): StepView {
  const last = steps.length, step = steps[n - 1] ?? null, whole = n >= last;
  const order = new Map(steps.flatMap((one, i) => (one ? [[one.key, i + 1] as const] : [])));
  const authors = new Map(topic.sources.map((one) => [one.key, one.author]));
  const when = (one: Support) => order.get(one.item) ?? last;
  /** 算谁说的，和后台数「几处来源」一个算法（KnowledgeStore.voice）：转述的算他转的那一位，没写是谁的一条算一处 */
  const named = (one: Support) => (one.from === 'relayed' ? one.who : null) ?? authors.get(one.item) ?? '';
  const voices = (list: readonly Support[]) => new Set(list.map((one) => bare(named(one)) || one.item)).size;

  const every = everyClaim(topic);
  /** 到第几步就换掉了、不在页上了；算数的几句没有 */
  const gone = new Map(topic.past.map((one) => [one.id, (one.over !== null && order.get(one.over)) || last]));
  /** 最早是第几步带来的：说一样的、补充的里最早那条；只有说相反的取最早那条；没有收藏撑着的是最后一步。
   *  换掉了原来说法的，出处里连着原来那句的，它自己的排在头一个 */
  const born = new Map(every.map((claim) => {
    const own = live(claim), said = own.filter((one) => one.relation !== 'against');
    if (own.length && claim.was.length) return [claim.id, when(own[0]!)];
    return [claim.id, own.length ? Math.min(...(said.length ? said : own).map(when)) : last];
  }));
  const shown = (id: string) => born.get(id)! <= n && (gone.get(id) ?? Infinity) > n;
  const had = (claim: Claim) => live(claim).filter((one) => when(one) <= n);
  const opposed = (claim: Claim) => had(claim).some((one) => one.relation === 'against');
  const several = (claim: Claim) => voices(had(claim).filter((one) => one.relation !== 'against' && !one.was)) > 1;
  /** 那时该标什么：现在标的是查证以后的 */
  const markThen = (claim: Claim): ClaimMark => {
    const { mark } = claim;
    if (whole || mark === 'single' || mark === 'opinion' || claim.editedFields.includes('mark')) return mark;
    if (mark !== 'confirmed' && opposed(claim)) return 'disputed';
    return several(claim) ? 'confirmed' : 'single';
  };

  const checkedAs = (claim: Claim): Fresh | null => {
    const looked = claim.checked.length > 0;
    if (!live(claim).length) return looked ? 'added' : null;
    if (live(claim).some((one) => one.fault) || (looked && claim.mark === 'wrong')) return 'fixed';
    if (!looked) return null;
    return claim.mark === 'disputed' ? 'clash' : claim.mark === 'confirmed' ? 'proved' : null;
  };
  const broughtBy = (claim: Claim, item: SourceItem): Fresh | null => {
    const own = live(claim).filter((one) => one.item === item.key), first = born.get(claim.id) === n;
    // 只说了相反的、正面那句还没人说的：这时页上还没有这一句
    if (!own.length || born.get(claim.id)! > n) return null;
    if (own.some((one) => one.relation === 'against') || (first && markThen(claim) === 'disputed')) return 'clash';
    return first ? (claim.was.length ? 'turned' : 'new') : 'again';
  };
  const fresh = new Map(every.filter((claim) => shown(claim.id)).flatMap((claim) => {
    const got = step ? broughtBy(claim, step) : checkedAs(claim);
    return got ? [[claim.id, got] as const] : [];
  }));

  if (whole) return { topic: { ...topic, past: [], timeline: [], editedFields: [], trouble: null }, fresh, trim: undefined };
  const claims = every.filter((claim) => shown(claim.id));
  const later = (one: Support) => when(one) > n;
  const supports = every.flatMap((claim) => claim.supports), known = new Set(supports.filter((one) => !later(one)).map((one) => bare(named(one))));
  const names = [...supports.filter(later).map(named), ...sitesOf(topic.claims).all.map((site) => site.name)];
  return {
    topic: {
      ...topic,
      // 总结、别的叫法、相关资源、待补充、相关主题、更新记录跟着整页走，到最后一步才出来
      line: null, aliases: [], past: [], timeline: [], uses: [], gaps: [], related: [], history: [],
      shots: [], together: [], more: [], editedFields: [], trouble: null,
      sources: topic.sources.filter((one) => (order.get(one.key) ?? last) <= n),
      voices: voices(claims.flatMap((claim) => claim.supports.filter((one) => !later(one)))),
      claims: claims.map((claim) => ({ ...claim, mark: markThen(claim), supports: claim.supports.filter((one) => !later(one)), checked: [] })),
    },
    fresh,
    trim: pruner({
      here: (id) => (born.has(id) ? shown(id) : undefined),
      argued: new Set(claims.filter((claim) => opposed(claim) || several(claim)).map((claim) => claim.id)),
      later: names.filter((name) => !known.has(bare(name))),
    }),
  };
}
