// 假外框的本地模型和本地处理（第 1 段第 34 张工单，localProtocol.ts；照新原型 设置.js 的 startDl、queue）：
// 下载时每 0.3 秒涨 4%（要下几样就按几样平分进度），下完自己打开、模型在内存里；处理队列开着时每 0.4 秒多处理 121 条。都记在内存里，刷新复原。
// 检查经 window.__fakeShell.local 摆布：一上来是什么状态（models、queue）、下到百分之几时没下成（failAt、failure，搜索第 04 张）。
// 在下时和后台一样另说这一步自己下了多少（current，待定第 25 张）：照总的百分之几折成这一步的，每秒多少照 speed（null 是还量不出）。
// 和后台一样列语义搜索（搜索第 04 张起）和本地语音识别（视频转文字第 03 张起），处理队列一直写（第 06 张起）。
// 一条收藏「现在处理」（第 06 张）：语义搜索下好了、开着才排上，记在 processed 里给检查看。
// wouldWait 写了是假装内存不够两个本地模型一起跑（本地模型统一管理第 03 张）：点「现在开始」「现在处理」的回话里带着在等谁；
// 处理队列排着等内存时写 queue.waitingFor。
// 按意思搜（搜索第 05 张）的接口转给 fakeSemantic.ts：它要看这里记的语义搜索开没开、模型在不在内存里；holdPrepare、releasePrepare 是它的那道闸。
// 设置「给其他 AI 用」里「本地模型」（本地模型共享第 03 张）转给 fakeSharing.ts：别的程序用得上的照这里语义搜索开没开；?sharing=<样子> 时语义搜索一上来就下好、开着。
import { LOCAL_MODEL_PATH, LOCAL_PATH, LOCAL_PROCESS_PATH, LOCAL_QUEUE_PATH, MODEL_KEYS, QUEUE_MODES, type LocalModel, type LocalQueue, type ModelKey } from '../localProtocol';
import type { WireItem } from '../protocol';
import { SEMANTIC_MEDIA_PATH, SEMANTIC_PATH } from '../semanticProtocol';
import type { fakeAI } from './fakeAI';
import type { FakeReply } from './fakePages';
import { fakeSemanticSearch, type FakeCounts, type FakeHits } from './fakeSemantic';
import { fakeReading, type FakeReadingControls } from './fakeReading';
import { fakeSharing, sharingScene, type FakeSharingControls } from './fakeSharing';
import { later } from './pace';

/** 每个模型要下几样（和 settings 模块里列的一样多） */
const PARTS: Record<ModelKey, number> = { semantic: 3, asr: 3, pictures: 3 };
/** 下好以后占多少（照 settings 模块里写的大小） */
const BYTES: Record<ModelKey, number> = { semantic: 5_400_000_000, asr: 3_100_000_000, pictures: 300_000_000 };
/** 干活时约占多少内存（和后台 SemanticSetup、SpeechSetup、PicturesSetup 的 memory 一样） */
const MEMORY: Record<ModelKey, number> = { semantic: 6_000_000_000, asr: 4_500_000_000, pictures: 1_200_000_000 };
const STEP = 4;
const QUEUE_STEP = 121;

export interface FakeLocalControls {
  models: Record<ModelKey, Omit<LocalModel, 'key' | 'part' | 'memory'>>;
  queue: LocalQueue;
  /** 在下时这一步每秒多少字节（待定第 25 张），null 是还量不出 */
  speed: number | null;
  /** 下到这个百分比时没下成（null 不出错），原因写 failure */
  failAt: number | null;
  failure: string;
  /** 按意思搜带 wait 的那一回先停住，等 releasePrepare() */
  holdPrepare: boolean;
  releasePrepare(): void;
  /** 点过「现在处理」的编号 */
  processed: number[];
  /** 假装内存不够：现在开始建索引的话要等谁做完（「转写」），null 不用等 */
  wouldWait: string | null;
  /** 假装手上那条要算很久（长视频）：点了「暂停」先写「处理完当前一条后暂停」 */
  slowItem: boolean;
  /** 假装点了「立即开始」后台没开始（刚好都算完了） */
  refuseStart: boolean;
  /** 假装内存不够：按意思搜要把模型装进内存时（回「正在准备」那一回）谁停下让路（「转写」），null 不用谁让 */
  searchPauses: string | null;
  /** 「搜什么」菜单里「图片」「视频」后面的数换成这几样（搜索第 07 张）；null 照收藏数，'failed' 是数不出来 */
  mediaCounts: FakeCounts;
  /** 按意思搜图片、视频时某几条命中的是哪个文件（评论、引用里的，行里没有的）；没写的照那一行最后一张 */
  mediaHits: FakeHits;
  /** 给本机其他程序用：开没开、有哪些程序（本地模型共享第 03 张） */
  sharing: FakeSharingControls;
  /** 给其他 AI 看收藏、知识库和提示词（知识库第 07 张） */
  reading: FakeReadingControls;
}

