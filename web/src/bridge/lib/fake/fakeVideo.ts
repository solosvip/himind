// 假外框照后台的样子另下一档视频（app/Sources/Agent/Library/Library+Video.swift，媒体下载第 03 张）：
// 只有检查经 setDetail 编的详情里写了 video 的能下。收到就把那个视频改成「在下」这一档、回它现在的样子，再说这一条变了；
// 过一会儿下好（地址换成本机的 himind://files/item/…，换掉原来那份），再说一遍（要停在「在下」：pace.ts 的 videoDownload）。
// video.failure 写了就是没下成、写它当原因。
// 挑的就是已经存好的那档：不再下，照原样回（和后台一样）。
// 点「转写」（视频转文字第 01 张，app/Sources/Agent/Transcribe/Transcriber.swift）也在这里：服务没设好回 428；
// 排着 → 在转、转到一半 → 转好（分段是 transcribe.segments），每一步都说这一条变了；
// 要停在哪一步：pace.ts 的 transcribe（接着整理的也是它）。transcribe.failure 写了就是没转成。
// transcribe.waitingFor 写了是假装内存不够两个本地模型一起跑（本地模型统一管理第 03 张）：和真后台一样，在转（等着装进内存）时写着在等谁，点「转写」、多选转文字的回话里也带；排着（前面还有视频）的不带。
// 几条一起转（第 04 张，列表多选「更多 → 转写」）：编的详情里还没转好的视频都照上面一样排上，转好的跳过，回排上几个、跳过几个；
// 没编详情的那几条当没有视频。
// 抖音的视频（抖音这条线第 07 张）：检查经 putMedia 加的视频详情写了 file 的（资料库记着的平台视频）也能转，转到哪了写在那份详情上；
// 小红书的视频笔记（小红书这条线第 08 张）：经 putNote 加的图文详情里的视频也一样；几张里夹着的也算，写着没有声音的不算（Instagram这条线第 07 张）。
// YouTube 没有字幕的视频（YouTube这条线第 08 张）：视频下载工具（fakeYouTubeTools.ts，video.youtubeTools 管它）没下好、点「转写」没带 tools 回 412；
// 带了就先在转、写着在等「下载视频下载工具」和下到几成，下好了接着照上面转，没下成就是没转成；几条一起转时工具没下好的 YouTube 那几条不算。
// 整理（第 05 张）：设置里开着「自动校对」的，转好以后接着排着整理 → 在整理 → 整理好（transcribe.tidied）或没整理成；
// 没给「校对」分模型时没整理成、写「先在设置「AI 功能」里…」。详情里点「校对」「重试」：没分模型回 428，还没转好 409。
// 翻译文字稿（待定第 29 张，translate）：和后台一样问完模型才回话（fakeShell 和推文翻译一起等）——没给「外文翻译」分模型回 428，
// 过一会儿回翻好的样子：时间线、整理稿每段前面加「译文：」，记下谁翻的；transcribe.translateFailure 写了回 502 说它。
// 要出「翻译」的文字稿由检查编详情时写 foreign: true（和后台一样，中文的不写）。
import { VIDEO_PATH } from '../detailProtocol';
import {
  TRANSCRIBE_MANY_PATH,
  TRANSCRIBE_START_PATH,
  TRANSCRIBE_TIDY_PATH,
  TRANSCRIBE_UNSET_STATUS,
  type TranscriptSegment,
} from '../transcribeProtocol';
import { NO_MODEL_STATUS } from '../translateProtocol';
import { BILI_TRANSCRIBE_NEED, TOOLS_DOWNLOADING, YOUTUBE_TOOLS_NEED_STATUS } from '../youtubeToolsProtocol';
import type { FakeReply } from './fakePages';
import { later } from './pace';
import { fakePictures, type FakePicturesControls } from './fakePictures';
import { FAKE_YOUTUBE_TOOLS_NEED, fakeYouTubeTools, type FakeYouTubeToolsControls } from './fakeYouTubeTools';

export interface FakeVideoControls {
  /** 认图里的字（fakePictures.ts） */
  pictures: FakePicturesControls;
  /** 写了就当下不成，详情里那个视频写这句原因 */
  failure: string | null;
  /** 叫过另下哪几档（按先后） */
  asked: { id: number; file: string; lines: number }[];
  /** 转文字：没转成的原因、转出的分段、叫过转哪几个；
   * 整理（第 05 张）：整理好的文字、没整理成的原因、叫过整理哪几个 */
  transcribe: {
    failure: string | null;
    segments: TranscriptSegment[];
    asked: { id: number; file: string }[];
    many: number[][];
    tidied: string;
    tidyFailure: string | null;
    tidyAsked: { id: number; file: string }[];
    /** 翻译文字稿（待定第 29 张）：写了就当模型那边没成、502 回这句；叫过翻哪几个 */
    translateFailure: string | null;
    translateAsked: { id: number; file: string }[];
    /** 假装内存不够：在等谁做完（「建索引」），null 不用等 */
    waitingFor: string | null;
  };
  /** 视频下载工具（YouTube这条线第 08 张） */
  youtubeTools: FakeYouTubeToolsControls;
}

