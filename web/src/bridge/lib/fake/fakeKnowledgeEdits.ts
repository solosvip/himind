// 假外框里助手改知识库、提示词的几处（助手第 08 张，照后台 app/Sources/Agent/Assistant/Library+KnowledgeOrders.swift 的样子回）：编的主题页、提示词真的跟着变，撤一处只退那一处。
// 改哪样看他说的话：开着主题的，「标为」换标记，「改名」「简介」「标星」改这一页自己，「拿掉」拿掉点着的那句，「几处」一回改好几样，别的（「这里写的不对」）换点着的那一句；
// 点着的那一句只引在一段正文里的，换那一段里的几个字。开着提示词的，「改名」「标星」。
import type { AssistantPlace } from '../assistantProtocol';
import type { WireItem } from '../protocol';
import type { WireRow } from './editSamples';
import { answerChange, topicHeld, type HeldTopic } from './fakeKnowledgeChange';
import type { FakePromptsControls } from './fakePrompts';

export type Drafted = Omit<WireRow, 'id'>;

/** 点着这几句说不对的改成什么；写了 passage 的换正文里的几个字。别的句子整句换成那条收藏里的原话 */
const FIXES: Readonly<Record<string, { was?: string; text: string; why?: string }>> = {
  sr6w3ka0001: { text: '先烧到 94 度，低了还是酸', why: '原文里还说了低了会怎样' },
  sk3m7qz0005: { was: '两分半到三分钟滴完', text: '三分钟以内滴完' },
  sk3m7qz0001: { was: '只剩酸', text: '只剩下酸' },
};
const MARKS: Readonly<Record<string, string>> = { 多方印证: 'confirmed', 单一来源: 'single', 有争议: 'disputed', 有误: 'wrong', 观点: 'opinion' };

type Claim = HeldTopic['claims'][number] & { supports?: { item: string; quotes: { text: string }[] }[] };

export interface KnowledgeEditsAround {
  items(): readonly WireItem[];
  prompted(): Pick<FakePromptsControls, 'list' | 'change'>;
  /** 说一声知识库变了 */
  kb(ids: string[]): void;
}

