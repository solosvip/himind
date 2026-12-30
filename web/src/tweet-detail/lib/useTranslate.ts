// 详情里点「翻译」（第 1 段第 23 张工单）：一组正在翻、上回没翻成，这次看时哪几条切回了原文（不存，换一条、关掉再开都回到译文）。
// 翻好了后台回重算好的详情，直接换上（put）；后台接着也会说这一条变了，再要一次也是同一份。
// 没给「外文翻译」选模型：提示条说清，带「去设置」（onPickModel，到设置 › AI 功能）；那一行还是「翻译」，选好了回来再点。
// 模型那边没成、后台没开：提示条说原因，那一行变「重试翻译」。
// 翻的时候后台翻好几段就说一回这一条变了，详情重要一遍：翻好的段换上中文、带着翻到几成（detail.progress）；关掉再开、别处开始翻的也照它写。
// 翻到一半没成的，翻好的留着，那一行写「继续翻译」，点了只翻剩下的。
// 存进来的后台自己翻（待定第 274 张，detail.auto）：排着的正文那一行写「等待翻译」和「立即翻译」，没翻成的写原因和「重试翻译」；
// 正轮到它时评论区那颗按钮写「正在翻译」，在翻的那几条（detail.translating）各自也写。
// 评论区的「全部翻译」（translateGroups.ts）：几条一组接着要，在翻的那几条各自那一行也写「正在翻译」；一组没翻成就停下、按钮变「重试全部翻译」。
import { createContext, useContext, useMemo, useRef, useState } from 'react';
import { TRANSLATE_MAIN, translateComments, type Detail, type Post, type Shell, type TranslationProgress } from '../../bridge';
import { showTranslateRefused } from '../../translate-flow';
import { commentPosts, groups, IN_FLIGHT, type AllLine } from './translateGroups';
import { halfTranslated, hasTranslation, inChinese, mainIds, needsTranslation, partOf } from './translation';

export type LineState = 'idle' | 'waiting' | 'running' | 'paused' | 'failed' | 'translated' | 'original';

export interface Translating {
  /** 这一条现在画成什么样：有译文、没切回原文的画成中文 */
  view(post: Post): Post;
  /** 这一条下面那一行是什么；不能翻、也没译文的没有这一行 */
  line(post: Post): LineState | null;
  /** 正文翻到几成：只有第一条下面那一行写；没在翻、没停在半路的是 null */
  progress(post: Post): TranslationProgress | null;
  /** 后台自己翻没翻成是为什么：只有第一条下面那一行写；没有是 null */
  problem(post: Post): string | null;
  /** 这一条是第一条（换字时稳住正在读的地方，整页只要一处管） */
  leads(post: Post): boolean;
  /** 翻到哪了：又有字换上中文时变（在译文和原文之间切不变） */
  reached: string;
  /** 点了那一行：翻译、继续、重试，或者在译文和原文之间切 */
  act(post: Post): void;
  /** 评论区的「全部翻译」那颗按钮；评论都不能翻、也没翻过的没有这颗 */
  all(): AllLine | null;
  /** 点了它：全部翻、翻着时停下、翻完在全部译文和全部原文之间切 */
  actAll(): void;
}

interface State {
  item: number;
  running: ReadonlySet<string>;
  failed: ReadonlySet<string>;
  original: ReadonlySet<string>;
  /** 「全部翻译」在翻：点下去那一刻要翻的那几条 */
  planned: readonly string[] | null;
  /** 「全部翻译」上回停在没翻成 */
  allFailed: boolean;
}

/** 一回「全部翻译」：还没交的几组、停没停、有几组在翻 */
interface AllRun {
  item: number;
  queue: string[][];
  stopped: boolean;
  active: number;
}

const fresh = (item: number): State => ({ item, running: new Set(), failed: new Set(), original: new Set(), planned: null, allFailed: false });
const plus = (set: ReadonlySet<string>, ...more: string[]) => new Set([...set, ...more]);
const minus = (set: ReadonlySet<string>, ...less: string[]) => new Set([...set].filter((other) => !less.includes(other)));

export const TranslatingContext = createContext<Translating | null>(null);
export const useTranslating = () => useContext(TranslatingContext);

