// 假外框的「改内容」：主题页要过一回就留一份，改动记在这份上；撤回换回改之前的样子。只做页面用得到的几样。
import type { DirectionChange, KnowledgeChange } from '../knowledge/change';

interface Own {
  edited_fields: string[];
  ai?: Record<string, string>;
}
type Claim = Own & { id: string; facet: string; text: string; mark: string; row?: boolean; label?: string; short?: string };
interface Paragraph {
  id: string;
  facet?: string;
  by: string;
  text: string;
  stale?: boolean;
  ai?: Record<string, string>;
}
export type HeldTopic = Own & {
  id: string;
  name: string;
  line?: string;
  starred: boolean;
  path: { id: string; name: string }[];
  claims: Claim[];
  facets: { id: string; name: string }[];
  paragraphs: Paragraph[];
  sources: { key: string; id?: number; title: string; author: string }[];
  uses?: { rows: { id: string; title: string }[] }[];
  history: { turn: string; at: string; text: string }[];
  /** 一起整理过的几回；收藏里又有哪几条相关 */
  together?: { turn: string }[];
  more?: number[];
  /** 上次更新没做成，为什么 */
  trouble?: string;
};

const held = new Map<string, HeldTopic>();
/** 一起整理过的几回，还没打开那一页的也先记着 */
const kept = new Map<string, { turn: string }[]>();
const merged = new Set<string>();
const before = new Map<string, HeldTopic>();
/** 每一回改的是哪一栏字（别的动作没有） */
const field = new Map<string, string>();
/** 各主题里的说法、段落号是一样的：改的是最后打开的那一个 */
let last = '';
let made = 0;

/** ?kbmore：收藏里又有几条和它讲同一件事的 */
const moreAsked = () => new URLSearchParams(globalThis.location?.search ?? '').has('kbmore');

export function heldTopic(id: string, make: () => object | null): HeldTopic | null {
  if (merged.has(id)) return null;
  let topic = held.get(id);
  if (!topic) {
    const fresh = make() as HeldTopic | null;
    if (!fresh) return null;
    topic = { ...structuredClone(fresh), ...(moreAsked() && { more: [3, 4] }), ...(kept.has(id) && { together: kept.get(id)!, more: [] }) };
    held.set(id, topic);
  }
  last = id;
  return topic;
}

/** 打开过的主题现在什么样；没打开过、并走了的没有 */
export const topicHeld = (id: string) => (merged.has(id) ? undefined : held.get(id));

/** 一起整理写好了（fakeKeep.ts）：那一页记上这一回的选择，相关的几条算写进来了。回整回撤掉的办法 */
export function keepTurn(id: string, turn: { turn: string }): () => void {
  const put = (turns: { turn: string }[], more?: number[]) => {
    kept.set(id, turns);
    const topic = held.get(id);
    if (topic) Object.assign(topic, { together: turns, more });
  };
  const were = kept.get(id) ?? [], more = held.get(id)?.more;
  put([turn, ...were], []);
  return () => put(were, more);
}

/** 检查用：最后打开的那个主题，上次更新没做成 */
export function failWriting(why: string) {
  held.get(last)!.trouble = why;
}

/** 对一个主题点了重试：写好了，不再写着没做成 */
export function retryWriting(id: string): boolean {
  const topic = held.get(id);
  if (topic) delete topic.trouble;
  return !!topic;
}

/** 沉淀来重写过几遍 */
let rewrites = 0;

/** 检查用：沉淀在后台把最后打开的那个主题重写了一遍：AI 写的每一段换了字、换了记号，名字也改了；人改过的照后台的规矩不动。回段落原来的字，按段落号 */
export function rewriteParagraphs(): Record<string, string> {
  const topic = held.get(last)!;
  const was = Object.fromEntries(topic.paragraphs.map((one) => [one.id, one.text]));
  rewrites += 1;
  for (const one of topic.paragraphs) if (one.by === 'ai') one.text = `这一段重写了第 ${rewrites} 遍。[^${topic.claims.at(-1)!.id}]`;
  if (!topic.edited_fields.includes('name')) topic.name = `${topic.name}（后台改过）`;
  return was;
}

/** 记下用户改的一栏：第一次改时把原来的存起来 */
function keep(one: Own, fields: Record<string, unknown>, field: string, text: string) {
  if (!one.edited_fields.includes(field)) {
    one.ai = { ...one.ai, [field]: String(fields[field] ?? '') };
    one.edited_fields.push(field);
  }
  fields[field] = text;
}

/** 这里只管主题页上的改动；拆解方向的归 fakeDirections.ts，待归类那几种归 fakeRecords.ts，选题写没写过归 fakeLibrary.ts */
type TopicChange = Exclude<KnowledgeChange, DirectionChange | { op: 'place' | 'accept' | 'status' | 'apart' } | { op: 'create'; kind: 'trunk' }>;