/** 没给「校对」分模型（和后台 TranscribeAPI.noModel 一样） */
export const FAKE_NO_TIDY_MODEL = '尚未为「校对」选择模型，请在设置的「AI 功能」中选择';
/** 和后台 TranslateAPI.noModel 一样 */
export const FAKE_NO_TRANSLATE_MODEL = '尚未选择翻译模型，请在设置的「AI 功能」中选择';

interface WireVideo {
  file: string;
  src?: string;
  state: string;
  error?: string;
  lines: number;
  qualities: { lines: number }[];
  transcript?: {
    state: string;
    progress: number;
    error?: string;
    waiting_for?: string;
    segments: TranscriptSegment[];
    tidied?: string;
    tidying?: { state: string; error?: string };
    models?: { transcribed?: string; tidied?: string; translated?: string };
    translation?: { segments: string[]; tidied?: string };
    foreign?: true;
    translating?: { state: string; error?: string };
  };
}

/** 本机模型转好的记成这个名字（和后台 LocalSpeech.label 一样） */
export const FAKE_LOCAL_SPEECH = 'Qwen3-ASR 1.7B（本机）';

interface Hooks {
  online(): boolean;
  /** 用什么转设好没有：设好了是 null，没设好是差什么（和后台回的一样） */
  missing(): string | null;
  /** 开着「自动校对」没有 */
  tidy(): boolean;
  /** 给「校对」「外文翻译」分的模型叫什么；没分是 null */
  model(use: 'tidyTranscript' | 'translate'): string | null;
  /** 转好了记下谁转的（待定第 29 张，和后台一样：本机模型写「Qwen3-ASR 1.7B（本机）」，网上的服务写模型名）；没设好是 null */
  speech(): string | null;
  /** 这一条的视频详情（抖音）、图文详情（小红书视频笔记）；没有是 null */
  media(id: number): Wire | null;
  note(id: number): Wire | null;
  /** 公众号原版里的视频（第 25 张，__fakeShell.articles 里摆的）；没有是空的 */
  article(id: number): readonly Wire[];
  /** 哪个来源的：YouTube、没下到本机的哔哩哔哩视频，转写前要先下工具 */
  source(id: number): string | undefined;
}

type Wire = Record<string, unknown>;

/** 一条详情里所有的视频：第一条、推文串、评论和回复、它们引用的、长文里的 */
function videos(detail: Wire): WireVideo[] {
  const posts = (value: unknown): Wire[] => (Array.isArray(value) ? (value as Wire[]) : []);
  const comments = (list: unknown): Wire[] => posts(list).flatMap((one) => [one.post as Wire, ...comments(one.replies)]);
  const all = [detail.root as Wire, ...posts(detail.thread), ...comments(detail.comments)].flatMap((post) => [post, ...posts(post.quote)]);
  const media = all.flatMap((post) => {
    const article = post.article as { cover?: Wire; blocks?: Wire[] } | undefined;
    const blocks = (article?.blocks ?? []).flatMap((block) => (block.kind === 'media' ? [block.medium as Wire] : []));
    return [...posts(post.media), ...(article?.cover ? [article.cover] : []), ...blocks];
  });
  return media.flatMap((one) => (one.video ? [one.video as WireVideo] : []));
}

/** 假的转出来的话：一段一句，五句（详情里先收起、露出几行） */
const SAID = ['大家好，今天聊聊怎么做笔记。', '先说为什么要记：记下来的东西才能被找回来。', '再说记什么：别人的观点、自己的想法、要做的事。', '最后说怎么记：一条一件事，写清楚出处。', '好，今天就到这里。'];
const SEGMENTS = SAID.map((text, n) => ({ start: n * 7.5, end: n * 7.5 + 7, text }));
/** 假的整理稿：两段 */
const TIDIED = `${SAID.slice(0, 3).join('')}\n\n${SAID.slice(3).join('')}`;