export function useTranslate(shell: Shell, item: number, detail: Detail | null, put: (detail: Detail) => void, onPickModel?: () => void): Translating | null {
  const [stored, setStored] = useState(() => fresh(item));
  const state = stored.item === item ? stored : fresh(item);
  const current = useRef(item);
  current.current = item;
  const progress = detail?.progress ?? null;
  const auto = detail?.auto ?? null;
  const kept = useRef(false);
  kept.current = (progress?.done ?? 0) > 0;
  const main = useMemo(() => (detail ? mainIds(detail) : new Set<string>()), [detail]);
  const comments = useMemo(() => (detail ? commentPosts(detail) : []), [detail]);
  const allRun = useRef<AllRun | null>(null);
  // 只改这一条的；换了一条以后才回来的那次不算
  const change = (of: number, next: (now: State) => State) => setStored((now) => next(now.item === of ? now : fresh(of)));
  // 这一条在翻：它那一组（各自点的、作者补充跟着 main）或者「全部翻译」、后台交出去的那几条里有它
  const busy = (post: Post) => state.running.has(partOf(main, post)) || state.running.has(post.id) || !!detail?.translating?.includes(post.id);

  async function run(part: string) {
    const of = item;
    change(of, (now) => ({ ...now, running: plus(now.running, part), failed: minus(now.failed, part) }));
    const result = await shell.translate(of, part);
    if (current.current !== of) return;
    change(of, (now) => ({ ...now, running: minus(now.running, part), failed: result.ok || result.reason === 'unset' ? now.failed : plus(now.failed, part) }));
    if (result.ok) return put(result.value);
    showTranslateRefused(result, onPickModel, part === TRANSLATE_MAIN && kept.current);
  }

  function startAll() {
    // 别的在翻的（各自点的、上一回停下时还没回来的）不再交
    const todo = comments.filter((post) => needsTranslation(post) && !busy(post));
    if (todo.length === 0) return;
    const run: AllRun = { item, queue: groups(todo), stopped: false, active: 0 };
    allRun.current = run;
    change(item, (now) => ({ ...now, planned: todo.map((post) => post.id), allFailed: false }));
    for (let k = 0; k < IN_FLIGHT; k++) void nextGroup(run);
  }

  async function nextGroup(run: AllRun) {
    const ids = run.stopped || current.current !== run.item ? undefined : run.queue.shift();
    if (!ids) {
      if (run.active === 0 && allRun.current === run) {
        allRun.current = null;
        change(run.item, (now) => ({ ...now, planned: null }));
      }
      return;
    }
    run.active += 1;
    change(run.item, (now) => ({ ...now, running: plus(now.running, ...ids) }));
    const result = await shell.translate(run.item, translateComments(ids));
    run.active -= 1;
    if (current.current !== run.item) return;
    change(run.item, (now) => ({ ...now, running: minus(now.running, ...ids) }));
    if (result.ok) put(result.value);
    else if (!run.stopped) {
      run.stopped = true;
      if (result.reason !== 'unset') change(run.item, (now) => ({ ...now, allFailed: true }));
      showTranslateRefused(result, onPickModel);
    }
    return nextGroup(run);
  }

  function stopAll() {
    if (allRun.current) allRun.current.stopped = true;
    allRun.current = null;
    change(item, (now) => ({ ...now, planned: null }));
  }

  function allLine(): AllLine | null {
    if (state.planned) {
      const left = new Set(comments.filter(needsTranslation).map((post) => post.id));
      return { state: 'running', done: state.planned.filter((id) => !left.has(id)).length, total: state.planned.length };
    }
    if (comments.some(needsTranslation)) {
      // 后台正翻着这一条：评论跟在正文后面，自己会翻到（用户点了正文的那一回不算）
      if (auto?.phase === 'running' && !state.running.has(TRANSLATE_MAIN)) return { state: 'auto', done: 0, total: 0 };
      // 正文翻好了、停在评论上的，原因写在这颗按钮上
      const why = auto?.phase === 'failed' && !needsTranslation(detail!.root) ? auto.problem : null;
      return { state: state.allFailed || why ? 'failed' : 'idle', done: 0, total: 0, ...(why && { problem: why }) };
    }
    const translated = comments.filter(hasTranslation);
    if (translated.length === 0) return null;
    return { state: translated.every((post) => state.original.has(post.id)) ? 'original' : 'translated', done: 0, total: 0 };
  }

  if (!detail) return null;
  const leads = (post: Post) => post.id === detail.root.id;
  function line(post: Post): LineState | null {
    const needs = needsTranslation(post);
    if (!needs && !hasTranslation(post)) return null;
    // 第一条下面那一行管整个正文：它自己早就翻好了，后面的还在翻、停在半路，也写在这里
    const whole = leads(post) ? progress : null;
    if (whole?.running || (needs && (busy(post) || ((progress?.running || auto?.phase === 'running') && main.has(post.id))))) return 'running';
    if (whole || (needs && halfTranslated(post))) return 'paused';
    if (needs) {
      if (state.failed.has(partOf(main, post))) return 'failed';
      return leads(post) && auto && auto.phase !== 'running' ? auto.phase : 'idle';
    }
    return state.original.has(post.id) ? 'original' : 'translated';
  }
  return {
    leads,
    reached: `${progress?.done ?? ''}/${comments.filter((post) => !needsTranslation(post)).length}/${needsTranslation(detail.root)}`,
    line,
    progress: (post) => (leads(post) ? progress : null),
    problem: (post) => (leads(post) && auto?.phase === 'failed' ? auto.problem : null),
    view: (post) => (hasTranslation(post) && !state.original.has(post.id) ? inChinese(post) : post),
    act(post) {
      const now = line(post);
      if (now === 'running') return;
      if (now === 'paused' || needsTranslation(post)) {
        if (!busy(post)) void run(partOf(main, post));
        return;
      }
      change(item, (now) => ({ ...now, original: now.original.has(post.id) ? minus(now.original, post.id) : plus(now.original, post.id) }));
    },
    all: allLine,
    actAll() {
      const line = allLine();
      if (!line || line.state === 'auto') return;
      if (line.state === 'running') return stopAll();
      if (line.state === 'idle' || line.state === 'failed') return startAll();
      const ids = comments.filter(hasTranslation).map((post) => post.id);
      change(item, (now) => ({ ...now, original: line.state === 'translated' ? plus(now.original, ...ids) : minus(now.original, ...ids) }));
    },
  };
}
