// 假外框里的每日检查（助手第 09 张，照后台 app/Sources/Agent/Assistant/DailyCheck.swift 的样子回）：单子是一批改动，存在 fakeEdits.ts 那份名单里，点「改」、撤都走它。
// 平时没给它选模型，不看。网址带 ?check 的一上来选好了、昨晚看过一回，单子上收藏、提示词、知识库都有几处；?check=none 的看过了，没有不对的。
// 选好模型、点「立即检查」：一步列出一样（pace 的「check」管一步），再一步看完。看过一回再看，没有新的，单子不换。
// 检查经 window.__fakeShell.edits.check 摆布。
import { CHECK_DECLINE_PATH, CHECK_PATH, CHECK_PATHS, CHECK_RUN_PATH } from '../checkProtocol';
import { KNOWLEDGE_TOPIC_PATH } from '../knowledge/api';
import type { WireItem } from '../protocol';
import { categorySet, type Category } from '../categoryProtocol';
import { placeOf, type WireBatch, type WireRow } from './editSamples';
import { topicHeld } from './fakeKnowledgeChange';
import { answerKnowledge } from './fakeKnowledge';
import { topicNamed } from './fakeKnowledgeNames';
import type { FakePromptsControls } from './fakePrompts';
import { later } from './pace';

export interface FakeCheckControls {
  /** 眼下这张单子是哪一批 */
  sheet: number | null;
  checkedAt: string | null;
  running: boolean;
  /** 还有没看过的：看一回列出几处；false 是没有新的 */
  fresh: boolean;
  /** 看到一半没问通：为什么 */
  problem: string | null;
}

export interface FakeCheckAround {
  /** 选了模型没有 */
  on(): boolean;
  /** 每天自动检查开着没有 */
  daily(): boolean;
  items(): readonly WireItem[];
  categories(): readonly Category[];
  prompted(): Pick<FakePromptsControls, 'list'>;
  moved(): void;
  /** 编的几批改动里：开一批，拿一批，换掉一批里的几样 */
  add(batch: Omit<WireBatch, 'id' | 'began_at'>, at: string): number;
  one(id: number | null): WireBatch | undefined;
  set(id: number, change: Partial<WireBatch>): void;
  nextRow(): number;
}

type Drafted = Partial<WireRow> & Pick<WireRow, 'kind'>;
const LINES = ['讲的是怎么一步步做，没有能直接用的工具', '通篇在说怎么起标题', '推荐了一样能装上就用的东西'];