export function fakeVideo(custom: ReadonlyMap<number, unknown>, changed: (ids: number[]) => void, hooks: Hooks) {
  const { online, missing: unset, tidy, model, speech } = hooks;
  const tidyModel = () => model('tidyTranscript');
  /** 这一条里能转的视频：编的推文详情里的，或者资料库记着的那个平台视频（视频详情写了 file 的就是它自己），或者视频笔记的视频、图文里夹着的，或者公众号原版里的 */
  const found = (id: number): WireVideo[] => {
    const detail = custom.get(id) as Wire | undefined;
    // YouTube 的那份详情（标题简介、数字）里没有视频，视频在视频详情那份上
    const own = detail ? videos(detail) : [];
    if (own.length) return own;
    const article = hooks.article(id);
    if (article.length) return article as unknown as WireVideo[];
    const media = hooks.media(id);
    // 多集的哔哩哔哩视频：每一集各转各的
    if (Array.isArray(media?.parts)) return media.parts as WireVideo[];
    if (media?.kind === 'video' && typeof media.file === 'string') return [media as unknown as WireVideo];
    const note = hooks.note(id);
    const slides = Array.isArray(note?.images) ? (note.images as Wire[]).map((one) => one.video) : [];
    return ([note?.video, ...slides] as (Wire | undefined)[]).filter((one) => typeof one?.file === 'string' && one.silent !== true) as unknown as WireVideo[];
  };
  const tools = fakeYouTubeTools(online);
  /** 转这个视频要先下工具时后台说的话；用不着、工具下好了是 null */
  function missingTools(id: number, video: WireVideo): string | null {
    if (tools.ready()) return null;
    const source = hooks.source(id);
    if (source === 'youtube') return FAKE_YOUTUBE_TOOLS_NEED;
    return source === 'bili' && video.state !== 'done' ? BILI_TRANSCRIBE_NEED : null;
  }
  const pictures = fakePictures(custom, changed);
  const controls: FakeVideoControls = {
    youtubeTools: tools.controls,
    pictures: pictures.controls,
    failure: null,
    asked: [],
    transcribe: {
      failure: null, segments: SEGMENTS, asked: [], many: [], tidied: TIDIED, tidyFailure: null, tidyAsked: [],
      translateFailure: null, translateAsked: [], waitingFor: null,
    },
  };

  function transcribe(body: string | undefined): FakeReply {
    if (!online()) return { status: 0, body: { error: '无法连接后台' } };
    const { id, file, tools: agreed } = JSON.parse(body ?? '{}') as { id?: number; file?: string; tools?: boolean };
    if (typeof id !== 'number' || typeof file !== 'string') return { status: 400, body: { error: '要写收藏编号和文件名' } };
    const missing = unset();
    if (missing) return { status: TRANSCRIBE_UNSET_STATUS, body: { error: missing } };
    const video = found(id).find((one) => one.file === file);
    if (!video) return { status: 404, body: { error: `此收藏中已没有此视频：${file}` } };
    const missingTool = missingTools(id, video);
    if (missingTool && agreed !== true) return { status: YOUTUBE_TOOLS_NEED_STATUS, body: { error: missingTool } };
    controls.transcribe.asked.push({ id, file });
    return { status: 200, body: { ...(missingTool ? fetchFirst(id, video) : begin(id, video)) } };
  }

  /** 几条一起转：还没转好的排上（排着、在转的照旧），转好的跳过 */
  function transcribeMany(body: string | undefined): FakeReply {
    if (!online()) return { status: 0, body: { error: '无法连接后台' } };
    const { ids, tools: agreed } = JSON.parse(body ?? '{}') as { ids?: unknown; tools?: boolean };
    if (!Array.isArray(ids) || !ids.length || !ids.every((one) => Number.isInteger(one) && one > 0)) return { status: 400, body: { error: 'ids 要写收藏的编号' } };
    const missing = unset();
    if (missing) return { status: TRANSCRIBE_UNSET_STATUS, body: { error: missing } };
    const need = (ids as number[]).flatMap((id) => found(id).map((video) => (video.transcript?.state === 'done' ? null : missingTools(id, video))));
    if (need.includes(BILI_TRANSCRIBE_NEED) && agreed !== true) return { status: YOUTUBE_TOOLS_NEED_STATUS, body: { error: BILI_TRANSCRIBE_NEED } };
    controls.transcribe.many.push(ids as number[]);
    let [queued, skipped] = [0, 0];
    for (const id of ids as number[]) {
      for (const video of found(id)) {
        const missingTool = missingTools(id, video);
        // 没有字幕的 YouTube 视频当没有视频
        if (missingTool === FAKE_YOUTUBE_TOOLS_NEED) continue;
        if (video.transcript?.state === 'done') skipped += 1;
        else {
          if (missingTool) fetchFirst(id, video);
          else begin(id, video);
          queued += 1;
        }
      }
    }
    const { waitingFor } = controls.transcribe;
    return { status: 200, body: { queued, skipped, ...(waitingFor && queued > 0 && { waiting_for: waitingFor }) } };
  }

  /** 做下一步、说这一条变了 */
  function step(id: number, next: () => void) {
    later('transcribe', () => {
      next();
      changed([id]);
    });
  }

  /** 排上一个视频：排着 → 在转一半 → 转好或没转成（开着整理的接着整理），每一步说这一条变了；已经排着、在转的照旧。回它现在的样子 */
  /** fetched：工具刚下好、接着转的（那一行已经是在转） */
  function begin(id: number, video: WireVideo, fetched = false): NonNullable<WireVideo['transcript']> {
    const { transcribe: plan } = controls;
    if (!fetched && (video.transcript?.state === 'queued' || video.transcript?.state === 'running')) return video.transcript;
    const before = video.transcript?.state === 'done' ? video.transcript.segments : [];
    const waiting = plan.waitingFor ? { waiting_for: plan.waitingFor } : {};
    video.transcript = { state: fetched ? 'running' : 'queued', progress: 0, segments: before };
    setTimeout(() => changed([id]), 0);
    step(id, () => {
      video.transcript = { state: 'running', progress: plan.waitingFor ? 0 : 0.5, segments: before, ...waiting };
      step(id, () => {
        if (plan.failure) video.transcript = { state: 'failed', progress: 0, error: plan.failure, segments: before };
        else {
          const by = speech();
          video.transcript = { state: 'done', progress: 1, segments: plan.segments, ...(by && { models: { transcribed: by } }) };
          if (tidy() && plan.segments.length) tidyUp(id, video);
        }
      });
    });
    return { ...video.transcript, ...waiting };
  }

  /** 工具没下好（用户答应了先下）：在转、写着在等下工具和下到几成，下好了照常转，没下成就是没转成 */
  function fetchFirst(id: number, video: WireVideo): NonNullable<WireVideo['transcript']> {
    if (video.transcript?.state === 'queued' || video.transcript?.state === 'running') return video.transcript;
    const before = video.transcript?.state === 'done' ? video.transcript.segments : [];
    const waiting = (progress: number) => {
      video.transcript = { state: 'running', progress, segments: before, waiting_for: TOOLS_DOWNLOADING };
      changed([id]);
    };
    // 和后台一样：先排着、回话（不带 waiting_for，带了详情会说成内存不够在排队），开始做了才写在等下工具
    video.transcript = { state: 'queued', progress: 0, segments: before };
    setTimeout(() => {
      waiting(0);
      void tools.prepare(waiting).then((ready) => {
        if (ready) return void begin(id, video, true);
        video.transcript = { state: 'failed', progress: 0, error: `视频下载工具下载失败：${tools.controls.failure ?? '原因未知'}`, segments: before };
        changed([id]);
      });
    }, 0);
    return { ...video.transcript };
  }

  /** 整理一个转好的视频：排着整理 → 在整理 → 整理好或没整理成（没分模型也算没整理成） */
  function tidyUp(id: number, video: WireVideo) {
    const done = video.transcript!;
    if (done.tidying?.state === 'queued' || done.tidying?.state === 'running') return;
    const set = (tidying: { state: string; error?: string } | undefined, tidied?: string) => {
      const { tidying: _, tidied: __, ...rest } = video.transcript!;
      video.transcript = { ...rest, ...(tidying && { tidying }), ...(tidied !== undefined && { tidied }) };
    };
    set({ state: 'queued' }, done.tidied);
    step(id, () => {
      set({ state: 'running' }, done.tidied);
      step(id, () => {
        const failure = !tidyModel() ? FAKE_NO_TIDY_MODEL : controls.transcribe.tidyFailure;
        if (failure) set({ state: 'failed', error: failure }, done.tidied);
        else {
          set(undefined, controls.transcribe.tidied);
          video.transcript = { ...video.transcript!, models: { ...video.transcript!.models, tidied: tidyModel()! } };
        }
      });
    });
  }

  /** 详情里点「校对」「重试」 */
  function tidyOne(body: string | undefined): FakeReply {
    if (!online()) return { status: 0, body: { error: '无法连接后台' } };
    const { id, file } = JSON.parse(body ?? '{}') as { id?: number; file?: string };
    if (typeof id !== 'number' || typeof file !== 'string') return { status: 400, body: { error: '要写收藏编号和文件名' } };
    if (!tidyModel()) return { status: TRANSCRIBE_UNSET_STATUS, body: { error: FAKE_NO_TIDY_MODEL } };
    const video = found(id).find((one) => one.file === file);
    if (!video) return { status: 404, body: { error: `此收藏中已没有此视频：${file}` } };
    if (video.transcript?.state !== 'done') return { status: 409, body: { error: '此视频尚无文字稿，无法校对' } };
    controls.transcribe.tidyAsked.push({ id, file });
    tidyUp(id, video);
    setTimeout(() => changed([id]), 0);
    return { status: 200, body: { ...video.transcript } };
  }

  /** 卡片里点「翻译」（待定第 29 张）：问完模型才回话，回的时候说这一条变了（changed） */
  function translate(body: string | undefined): Promise<FakeReply & { changed?: number[] }> {
    const { id, file } = JSON.parse(body ?? '{}') as { id?: number; file?: string };
    const video = typeof id === 'number' ? found(id).find((one) => one.file === file) : undefined;
    const done = video?.transcript;
    if (!video || typeof id !== 'number' || typeof file !== 'string') return Promise.resolve({ status: 404, body: { error: '此收藏中已没有此视频' } });
    if (done?.state !== 'done') return Promise.resolve({ status: 409, body: { error: '此视频尚无文字稿，无法翻译' } });
    const name = model('translate');
    if (!name) return Promise.resolve({ status: NO_MODEL_STATUS, body: { error: FAKE_NO_TRANSLATE_MODEL } });
    controls.transcribe.translateAsked.push({ id, file });
    const tr = (text: string) => (text.trim() ? `译文：${text}` : '');
    return new Promise((resolve) =>
      later('translateTranscript', () => {
        const failure = controls.transcribe.translateFailure;
        if (failure) return resolve({ status: 502, body: { error: failure } });
        const tidied = done.tidied?.split(/\n\s*\n/).map(tr).join('\n\n');
        const translation = { segments: done.segments.map((one) => tr(one.text)), ...(tidied && { tidied }) };
        // 和后台一样：卡片里翻好了，开着「外文的转完翻成中文」时没翻成的那一行清掉
        const { translating: _cleared, ...rest } = done;
        video.transcript = { ...rest, translation, models: { ...done.models, translated: name } };
        resolve({ status: 200, body: { ...video.transcript }, changed: [id] });
      }),
    );
  }

  function answer(method: string, path: string, body: string | undefined, params: URLSearchParams): FakeReply | null {
    const toolsReply = pictures.answer(method, path, body, params) ?? tools.handle(method, path, body);
    if (toolsReply) return toolsReply;
    if (path === TRANSCRIBE_START_PATH) return method === 'POST' ? transcribe(body) : { status: 405, body: { error: '只收 POST' } };
    if (path === TRANSCRIBE_MANY_PATH) return method === 'POST' ? transcribeMany(body) : { status: 405, body: { error: '只收 POST' } };
    if (path === TRANSCRIBE_TIDY_PATH) return method === 'POST' ? tidyOne(body) : { status: 405, body: { error: '只收 POST' } };
    if (path !== VIDEO_PATH) return null;
    if (method !== 'POST') return { status: 405, body: { error: '只收 POST' } };
    if (!online()) return { status: 0, body: { error: '无法连接后台' } };
    const asked = JSON.parse(body ?? '{}') as { id?: number; file?: string; lines?: number };
    const { id, file, lines } = asked;
    if (typeof id !== 'number' || typeof file !== 'string' || typeof lines !== 'number') return { status: 400, body: { error: '要写收藏编号、文件名和几 p' } };
    const detail = custom.get(id) as Wire | undefined;
    const video = detail && videos(detail).find((one) => one.file === file);
    if (!video) return { status: 404, body: { error: '这条收藏里没有这个视频' } };
    if (!video.qualities.some((one) => one.lines === lines)) return { status: 400, body: { error: `此视频没有 ${lines}p 清晰度` } };
    controls.asked.push({ id, file, lines });
    if (video.state === 'done' && video.lines === lines) return { status: 200, body: { ...video } };
    Object.assign(video, { lines, state: 'pending' });
    delete video.error;
    // 和后台一样：先回话，再说这一条变了
    setTimeout(() => changed([id]), 0);
    later('videoDownload', () => {
      if (controls.failure) Object.assign(video, { state: 'failed', error: controls.failure });
      else Object.assign(video, { state: 'done', src: `himind://files/item/${id}/${file}?v=${lines}p` });
      changed([id]);
    });
    return { status: 200, body: { ...video } };
  }

  return { controls, answer, translate };
}
