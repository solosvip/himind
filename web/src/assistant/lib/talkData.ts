// 和助手说的话：现在这段聊天的每一句，一扇窗口一份。himind 自己记着（docs/adr/0029），窗口只是照着画：头一回画框时要一遍，
// 说完、停下、换了一段后台会推一声，再要一遍；正在答的那句写到哪了不推，隔一会儿问一次。
// 开始写报告、归类了（onWrite）、要带他去哪了（onGo）、一句答完了（onEnd）告诉听着的：是在哪儿说的、那时候开着什么，由外壳决定换不换页面。
// 替他点的一样刚做完、刚撤销，叫窗口里记着设置、模型的都再要一遍（shell.renew）。没展开看过的那一句记在 fresh 里，框收着时写它。
import type {
  AssistantClosed, AssistantDeed, AssistantGoing, AssistantLine, AssistantNote, AssistantPlace, DeedChoice, FormPicks, Result, WindowShell,
} from '../../bridge';
import { createStore } from '../../parts';

export interface TalkState {
  /** 从早到晚 */
  lines: readonly AssistantLine[];
  /** 收起来的几段，最近说过的在前；还没要过是空的 */
  past: readonly AssistantClosed[];
  /** 刚答完、还没展开看过的那一句 */
  fresh: number | null;
  /** 话已经交出去、后台还没记下 */
  sending: boolean;
}

/** 答完的一句，和说它的时候窗口停在哪（外壳自己写的一串字，只拿来比） */
export type Ended = (line: AssistantLine, spot: string) => void;
/** 要带他去的地方，照说的先后 */
export type Going = (goings: readonly AssistantGoing[], spot: string) => void;

export interface TalkData {
  get(): TalkState;
  subscribe(listener: () => void): () => void;
  /** 开始要、跟着变；叫几回都一样 */
  start(): void;
  /** 说一句，带着标注的可以没有字；没选模型 reason 是 unset，上一句没答完、没连上照后台的话 */
  say(text: string, place: AssistantPlace, spot: string, notes?: readonly AssistantNote[]): Promise<Result<unknown>>;
  /** 一起整理这几条收藏 */
  keep(items: readonly number[], spot: string, topic?: string): Promise<Result<unknown>>;
  /** 交出点好的一屏 */
  fill(form: number, filled: { picks: FormPicks; touched: readonly string[] }, text: string, spot: string): Promise<Result<unknown>>;
  stop(): Promise<void>;
  renew(): Promise<void>;
  /** 接着收起来的那一段说 */
  reopen(id: number): Promise<Result<unknown>>;
  /** 撤掉这一句改的 */
  undo(id: number): Promise<Result<unknown>>;
  /** 替他点的一样：执行、取消、停下、撤销 */
  pick(deed: number, choice: DeedChoice): Promise<Result<unknown>>;
  look(): Promise<void>;
  seen(): void;
  onEnd(listener: Ended): () => void;
  /** 刚开始写、改一份报告，刚开始归一遍类：正在答的那句 doing 里带着是哪一份、哪一批 */
  onWrite(listener: Ended): () => void;
  onGo(listener: Going): () => void;
}

/** 正在答的，隔多久看一眼写到哪了 */
const PEEK_MS = 500;
const START: TalkState = { lines: [], past: [], fresh: null, sending: false };
const made = new WeakMap<WindowShell['assistant'], TalkData>();

type TalkShell = Pick<WindowShell, 'assistant' | 'subscribe' | 'renew'>;

export function talkData(shell: TalkShell): TalkData {
  const known = made.get(shell.assistant);
  if (known) return known;
  const data = createTalkData(shell);
  made.set(shell.assistant, data);
  return data;
}

export const running = ({ lines }: Pick<TalkState, 'lines'>) => lines.find((one) => one.state === 'running') ?? null;

