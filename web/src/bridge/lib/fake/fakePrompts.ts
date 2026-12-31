// 假外框里提示词那几条（提示词第 01、02 张，照后台 app/Sources/Agent/Prompts/PromptRoutes.swift 的样子回）：记在内存里，刷新复原。
// 用户改的那几样（标星、题目、分类、换图、废纸篓）在 fakePromptEdits.ts，能换成哪几张图在 fakePromptPictures.ts，外文的翻成中文在 fakePromptChinese.ts。
// 存着的是编的二十来条（promptSamples.ts）：网址带 ?prompts=3 是只有三条、?prompts=0 是一条都没有、?prompts=1000 是一千条；?empty 时也是一条都没有。
// 带 ?films=14 的另有十四条视频的（filmSamples.ts），?webs=4 的另有四条前端的（webSamples.ts），?texts=14 的另有十四条文字的（textSamples.ts），
// ?sets=24 的图片、视频、文字各有一个二十四条的合集（setSamples.ts），?steps=1 的多一套先画图再做片子的（stepSamples.ts）；平时没有。
// 点了「整理提示词」先排着，再放一步是在找、又一步是找完（pace 的「prompts」管这两步），找完什么样照 controls.outcome，整理出几条就真多几条。
// 没选模型（uses.promptGather）时回 428。
import type { WireItem } from '../protocol';
import { PROMPT_PICTURES_PATH } from '../promptPicturesProtocol';
import { GATHER_PATH, PROMPTS_PATH, PROMPTS_PATHS, RETRY_PROMPTS_PATH, TRANSLATE_PROMPT_PATH } from '../promptsProtocol';
import { fakePromptChinese, type FakePromptChinese } from './fakePromptChinese';
import { EDIT_PATHS, fakePromptEdits, type RecordUndo } from './fakePromptEdits';
import { isShown, picturesOf, type FakePictures } from './fakePromptPictures';
import { DEAD_FILM, sampleFilm } from './filmSamples';
import { later, paceControls, pause } from './pace';
import { PROMPT_CATEGORIES, samplePrompt, USUAL, type WireCategory, type WirePrompt } from './promptSamples';
import { sampleSets } from './setSamples';
import { sampleSteps } from './stepSamples';
import { sampleText } from './textSamples';
import { sampleWeb } from './webSamples';

interface Run {
  phase: 'waiting' | 'downloading' | 'finding' | 'done' | 'failed';
  made?: number;
  missed?: number;
  none?: string;
  problem?: string;
}

export interface FakePromptsControls {
  /** 每条收藏整理到哪了 */
  runs: Map<number, Run>;
  /** 找完什么样 */
  outcome: Run;
  /** 直接把一条摆成这样，说它变了 */
  put(id: number, run: Run): void;
  /** 存着的，新的在前；废纸篓里的写着 trashed */
  list: WirePrompt[];
  categories: WireCategory[];
  /** 存着的换成这样，说这几条变了 */
  change(ids: number[], next: (was: WirePrompt[]) => WirePrompt[]): void;
  /** 整队停住了：为什么 */
  stopped: string | null;
  /** 编的视频全换成这一段能放的，说它们变了 */
  film(src: string): void;
  /** 在访达里显示过哪几条 */
  revealed: number[];
  /** 一条能换成哪几张图；问一回叫一回。要看慢的，先 pace.hold('/v1/prompts/pictures') */
  pictures(prompt: WirePrompt): FakePictures;
  /** 外文的翻成中文 */
  chinese: FakePromptChinese;
}

type Around = () => { ai: { uses: Record<string, string | undefined> }; settings: { automatic: { prompts: boolean } }; items: readonly WireItem[] };