/** 语义搜索的模型共享出去叫什么（和后台一样是下的那个模型的名字） */
const SHARED_NAME = 'Qwen3-VL-Embedding-2B';

/** vectors 是语义搜索这会儿找谁算（fakeAI，待定第 303 张） */
export function fakeLocal(vectors: ReturnType<typeof fakeAI>['vectors']) {
  const scene = sharingScene(location.search);
  const reading = fakeReading(location.search);
  const sharing = fakeSharing(scene, () => {
    const { state, on } = controls.models.semantic;
    return state === 'ready' && on ? [{ name: SHARED_NAME, kind: 'embedding' }] : [];
  });
  const controls: FakeLocalControls = {
    models: {
      semantic: scene
        ? { state: 'ready', progress: 100, on: true, error: null, running: false, bytes: 5_371_000_000, updating: false }
        : { state: 'none', progress: 0, on: false, error: null, running: false, bytes: 0, updating: false },
      asr: { state: 'none', progress: 0, on: false, error: null, running: false, bytes: 0, updating: false },
      pictures: { state: 'none', progress: 0, on: false, error: null, running: false, bytes: 0, updating: false },
    },
    queue: { done: 18240, total: 52000, running: false, finishing: false, awake: false, mode: 'night', from: '23:00', to: '08:00', plug: true, slow: false, perItem: null },
    speed: 20_000_000,
    failAt: null,
    failure: '未能安装 Python（已尝试全部 2 个下载源）：无法连接网络',
    get holdPrepare() {
      return semantic.gate.hold;
    },
    set holdPrepare(hold) {
      semantic.gate.hold = hold;
    },
    releasePrepare: () => semantic.gate.release(),
    processed: [],
    wouldWait: null,
    slowItem: false,
    refuseStart: false,
    searchPauses: null,
    mediaCounts: null,
    mediaHits: {},
    sharing: sharing.controls,
    reading: reading.controls,
  };
  /** 按意思搜照谁的样子：找接口算的不用等它起来 */
  const model = () => {
    const meaning = vectors.meaning();
    if (meaning?.online) return { state: 'ready' as const, on: true, running: true };
    return meaning ? controls.models.semantic : { ...controls.models.semantic, on: false };
  };
  const semantic = fakeSemanticSearch(model, () => controls.mediaCounts, () => controls.mediaHits, () => controls.searchPauses);
  let downloading = false;
  /** 停掉排着的下一批 */
  let stopQueue = () => {};

  const body = () => ({
    models: MODEL_KEYS.map((key) => {
      const m = controls.models[key];
      const part = Math.min(PARTS[key] - 1, Math.floor(m.progress / (100 / PARTS[key])));
      return { key, ...m, error: m.error ?? undefined, part, memory: MEMORY[key], current: m.state === 'downloading' ? current(key, m.progress, part) : undefined };
    }),
    // 照真后台写：字段名是下划线的（一条几秒 per_item、在等谁 waiting_for）
    queue: (({ perItem, waitingFor, ...rest }) => ({ ...rest, per_item: perItem, waiting_for: waitingFor }))(controls.queue),
    meaning: vectors.meaning() ?? undefined,
  });

  /** 总的百分之几折成这一步的：几样平分总量 */
  function current(key: ModelKey, progress: number, part: number) {
    const share = 100 / PARTS[key];
    const total = Math.round(BYTES[key] / PARTS[key]);
    const done = Math.min(total, Math.round((total * (progress - part * share)) / share));
    return { done, total, speed: controls.speed ?? undefined };
  }

  function tickDownloads() {
    if (downloading) return;
    downloading = true;
    later('localModel', function step() {
      let busy = false;
      for (const key of MODEL_KEYS) {
        const m = controls.models[key];
        if (m.state !== 'downloading') continue;
        m.progress = Math.min(100, m.progress + STEP);
        m.bytes = Math.round((BYTES[key] * m.progress) / 100);
        const { failAt, failure } = controls;
        if (failAt !== null && m.progress >= failAt) Object.assign(m, { state: 'failed', progress: failAt, error: failure });
        else if (m.progress >= 100) Object.assign(m, { state: 'ready', on: true, running: true, bytes: BYTES[key], updating: false });
        else busy = true;
      }
      if (busy) later('localModel', step);
      else downloading = false;
    });
  }

  function tickQueue() {
    stopQueue();
    if (!controls.queue.running) return;
    stopQueue = later('localQueue', () => {
      const q = controls.queue;
      q.done = Math.min(q.total, q.done + QUEUE_STEP);
      if (q.done >= q.total) Object.assign(q, { running: false, awake: false });
      tickQueue();
    });
  }

  function answer(method: string, path: string, raw: string | undefined, query?: URLSearchParams, items: readonly WireItem[] = []): FakeReply | Promise<FakeReply> | null {
    if (path === SEMANTIC_PATH || path === SEMANTIC_MEDIA_PATH) return semantic.answer(method, query ?? new URLSearchParams(), items, path);
    if (sharing.paths.includes(path)) return sharing.answer(method, path, raw);
    if (reading.paths.includes(path)) return reading.answer(method, path, raw);
    if (path !== LOCAL_PATH && path !== LOCAL_MODEL_PATH && path !== LOCAL_QUEUE_PATH && path !== LOCAL_PROCESS_PATH) return null;
    if (path === LOCAL_PATH) return method === 'GET' ? { status: 200, body: body() } : { status: 405, body: { error: `${path} 不收 ${method}` } };
    if (method !== 'POST') return { status: 405, body: { error: `${path} 不收 ${method}` } };
    let asked: Record<string, unknown>;
    try {
      asked = JSON.parse(raw ?? '') as Record<string, unknown>;
    } catch {
      return { status: 400, body: { error: '正文读不懂' } };
    }
    if (path === LOCAL_MODEL_PATH) {
      const key = MODEL_KEYS.find((one) => one === asked.key);
      if (!key) return { status: 400, body: { error: 'key 要写 semantic、asr 或 pictures' } };
      const m = controls.models[key];
      const action = asked.action;
      if (action === 'download' && (m.state === 'none' || m.state === 'failed')) Object.assign(m, { state: 'downloading', error: null });
      else if (action === 'resume' && (m.state === 'paused' || m.state === 'failed')) Object.assign(m, { state: 'downloading', error: null });
      else if (action === 'pause' && m.state === 'downloading') m.state = 'paused';
      else if ((action === 'on' || action === 'off') && m.state === 'ready') Object.assign(m, { on: action === 'on', running: m.running && action === 'on' });
      else if (action === 'delete' && ['ready', 'paused', 'failed'].includes(m.state)) Object.assign(m, { state: 'none', progress: 0, on: false, error: null, running: false, bytes: 0 });
      else return { status: 409, body: { error: `现在不能${String(action)}` } };
      if (key === 'semantic' && (action === 'on' || action === 'download')) vectors.turnedOn();
      if (m.state === 'downloading') {
        controls.failAt = controls.failAt !== null && m.progress >= controls.failAt ? null : controls.failAt;
        tickDownloads();
      }
      return { status: 200, body: body() };
    }
    if (path === LOCAL_PROCESS_PATH) {
      const ids = Array.isArray(asked.ids) ? asked.ids.filter((one): one is number => Number.isInteger(one)) : [];
      if (!ids.length) return { status: 400, body: { error: '正文要写 {"ids": [收藏的编号]}' } };
      if (!vectors.meaning()) return { status: 409, body: { error: '语义搜索未开启' } };
      controls.processed.push(...ids);
      return { status: 200, body: { queued: ids.length, ...(controls.wouldWait && { waiting_for: controls.wouldWait }) } };
    }
    const q = controls.queue;
    if (typeof asked.running === 'boolean') {
      const finishing = !asked.running && q.running && controls.slowItem, online = vectors.meaning()?.online !== undefined;
      q.running = asked.running && q.done < q.total && !controls.refuseStart;
      Object.assign(q, { finishing, awake: q.running && !online });
      // 找接口算的：暂停一直停着；点「立即开始」马上再试，歇着的那几样不写了
      if (online) Object.assign(q, { paused: asked.running ? undefined : true, held: undefined, stopped: undefined, until: undefined });
    }
    const mode = QUEUE_MODES.find((one) => one === asked.mode);
    if (mode) q.mode = mode;
    for (const key of ['from', 'to'] as const) if (typeof asked[key] === 'string' && /^\d{2}:\d{2}$/.test(asked[key])) q[key] = asked[key];
    for (const key of ['plug', 'slow'] as const) if (typeof asked[key] === 'boolean') q[key] = asked[key];
    // 假装内存不够：点了「现在开始」就排着等 wouldWait 做完（和真后台一样，之后每回读都写在等谁），暂停了不再等
    if (typeof asked.running === 'boolean') q.waitingFor = asked.running && controls.wouldWait ? controls.wouldWait : undefined;
    tickQueue();
    return { status: 200, body: body() };
  }

  return { controls, answer };
}