export function fakeKnowledgeEdits({ items, prompted, kb }: KnowledgeEditsAround) {
  /** 动手以前这一处是什么样，照那几样东西的编号记 */
  const before = new Map<number, unknown>();
  const draft = (more: Partial<Drafted>): Drafted => ({ kind: 'worded', state: 'done', from: [], to: [], options: [], ...more });
  const change = (body: object) => answerChange(JSON.stringify(body), () => []);

  function proof(topic: HeldTopic, claim: Claim): Pick<Drafted, 'quote'> {
    const [from] = claim.supports ?? [], text = from?.quotes[0]?.text, source = topic.sources.find((one) => one.key === from?.item);
    if (!source || !text) return {};
    const { key, title, author } = source, item = items().find((one) => one.id === source.id);
    return { quote: { text, ...(item && { item: { key, kind: 'item', title, author, id: item.id, source: item.source } }) } };
  }

  /** 换点着的那一句 */
  function reword(topic: HeldTopic, claim: Claim): Drafted {
    const known = { topic: topic.id, name: topic.name }, fix = FIXES[claim.id], quote = proof(topic, claim);
    const paragraph = fix?.was ? topic.paragraphs.find((one) => one.text.includes(fix.was!)) : undefined;
    if (paragraph) {
      const section = topic.facets.find((one) => one.id === paragraph.facet)?.name ?? '正文';
      const mine = paragraph.by === 'user';
      return draft({ was: fix!.was!, text: fix!.text, known: { ...known, section, passage: paragraph.id }, ...quote, ...(mine && { mine }) });
    }
    const was = claim.short ?? claim.text, text = fix && !fix.was ? fix.text : (quote.quote?.text ?? `${was}，不一定`);
    const mine = claim.edited_fields.includes('text');
    return draft({ was, text, known: { ...known, claim: claim.id }, ...quote, ...(fix?.why && { why: fix.why }), ...(mine && { mine }) });
  }

  function onTopic(topic: HeldTopic, said: string, claimId: string | undefined): Drafted[] {
    const known = { topic: topic.id, name: topic.name }, claim = topic.claims.find((one) => one.id === claimId), line = claim && (claim.short ?? claim.text);
    if (said.includes('几处')) {
      const [first, second, third] = topic.claims;
      return [
        reword(topic, first!), ...onTopic(topic, '标为有争议', second!.id), ...onTopic(topic, '拿掉', third!.id),
        ...onTopic(topic, '简介改一下', undefined), ...onTopic(topic, '标星', undefined),
      ];
    }
    if (said.includes('标星')) return [draft({ kind: 'starred', on: true, known })];
    if (said.includes('改名')) return [draft({ kind: 'renamed', was: topic.name, text: `${topic.name}（重写）`, known })];
    if (said.includes('简介')) return [draft({ kind: 'noted', was: topic.line, text: '先定水温，再调粗细，最后看滴了多久。', known })];
    const mark = Object.keys(MARKS).find((one) => said.includes(`标为${one}`));
    const here = { ...known, claim: claim?.id, said: line };
    if (claim && mark) return [draft({ kind: 'marked', was: claim.mark, text: MARKS[mark]!, known: here, why: '两条收藏说法相反' })];
    if (claim && said.includes('拿掉')) return [draft({ kind: 'removed', known: { ...known, said: line! } })];
    return claim ? [reword(topic, claim as Claim)] : [];
  }

  /** 照说的列出要改哪几处；没叫它改的是空的 */
  function ask(said: string, { topic, claim, prompt }: AssistantPlace): Drafted[] {
    if (!/不对|标为|改名|简介|标星|拿掉|几处/.test(said)) return [];
    const page = topic === undefined ? undefined : topicHeld(topic);
    if (page) return onTopic(page, said, claim);
    const one = prompted().list.find((had) => had.id === prompt), at = one && { id: one.id, title: one.title };
    if (!one || !at) return [];
    if (said.includes('改名')) return [draft({ kind: 'renamed', was: one.title, text: `${one.title}（改过）`, prompt: at })];
    return said.includes('标星') ? [draft({ kind: 'starred', on: true, prompt: at })] : [];
  }

  function turnPrompt(row: WireRow, forward: boolean): boolean {
    const id = row.prompt!.id!, one = prompted().list.find((had) => had.id === id);
    const [now, next] = forward ? [row.was, row.text] : [row.text, row.was];
    const on = row.kind === 'trashed' ? !!one?.trashed : one?.starred;
    if (!one || (row.kind === 'renamed' ? one.title !== now : on !== (forward ? !row.on : row.on))) return false;
    const set = forward === !!row.on;
    const put = row.kind === 'renamed' ? { title: next! } : row.kind === 'trashed' ? { trashed: set ? new Date().toISOString() : undefined } : { starred: set };
    prompted().change([id], (all) => all.map((had) => (had.id === id ? { ...had, ...put } : had)));
    return true;
  }

  /** 真的改过去、退回来；现在已经不是那个样子了回 false，什么都不动 */
  function turn(row: WireRow, forward: boolean): boolean {
    if (row.prompt) return turnPrompt(row, forward);
    const { topic: id, claim, passage, said } = row.known!, topic = id === undefined ? undefined : topicHeld(id);
    if (!topic) return false;
    const now = forward ? row.was : row.text, one = topic.claims.find((had) => had.id === claim), part = topic.paragraphs.find((had) => had.id === passage);
    const back = <T extends object>(held: T) => void Object.assign(held, structuredClone(before.get(row.id)));
    const keep = (held: object) => void before.set(row.id, structuredClone(held));
    const edit = (target: string, field: string, text: string) => change({ op: 'edit', id: target, field, text });
    if (row.kind === 'starred') {
      if (topic.starred !== (forward ? !row.on : row.on)) return false;
      topic.starred = forward === !!row.on;
    } else if (row.kind === 'removed') {
      if (forward) before.set(row.id, topic.claims);
      topic.claims = forward ? topic.claims.filter((had) => (had.short ?? had.text) !== said) : (before.get(row.id) as HeldTopic['claims']);
    } else if (row.kind === 'renamed' || row.kind === 'noted') {
      const field = row.kind === 'renamed' ? 'name' : 'line';
      if (topic[field] !== now) return false;
      if (forward) keep({ [field]: topic[field], edited_fields: topic.edited_fields, ai: topic.ai });
      if (forward) edit(topic.id, field, row.text!);
      else back(topic);
    } else if (part) {
      if (!part.text.includes(now!)) return false;
      if (forward) keep(part);
      if (forward) edit(part.id, 'text', part.text.replace(row.was!, row.text!));
      else back(part);
    } else {
      const field = row.kind === 'marked' ? 'mark' : one?.short === undefined ? 'text' : 'short';
      if (!one || one[field] !== now) return false;
      if (forward) keep(one);
      if (forward) edit(one.id, field, row.text!);
      else back(one);
    }
    kb([topic.id]);
    return true;
  }

  /** 标注里写着「改成：……」的，照着换；看不懂的是 null */
  function renote(row: WireRow, text: string): WireRow | null {
    const next = /改成[：:「]?(.+?)」?$/.exec(text)?.[1];
    if (next) return { ...row, note: text, state: 'done', text: next };
    return text.includes('改回去') ? { ...row, note: text, state: 'undone' } : null;
  }
  return { ask, turn, renote };
}