export function fakeCheck({ on, daily, items, categories, prompted, moved, add, one, set, nextRow }: FakeCheckAround) {
  const scene = new URLSearchParams(globalThis.location?.search ?? '').get('check'), empty = scene === 'none';
  const controls: FakeCheckControls = { sheet: null, checkedAt: null, running: false, fresh: true, problem: null };
  const yes = (body: unknown) => ({ status: 200, body }), no = (status: number, error: string) => ({ status, body: { error } });
  const asked = () => one(controls.sheet)?.rows.filter((row) => row.state === 'asked') ?? [];
  const sheet = () => {
    const { running, sheet: batch, checkedAt } = controls;
    return yes({ on: on(), running, batch: batch ?? undefined, left: asked().length, checked_at: checkedAt ?? undefined, ...(!daily() && { off: true }) });
  };

  /** 两条没分类的，一条放错的 */
  function filed(): Drafted[] {
    const shelves = categories().filter((shelf) => !shelf.source), [first, second] = shelves, last = shelves.at(-1);
    if (!first || !second || !last) return [];
    const all = items().filter((item) => !item.trashed && categorySet(item.source) === null && item.lead);
    const open = all.filter((item) => !item.categories?.length).slice(0, 2);
    const wrong = all.filter((item) => item.categories?.length === 1 && item.categories[0] === last.id).slice(1, 2);
    return [...wrong, ...open].map((item, at) => ({
      kind: 'filed', item: item.id, why: LINES[at % LINES.length], to: [placeOf(at ? second : first, shelves)],
      from: item.categories?.length ? [placeOf(last, shelves)] : [],
    }));
  }

  function titled(): Drafted[] {
    const [prompt, other] = prompted().list.filter((had) => !had.trashed && !had.starred).slice(3);
    if (!prompt || !other) return [];
    return [
      { kind: 'renamed', prompt: { id: prompt.id, title: prompt.title }, was: prompt.title, text: `${prompt.title}，近景`, why: '画面是近景，题目里没有写' },
      { kind: 'trashed', on: true, prompt: { id: other.id, title: other.title }, why: '是一段操作步骤，不是提示词' },
    ];
  }

  function written(): Drafted[] {
    const { id, name } = topicNamed('手冲发酸怎么调');
    answerKnowledge('GET', KNOWLEDGE_TOPIC_PATH, new URLSearchParams({ id }), items());
    const topic = topicHeld(id), claim = topic?.claims[2], other = topic?.claims.at(-1);
    if (!topic || !claim || !other) return [];
    const was = claim.short ?? claim.text, gone = other.short ?? other.text;
    const from = topic.sources[1], item = from && items().find((had) => had.id === from.id);
    const ref = item && { key: from.key, kind: 'item' as const, title: from.title, author: from.author, id: item.id, source: item.source };
    return [
      {
        kind: 'worded', known: { topic: id, name, claim: claim.id }, was, text: was.replace('九十二度', '九十四度').replace('88 度', '86 度'), why: '原文写的水温不是这个数',
        quote: { text: '浅烘我现在都烧到九十四度，九十二度有几回还是酸', ...(ref && { item: ref }) },
      },
      { kind: 'removed', known: { topic: id, name, claim: other.id, said: gone }, why: '原文没有提到这一点' },
    ];
  }

  /** 已经列着的、点过的不再列 */
  const listed = new Set<unknown>();
  const put = (all: Drafted[]) => {
    const batch = one(controls.sheet)!, spot = (draft: Drafted) => draft.item ?? draft.known?.claim ?? draft.prompt?.title;
    const drafts = all.filter((draft) => !listed.has(spot(draft)));
    for (const draft of drafts) listed.add(spot(draft));
    set(batch.id, { rows: [...batch.rows, ...drafts.map((draft): WireRow => ({ id: nextRow(), state: 'asked', from: [], to: [], options: [], ...draft }))] });
  };
  const PARTS = [filed, titled, written];
  const open = (state: WireBatch['state'], at: string) => {
    const left = asked(), last = one(controls.sheet), looked = { items: 14, prompts: 3, claims: 6, more: false };
    if (last) set(last.id, { rows: last.rows.filter((row) => row.state !== 'asked') });
    controls.sheet = add({ kind: 'check', title: '每日检查', state, total: 0, seen: 0, unsorted: 0, counts: [], looked, rows: left }, at);
  };

  function begin() {
    if (controls.running) return;
    controls.running = true;
    const steps: (() => void)[] = controls.fresh ? [
      () => open('running', new Date().toISOString()), ...(empty ? [] : PARTS.map((part) => () => put(part()))),
      () => set(controls.sheet!, controls.problem ? { state: 'failed', problem: controls.problem } : { state: 'done' }),
    ] : [];
    const step = () =>
      later('check', () => {
        if (steps.length) {
          steps.shift()!();
          step();
        } else {
          Object.assign(controls, { running: false, fresh: controls.problem !== null }, controls.problem === null && { checkedAt: new Date().toISOString() });
        }
        moved();
      });
    step();
    moved();
  }

  /** 昨晚九点看过一回 */
  function seen() {
    const at = new Date(Date.now() - 86_400_000);
    at.setHours(21, 0, 0, 0);
    open('done', at.toISOString());
    if (!empty) for (const part of PARTS) put(part());
    Object.assign(controls, { checkedAt: at.toISOString(), fresh: false });
  }

  async function answer(method: string, path: string, raw: string | undefined) {
    if (on() && daily() && controls.sheet === null && !controls.running) {
      if (scene === null) begin();
      else seen();
    }
    if (path === CHECK_PATH) return sheet();
    if (method !== 'POST') return no(405, `${path} 不收 ${method}`);
    if (path === CHECK_RUN_PATH) {
      if (!on()) return no(428, '请先在设置「AI 功能」中为「每日检查」选择模型');
      begin();
      return sheet();
    }
    const { batch: id, rows, on: off } = JSON.parse(raw ?? '{}') as { batch: number; rows: number[]; on: boolean }, batch = one(id);
    if (path !== CHECK_DECLINE_PATH || batch?.kind !== 'check') return no(404, '找不到这张检查单');
    const from = off ? 'asked' : 'declined', to = off ? 'declined' : 'asked';
    set(id, { rows: batch.rows.map((row) => (rows.includes(row.id) && row.state === from ? { ...row, state: to } : row)) });
    moved();
    return yes({ batch: one(id), kept: [] });
  }
  return { controls, paths: CHECK_PATHS as readonly string[], answer };
}