export function createTalkData({ assistant, subscribe, renew }: TalkShell): TalkData {
  const store = createStore(START), listeners = new Set<Ended>(), writers = new Set<Ended>(), goers = new Set<Going>();
  /** 这扇窗口里说的几句，各是在哪儿说的 */
  const spots = new Map<number, string>();
  let started = false, peeking: ReturnType<typeof setInterval> | undefined, turn = 0;
  const set = (change: Partial<TalkState>) => store.set({ ...store.get(), ...change });

  /** 换上新要来的几句；原来在答、现在不在答的，是刚答完的 */
  function take(lines: readonly AssistantLine[]) {
    const was = store.get().lines, ended = lines.filter((one) => one.state !== 'running' && was.some((old) => old.id === one.id && old.state === 'running'));
    const last = ended.at(-1), kept = store.get().fresh;
    set({ lines: same(was, lines) ? was : lines, fresh: last ? last.id : lines.some((one) => one.id === kept) ? kept : null });
    watch();
    const tell = (all: ReadonlySet<Ended>, line: AssistantLine) => all.forEach((listener) => listener(line, spots.get(line.id) ?? ''));
    for (const line of lines) if (making(line) && was.some((old) => old.id === line.id && !making(old))) tell(writers, line);
    // 原来就有的那几句里新冒出来的才算：窗口一开就在的，不把他拽过去
    const news = lines.map((line) => ({ line, deeds: fresher(was.find((old) => old.id === line.id), line) }));
    for (const { line, deeds } of news) {
      const goings = deeds.flatMap((one) => one.going ?? []);
      if (goings.length) goers.forEach((listener) => listener(goings, spots.get(line.id) ?? ''));
    }
    for (const line of ended) tell(listeners, line);
    if (news.some(({ deeds }) => deeds.some((one) => !one.going))) renew();
  }

  function watch() {
    const on = running(store.get()) !== null;
    if (on && peeking === undefined) peeking = setInterval(peek, PEEK_MS);
    if (!on) {
      clearInterval(peeking);
      peeking = undefined;
    }
  }

  async function peek() {
    const line = running(store.get());
    if (!line) return watch();
    const now = await assistant.line(line.id), { lines } = store.get();
    // 问的时候已经答完、换了一段：这一眼不算
    if (now.ok && lines.some((one) => one.id === line.id && one.state === 'running')) take(lines.map((one) => (one.id === line.id ? now.value : one)));
  }

  /** 要一整段；几回叠着时只认最后那回 */
  async function whole(ask: Promise<Result<AssistantLine[]>>): Promise<Result<unknown>> {
    const mine = ++turn, reply = await ask;
    if (reply.ok && mine === turn) take(reply.value);
    return reply;
  }

  /** 话交出去了，回来的是新的一句，加在最后。closes：摆着等他点的那一屏交出去了、又要来一屏，前面那份不再等着（后台也是这样记） */
  async function sent(ask: Promise<Result<AssistantLine>>, spot: string, closes = false): Promise<Result<unknown>> {
    set({ sending: true });
    const reply = await ask;
    if (reply.ok) {
      spots.set(reply.value.id, spot);
      turn++;
      const others = store.get().lines.filter((one) => one.id !== reply.value.id).map(({ form, ...one }) => (form && !closes ? { ...one, form } : one));
      set({ sending: false, fresh: null, lines: [...others, reply.value] });
      watch();
    } else set({ sending: false });
    return reply;
  }

  async function look() {
    const reply = await assistant.past();
    if (reply.ok) set({ past: reply.value });
  }

  return {
    get: store.get,
    subscribe: store.subscribe,
    start() {
      if (started) return;
      started = true;
      // 头一回说「后台在」时也会来一趟；断了再连上，答到一半的已经停下了，重新要
      subscribe((event) => {
        if (event.type === 'assistant' || (event.type === 'agent' && event.online)) void whole(assistant.lines());
      });
    },
    say: (text, place, spot, notes) => sent(assistant.say(text, place, notes), spot),
    keep: (items, spot, topic) => sent(assistant.keep(items, topic), spot, true),
    fill: (form, { picks, touched }, text, spot) => sent(assistant.fill(form, picks, touched, text), spot, true),
    stop: async () => void (await whole(assistant.stop())),
    async renew() {
      await whole(assistant.fresh());
      set({ fresh: null });
      await look();
    },
    async reopen(id) {
      const reply = await whole(assistant.reopen(id));
      set({ fresh: null });
      await look();
      return reply;
    },
    undo: (id) => whole(assistant.undo(id)),
    async pick(deed, choice) {
      const reply = await assistant.pick(deed, choice);
      if (reply.ok) take(store.get().lines.map((one) => (one.id === reply.value.id ? reply.value : one)));
      return reply;
    },
    look,
    seen: () => void (store.get().fresh !== null && set({ fresh: null })),
    onEnd(listener) {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
    onWrite(listener) {
      writers.add(listener);
      return () => void writers.delete(listener);
    },
    onGo(listener) {
      goers.add(listener);
      return () => void goers.delete(listener);
    },
  };
}

/** 这一句里刚做完、刚做败、刚撤销的几样，和刚要带他去的 */
function fresher(was: AssistantLine | undefined, now: AssistantLine): AssistantDeed[] {
  const old = new Map(was?.deeds?.map((one) => [one.id, one.state]));
  return was ? (now.deeds ?? []).filter(({ id, state }) => ['done', 'failed', 'undone'].includes(state) && old.get(id) !== state) : [];
}
/** 正在写、改一份报告，或者正在归一遍类 */
const making = ({ doing }: AssistantLine) => Boolean(doing?.report || doing?.sort);
const same = (was: readonly AssistantLine[], now: readonly AssistantLine[]) => JSON.stringify(was) === JSON.stringify(now);