export function fakePrompts(around: Around, deliver: (message: unknown) => void, recordUndo: RecordUndo) {
  const params = new URLSearchParams(globalThis.location?.search ?? '');
  const count = params.has('empty') ? 0 : Number(params.get('prompts') ?? USUAL), more = (name: string) => Number(params.get(name) ?? 0);
  let list: WirePrompt[] | null = null, next = 0;
  const chinese = fakePromptChinese({
    find: (id) => controls.list.find((one) => one.id === id), ready: () => !!around().ai.uses.translate,
    save: (id, chinese) => controls.change([id], (was) => was.map((one) => (one.id === id ? { ...one, chinese } : one))),
  });
  const controls: FakePromptsControls = {
    runs: new Map(),
    categories: [...PROMPT_CATEGORIES],
    revealed: [],
    pictures: picturesOf,
    chinese: chinese.controls,
    outcome: { phase: 'done', made: 3 },
    stopped: null,
    // 收藏读好了才知道出处是哪条：头一回问的时候再编
    get list() {
      const { items } = around();
      const some = (length: number, sample: typeof samplePrompt) => Array.from({ length }, (_, n) => chinese.faced(sample(n, items)));
      // 合集插进它存的那一天；别的本来就是新的在前
      const when = (one: WirePrompt) => Date.parse(one.saved);
      const placed = (all: WirePrompt[]) => (more('sets') ? [...sampleSets(more('sets'), items), ...all].sort((a, b) => when(b) - when(a)) : all);
      const steps = more('steps') ? sampleSteps(items) : [];
      return (list ??= placed([
        ...steps, ...some(count, samplePrompt), ...some(more('films'), sampleFilm), ...some(more('webs'), sampleWeb), ...some(more('texts'), sampleText),
      ]));
    },
    set list(to) {
      list = to;
    },
    put(id, run) {
      controls.runs.set(id, run);
      const made = run.phase === 'done' && run.made ? create(id, run.made) : [];
      deliver({ type: 'changed', ids: [id] });
      deliver({ type: 'prompts', ids: made });
    },
    change(ids, next) {
      controls.list = next(controls.list);
      deliver({ type: 'prompts', ids });
    },
    film(src) {
      const has = (one: WirePrompt) => one.media.some((each) => each.src === DEAD_FILM);
      const play = (one: WirePrompt) => ({ ...one, media: one.media.map((each) => (each.src === DEAD_FILM ? { ...each, src } : each)) });
      controls.change(controls.list.filter(has).map((one) => one.id), (was) => was.map((one) => (has(one) ? play(one) : one)));
    },
  };
  const no = (status: number, error: string) => ({ status, body: { error } });
  const yes = (body: unknown) => ({ status: 200, body });
  const edit = fakePromptEdits(controls, recordUndo);

  /** 从这条收藏里整理出几条，摆在最前面：有图的整理出图片提示词；网址带 ?texts 时，光有字的整理出文字提示词 */
  function create(item: number, made: number): number[] {
    const saved = new Date().toISOString(), pictured = !!around().items.find((one) => one.id === item)?.media?.length;
    const sample = params.has('texts') && !pictured ? sampleText : samplePrompt;
    const fresh = Array.from({ length: made }, () => ({ ...chinese.faced(sample(++next * 5, [])), id: 200_000 + next, item, saved }));
    controls.list = [...fresh, ...controls.list];
    return fresh.map((one) => one.id);
  }

  /** back：在收藏上点的，废纸篓里的也拿回来 */
  function gather(id = 0, back = false) {
    const item = around().items.find((one) => one.id === id);
    if (!item || item.source === 'github') return no(404, '找不到这条收藏，可能已被删除');
    if (item.needs_completion) return no(409, '这条收藏目前只有链接，还没有内容');
    if (!around().ai.uses.promptGather) return no(428, '未选择模型，请在设置的「AI 功能」中为「整理提示词」选择');
    const binned = back ? controls.list.filter((one) => one.item === id && one.trashed).map((one) => one.id) : [];
    if (binned.length) controls.change(binned, (was) => was.map((one) => (binned.includes(one.id) ? { ...one, trashed: undefined } : one)));
    controls.put(id, { phase: 'waiting' });
    later('prompts', () => {
      controls.put(id, { phase: 'finding' });
      later('prompts', () => controls.put(id, controls.outcome));
    });
    return yes({ phase: 'waiting' });
  }

  function pictured(id: number) {
    const prompt = controls.list.find((one) => one.id === id);
    if (!prompt) return no(404, '找不到这条提示词，可能已被删除');
    if (prompt.item === undefined) return no(409, '原收藏已删除，没有可更换的图片');
    const { choices, missing } = controls.pictures(prompt);
    return yes({ choices: choices.map(({ media, ...one }) => ({ ...one, ...(isShown(prompt, { media, ...one }) && { current: true }) })), missing });
  }

  function whole(ids: string | null) {
    const only = ids === null ? null : new Set(ids.split(',').map(Number));
    const coming = [...controls.runs].filter(([, run]) => run.phase !== 'done').map(([item, { phase, problem }]) => ({ item, phase, problem }));
    return yes({
      categories: controls.categories, prompts: controls.list.filter((one) => !only || only.has(one.id)), coming: coming.reverse(),
      ...(controls.stopped && { stopped: controls.stopped }), ...(!around().ai.uses.promptGather && { unset: true }),
      ...(!around().ai.uses.quickDecide && { manual: true }), ...(!around().settings.automatic.prompts && { off: true }),
    });
  }

  async function answer(method: string, path: string, raw: string | undefined, asked = new URLSearchParams()) {
    if (path === TRANSLATE_PROMPT_PATH) return chinese.answer(method, method === 'GET' ? Number(asked.get('id')) : (JSON.parse(raw!) as { id: number }).id);
    if (path === PROMPT_PICTURES_PATH) {
      if (paceControls.held(path)) await pause(path);
      if (method === 'GET') return pictured(Number(asked.get('id')));
    }
    const edits = EDIT_PATHS.includes(path), writes = edits || [GATHER_PATH, RETRY_PROMPTS_PATH].includes(path);
    if (writes !== (method === 'POST')) return no(405, `${path} 不收 ${method}`);
    const body = JSON.parse(raw ?? '{}') as { id?: number; back?: boolean };
    if (edits) return edit(path, body);
    if (path === GATHER_PATH) return gather(body.id, body.back);
    if (path === PROMPTS_PATH) return whole(asked.get('ids'));
    if (path === RETRY_PROMPTS_PATH) {
      if (!around().ai.uses.promptGather) return no(428, '未选择模型，请在设置的「AI 功能」中为「整理提示词」选择');
      const failed = [...controls.runs].filter(([, run]) => run.phase === 'failed').map(([item]) => item);
      controls.stopped = null;
      for (const item of failed) gather(item);
      return yes({ changed: failed });
    }
    if (!asked.has('id')) return no(400, 'id 要写收藏的编号');
    const run = controls.runs.get(Number(asked.get('id')));
    return run ? yes(run) : no(404, '这条收藏没有整理过提示词');
  }

  /** 在访达中显示一条的 提示词.md */
  function place(id: number) {
    if (!controls.list.some((one) => one.id === id)) return no(404, '找不到这条提示词，可能已被删除');
    controls.revealed.push(id);
    return yes({ path: `/假的资料库/提示词/${id}/提示词.md` });
  }

  return { controls, paths: PROMPTS_PATHS, answer, place };
}