/** 回记进更新记录的那句话；null 是没找到要改的那一样 */
function apply(change: TopicChange, topic: HeldTopic, pathTo: (node: string) => HeldTopic['path']): { said: string; id?: string } | null {
  const claim = (id: string) => topic.claims.find((one) => one.id === id);
  const part = (id: string) => topic.paragraphs.find((one) => one.id === id);
  switch (change.op) {
    case 'edit': {
      if (change.id === topic.id) {
        keep(topic, topic as unknown as Record<string, unknown>, change.field, change.text);
        return { said: `改名为「${change.text}」` };
      }
      const said = claim(change.id);
      if (said && change.field === 'short') {
        // 照一行写的：这一页一个字不差，整句先拼上页名、小名字
        keep(said, said as unknown as Record<string, unknown>, 'text', `${topic.name}，${said.label}：${change.text}`);
        said.ai = { ...said.ai, short: said.ai?.short ?? said.short ?? '' };
        said.short = change.text;
        return { said: '修改一条说法' };
      }
      if (said) {
        keep(said, said as unknown as Record<string, unknown>, change.field, change.text);
        if (change.field === 'text') {
          for (const one of topic.paragraphs) if (one.text.includes(`[^${said.id}]`)) one.stale = true;
        }
        return { said: change.field === 'mark' ? '改了一句的标记' : '改了一句话' };
      }
      const paragraph = part(change.id);
      if (!paragraph) return null;
      if (paragraph.by === 'ai') paragraph.ai = { text: paragraph.text };
      Object.assign(paragraph, { text: change.text, by: 'user' });
      return { said: '改了一段正文' };
    }
    case 'reset': {
      const paragraph = part(change.id);
      if (paragraph?.ai) {
        Object.assign(paragraph, { text: paragraph.ai.text, by: 'ai', ai: undefined });
        return { said: '一段正文恢复为 AI 写的内容' };
      }
      const one: Own | undefined = change.id === topic.id ? topic : claim(change.id);
      const written = one?.ai?.[change.field];
      if (!one || written === undefined) return null;
      (one as unknown as Record<string, unknown>)[change.field] = written;
      if (change.field === 'text' && one.ai?.short !== undefined) Object.assign(one, { short: one.ai.short, ai: undefined });
      one.edited_fields = one.edited_fields.filter((field) => field !== change.field);
      return { said: '恢复为 AI 写的内容' };
    }
    case 'layout': {
      const kept = new Set(topic.facets.filter((one) => ['结论', '常见误解', '有争议'].includes(one.name)).map((one) => one.id));
      topic.paragraphs = topic.paragraphs.filter((one) => one.by !== 'ai' || !one.facet || kept.has(one.facet));
      for (const one of topic.claims) one.row = true;
      return { said: '换成新的排法' };
    }
    case 'star':
      topic.starred = change.on;
      return { said: change.on ? '标星' : '取消标星' };
    case 'move':
      if (change.ids.includes(topic.id)) topic.path = pathTo(change.to);
      else topic.claims = topic.claims.filter((one) => !change.ids.includes(one.id));
      return { said: change.ids.includes(topic.id) ? '移到别的分支' : '一句话移到别的主题' };
    case 'merge':
      merged.add(topic.id);
      return { said: '合并到别的主题' };
    case 'create': {
      const id = `p9${String(++made).padStart(9, '0')}`;
      topic.paragraphs.push({ id, facet: change.to.startsWith('f') ? change.to : undefined, by: 'user', text: change.text });
      return { said: '添了一段', id };
    }
    case 'order':
      topic.paragraphs.sort((a, b) => change.ids.indexOf(a.id) - change.ids.indexOf(b.id));
      return { said: '调了段落先后' };
    case 'remove':
      if (!part(change.id)) return null;
      topic.paragraphs = topic.paragraphs.filter((one) => one.id !== change.id);
      return { said: '删了一段' };
    case 'hide': {
      const row = topic.uses?.flatMap((group) => group.rows).find((one) => one.id === change.id);
      if (!row) return null;
      topic.uses = topic.uses!.map((group) => ({ ...group, rows: group.rows.filter((one) => one !== row) })).filter((group) => group.rows.length);
      return { said: `从「相关资源」移除「${row.title}」` };
    }
    case 'forget':
      topic.together = topic.together?.filter((one) => one.turn !== change.turn);
      return { said: '删除了一次整理时的选择' };
    case 'undo':
      return null;
  }
}

export function answerChange(body: string | undefined, pathTo: (node: string) => HeldTopic['path']): { status: number; body: unknown } {
  const change = JSON.parse(body ?? '{}') as TopicChange;
  const turn = `r9${String(++made).padStart(9, '0')}`;
  if (change.op === 'undo') {
    const old = before.get(change.turn);
    if (!old) return { status: 409, body: { error: '这一回撤不回来' } };
    // 同一栏后来又改过的：留着不退，报出来
    const turns = held.get(old.id)?.history.map((one) => one.turn) ?? [], which = field.get(change.turn);
    if (which && turns.slice(0, Math.max(0, turns.indexOf(change.turn))).some((one) => field.get(one) === which)) {
      return { status: 200, body: { turn, topics: [old.id], kept: [old.id] } };
    }
    held.set(old.id, old);
    merged.delete(old.id);
    return { status: 200, body: { turn, topics: [old.id] } };
  }
  const topic = held.get('id' in change && held.has(change.id) ? change.id : 'ids' in change && held.has(change.ids[0]!) ? change.ids[0]! : last);
  if (!topic) return { status: 404, body: { error: '找不到这个主题，可能已被删除' } };
  const old = structuredClone(topic);
  const done = apply(change, topic, pathTo);
  if (!done) return { status: 404, body: { error: '找不到这一项，可能已被删除' } };
  before.set(turn, old);
  if ('field' in change) field.set(turn, `${change.id} ${change.field}`);
  if (change.op !== 'star') topic.history.unshift({ turn, at: '2026-12-23T09:00:00Z', text: done.said });
  return { status: 200, body: { turn, topics: [topic.id], ...(done.id ? { id: done.id } : {}) } };
}
