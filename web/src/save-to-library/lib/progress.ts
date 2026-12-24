// 进度和结果的话：侧栏那一行、进度窗口、右下角的提示条都照这里写。只有计算。
import type { ExtractJob } from '../../bridge';

type NameOf = (direction: string) => string;

const RUNNING = new Set<ExtractJob['state']>(['queued', 'reading', 'splitting', 'settling']);
export const isRunning = (job: ExtractJob) => RUNNING.has(job.state);
/** 整队停在这里，要用户去改（没选模型、密钥不对、余额不足） */
export const isStuck = (job: ExtractJob) => job.state === 'queued' && job.why !== null;

const total = (job: ExtractJob) => job.made.reduce((sum, one) => sum + one.entries, 0);
const made = (job: ExtractJob, nameOf: NameOf) => job.made.map((one) => `${nameOf(one.direction)} ${one.entries} 条`);

/** 整队停住时该去设置的哪一页：话里说了「模型」的去那一页，别的（没选模型、余额）去「AI 功能」 */
export const settingsFor = (why: string) => (why.includes('「模型」') ? '模型' : 'AI 功能');
/** 开不了始的原因要不要去设置里改：收藏本身没内容那种，去了也没用 */
export const needsSettings = (why: string) => /模型|密钥|余额|设置/.test(why);

/** 进度窗口最多列几件：没拆成的全列，做完的多出来的不占地方 */
const SHOWN = 20;

export interface Listing {
  shown: ExtractJob[];
  /** 没单独列出来、还排着的几件 */
  queued: number;
}

/**
 * 照用户关心的先后列：正在做的、停住的，没拆成的，刚做完的；排着的收成一行。
 * 没有在做的时候（刚开始、模型忙、整队停住）排头那一件单独列：为什么没动写在它上面，也能停。
 */
export function listing(jobs: readonly ExtractJob[]): Listing {
  const going = jobs.filter((job) => isRunning(job) && job.state !== 'queued');
  const queued = jobs.filter((job) => job.state === 'queued');
  const head = going.length ? [] : queued.slice(0, 1);
  const first = [...going, ...head, ...jobs.filter((job) => job.state === 'failed')];
  const over = jobs.filter((job) => job.state === 'done' || job.state === 'canceled');
  return { shown: [...first, ...over.slice(0, Math.max(0, SHOWN - first.length))], queued: queued.length - head.length };
}

export interface Summary {
  /** 正在做的几件（停住的不算） */
  running: number;
  /** 整队停住时为什么 */
  paused: string | null;
  /** 没拆成、用户还没看过的 */
  failed: readonly ExtractJob[];
}

export function summary(jobs: readonly ExtractJob[], seen: ReadonlySet<string>): Summary {
  return {
    running: jobs.filter((job) => isRunning(job) && !isStuck(job)).length,
    paused: jobs.find(isStuck)?.why ?? null,
    failed: jobs.filter((job) => job.state === 'failed' && !seen.has(job.id)),
  };
}

const clock = (at: string) => new Date(at).toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', hour12: false });

/** 进度窗口里这一件现在在干什么 */
export function stateLine(job: ExtractJob, nameOf: NameOf): string {
  if (job.state === 'failed') return `拆解失败：${job.why ?? '原因未知'}`;
  if (job.state === 'canceled') return job.why ? `已停止：${job.why}` : '已停止';
  if (job.state === 'done') return total(job) ? `已拆出 ${total(job)} 条：${made(job, nameOf).join('、')}` : '没有可拆出的内容';
  if (isStuck(job)) return `已暂停：${job.why}`;
  if (job.waits) return job.until ? `${job.waits}（${clock(job.until)}）` : job.waits;
  if (job.state === 'queued') return job.ahead ? `排队中，前面 ${job.ahead} 条` : '排队中';
  if (job.state === 'reading') return '正在识别图片中的文字';
  if (job.state === 'settling') return '正在归入知识树';
  return job.doing ? `正在拆解：${nameOf(job.doing)}` : '正在拆解';
}

/** 下面一行一样：长进哪个主题、几句待归类（这两种点得过去），别的只是说一声 */
export type ResultLine =
  | { kind: 'topic'; id: string; name: string; did: string }
  | { kind: 'waiting'; count: number }
  | { kind: 'note'; text: string };

export function resultLines(job: ExtractJob, nameOf: NameOf): ResultLine[] {
  const notes = [
    // 做完了的上面那一句已经说了各拆出几条
    ...(job.state === 'done' ? [] : made(job, nameOf)),
    ...job.nothing.map((one) => `${nameOf(one.direction)}没有可拆出的内容：${one.why}`),
    // 整件没拆成、原因和上面那一行一样的，不再一个方向说一遍
    ...job.missed.filter((one) => !(job.state === 'failed' && one.why === job.why)).map((one) => `${nameOf(one.direction)}拆解失败：${one.why}`),
    ...(job.unseen ? [`${job.unseen} 张图片不在这台电脑上，图中文字未识别`] : []),
    ...(job.unheard ? [`${job.unheard} 段视频没有文字稿，其中的内容未读取`] : []),
  ];
  return [
    ...job.grew.map((one) => ({ kind: 'topic' as const, id: one.topic.id, name: one.topic.name, did: one.did })),
    ...(job.waiting ? [{ kind: 'waiting' as const, count: job.waiting }] : []),
    ...notes.map((text) => ({ kind: 'note' as const, text })),
  ];
}

export interface Announcement {
  text: string;
  /** 长进了哪个主题（只长进一个时）：点「查看」去那一页；别的去进度窗口 */
  topic: string | null;
}

/** 一件做完、没拆成了，右下角说的那一句 */
export function announcement(job: ExtractJob): Announcement {
  if (job.state === 'failed') return { text: `「${job.title}」拆解失败`, topic: null };
  const [first] = job.grew;
  if (first && job.grew.length === 1) return { text: `已补充到「${first.topic.name}」`, topic: first.topic.id };
  if (first) return { text: `已补充到 ${job.grew.length} 个主题`, topic: null };
  return { text: total(job) ? `「${job.title}」已拆出 ${total(job)} 条` : `「${job.title}」没有可拆出的内容`, topic: null };
}

/** 一批（一次存了几条）全做完了说的那一句；全是自己停下的不说 */
export function batchSaid(jobs: readonly ExtractJob[]): (Announcement & { failed: boolean }) | null {
  const done = jobs.filter((job) => job.state === 'done');
  const failed = jobs.filter((job) => job.state === 'failed').length;
  if (!done.length && !failed) return null;
  const topics = new Set(done.flatMap((job) => job.grew.map((one) => one.topic.id)));
  const said = [done.length && `已拆解 ${done.length} 条`, topics.size && `补充到 ${topics.size} 个主题`, failed && `${failed} 条拆解失败`];
  const only = !failed && topics.size === 1 ? [...topics][0]! : null;
  return { text: said.filter(Boolean).join('，'), topic: only, failed: failed > 0 };
}

/** 上回看到的状态（号 → 状态）和这回的比，哪几件刚做完、刚失败。头一回看到的不算（开窗口时不把旧的说一遍） */
export function justFinished(before: ReadonlyMap<string, ExtractJob['state']>, jobs: readonly ExtractJob[]): ExtractJob[] {
  return jobs.filter((job) => (job.state === 'done' || job.state === 'failed') && RUNNING.has(before.get(job.id) ?? job.state));
}
