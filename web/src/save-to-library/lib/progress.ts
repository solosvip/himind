// 进度和结果的话：侧栏那一行、进度窗口、右下角的提示条都照这里写。只有计算。
import type { ExtractJob } from '../../bridge';
import { gotText, SAYING } from '../../knowledge';
import { dateText, spaced } from '../../shared';
import { nameOf as itemName } from '../../undo';

/** 一个方向拆出来的东西怎么叫（knowledge 的 thingOf） */
type NameOf = (direction: string) => string;

const RUNNING = new Set<ExtractJob['state']>(['queued', 'reading', 'splitting', 'settling']);
export const isRunning = (job: ExtractJob) => RUNNING.has(job.state);
/** 还没轮到：排着等拆的；拆完了、等着归入知识树的（在归的那一件不带等什么） */
export const isWaiting = (job: ExtractJob) => job.state === 'queued' || (job.state === 'settling' && (job.waits !== null || job.why !== null));
/** 整队停在这里，要用户去改（没选模型、密钥不对、余额不足） */
export const isStuck = (job: ExtractJob) => isWaiting(job) && job.why !== null;
/** 有几份没归入知识树，自己也不会再来了：等用户点重试 */
export const isUnplaced = (job: ExtractJob) => job.state === 'done' && job.unplaced !== null && job.unplaced.until === null;

/** 每个方向拆出了多少：说法照句数，别的照条数。以前拆的没记几句，只写拆出了说法 */
const made = (job: ExtractJob, nameOf: NameOf) =>
  job.made.flatMap(({ direction, entries, says }) => {
    const name = nameOf(direction);
    if (says !== null) return says ? [gotText(says, 0)] : [];
    return [name === SAYING ? name : `${name} ${entries} 条`];
  });
const madeLine = (job: ExtractJob, nameOf: NameOf) => {
  const got = made(job, nameOf);
  return got.length ? `已拆出${spaced(got.join('、'))}` : '没有可拆出的内容';
};
/** 一共拆出了多少；什么都没有是空的 */
const total = (job: ExtractJob) => {
  const sum = (of: (one: ExtractJob['made'][number]) => number) => job.made.reduce((all, one) => all + of(one), 0);
  return gotText(sum((one) => one.says ?? 0), sum((one) => (one.says === null ? one.entries : 0)));
};

/** 整队停住时该去设置的哪一页：话里说了「模型」的去那一页，别的（没选模型、余额）去「AI 功能」 */
export const settingsFor = (why: string) => (why.includes('「模型」') ? '模型' : 'AI 功能');
/** 开不了始的原因要不要去设置里改：收藏本身没内容那种，去了也没用 */
export const needsSettings = (why: string) => /模型|密钥|余额|设置/.test(why);

/** 进度窗口最多列几件：没拆成的全列，做完的多出来的不占地方 */
const SHOWN = 20;

export interface Listing {
  shown: ExtractJob[];
  /** 没单独列出来、还没轮到的：等着拆的几件，拆完等着归入知识树的几件 */
  queued: number;
  settling: number;
}

/**
 * 照用户关心的先后列：正在做的、停住的，没拆成的，刚做完的；没轮到的收成一行。
 * 拆和归各排各的队：哪条队没有在做的（刚开始、模型忙、整队停住），它排头那一件单独列，为什么没动写在它上面，也能停。
 */
export function listing(jobs: readonly ExtractJob[]): Listing {
  const going = jobs.filter((job) => isRunning(job) && !isWaiting(job));
  const [queued, settling] = [jobs.filter((job) => job.state === 'queued'), jobs.filter((job) => job.state === 'settling' && isWaiting(job))];
  const heads = [
    ...(going.some((job) => job.state !== 'settling') ? [] : queued.slice(0, 1)),
    ...(going.some((job) => job.state === 'settling') ? [] : settling.slice(0, 1)),
  ];
  const first = [...going, ...heads, ...jobs.filter((job) => job.state === 'failed')];
  const over = jobs.filter((job) => job.state === 'done' || job.state === 'canceled');
  const left = (waiting: ExtractJob[]) => waiting.filter((job) => !heads.includes(job)).length;
  return { shown: [...first, ...over.slice(0, Math.max(0, SHOWN - first.length))], queued: left(queued), settling: left(settling) };
}

/** 没轮到的那几件收成的一行；都轮到了是空的 */
export function restText({ queued, settling }: Pick<Listing, 'queued' | 'settling'>): string {
  const said = [queued && `${queued} 条在排队`, settling && `${settling} 条等待归入知识树`].filter(Boolean);
  return said.length ? `还有 ${said.join('，')}` : '';
}

export interface Summary {
  /** 在拆、等着拆的几件，拆完在归、等着归的几件（停住的不算） */
  splitting: number;
  settling: number;
  /** 整队停住的那一件：停的是拆还是归、为什么，都看它 */
  paused: ExtractJob | null;
  /** 没拆成、没归入知识树，用户还没看过的 */
  failed: readonly ExtractJob[];
  unplaced: readonly ExtractJob[];
}

export function summary(jobs: readonly ExtractJob[], seen: ReadonlySet<string>): Summary {
  const running = jobs.filter((job) => isRunning(job) && !isStuck(job));
  const settling = running.filter((job) => job.state === 'settling').length;
  const fresh = jobs.filter((job) => !seen.has(job.id));
  return {
    splitting: running.length - settling,
    settling,
    paused: jobs.find(isStuck) ?? null,
    failed: fresh.filter((job) => job.state === 'failed'),
    unplaced: fresh.filter(isUnplaced),
  };
}

/** 几点接着做：今天的只写几点，别的日子前面带上是哪天（没归成的隔一天再来） */
function when(at: string): string {
  const [then, now] = [new Date(at), new Date()];
  const clock = then.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', hour12: false });
  return then.toDateString() === now.toDateString() ? clock : `${dateText(then, now)} ${clock}`;
}

/** 进度窗口里这一件现在在干什么 */
export function stateLine(job: ExtractJob, nameOf: NameOf): string {
  if (job.state === 'failed') return `拆解失败：${job.why ?? '原因未知'}`;
  if (job.state === 'canceled') return job.why ? `已停止：${job.why}` : '已停止';
  if (job.state === 'done') return madeLine(job, nameOf);
  if (isStuck(job)) return `已暂停：${job.why}`;
  if (job.waits) return job.until ? `${job.waits}（${when(job.until)}）` : job.waits;
  if (job.state === 'queued') return job.ahead ? `排队中，前面 ${job.ahead} 条` : '排队中';
  if (job.state === 'reading') return '正在识别图片中的文字';
  if (job.state === 'settling') return '正在归入知识树';
  return job.doing ? `正在拆解：${nameOf(job.doing)}` : '正在拆解';
}

/** 下面一行一样：长进哪个主题、几句待归类（这两种点得过去），别的只是说一声。error 是等用户来点重试的，侧栏为它红着 */
export type ResultLine =
  | { kind: 'topic'; id: string; name: string; did: string }
  | { kind: 'waiting'; count: number }
  | { kind: 'note'; text: string; error?: true };

export function resultLines(job: ExtractJob, nameOf: NameOf): ResultLine[] {
  // 做完了的，上面那一句已经说了拆出几条；拆完在归的，先说拆出几条，再说归到哪了
  const split = job.state === 'done' ? [] : job.state === 'settling' ? [madeLine(job, nameOf)] : made(job, nameOf);
  const notes = [
    ...job.nothing.map(({ direction, why }) => `${nameOf(direction) === SAYING ? `没有可拆出的${SAYING}` : `${nameOf(direction)}没有可拆出的内容`}：${why}`),
    // 整件没拆成、原因和上面那一行一样的，不再一个方向说一遍
    ...job.missed.filter((one) => !(job.state === 'failed' && one.why === job.why)).map((one) => `${nameOf(one.direction)}拆解失败：${one.why}`),
    ...(job.unseen ? [`${job.unseen} 张图片不在这台电脑上，图中文字未识别`] : []),
    ...(job.unheard ? [`${job.unheard} 段视频没有文字稿，其中的内容未读取`] : []),
  ];
  const note = (text: string): ResultLine => ({ kind: 'note', text });
  return [
    ...split.map(note),
    ...job.grew.map((one) => ({ kind: 'topic' as const, id: one.topic.id, name: one.topic.name, did: one.did })),
    ...(job.waiting ? [{ kind: 'waiting' as const, count: job.waiting }] : []),
    ...(job.unplaced ? [{ ...note(unplacedLine(job.unplaced)), ...(isUnplaced(job) ? { error: true as const } : {}) }] : []),
    ...notes.map(note),
  ];
}

const unplacedLine = ({ entries, why, until }: NonNullable<ExtractJob['unplaced']>) =>
  `有 ${entries} 条未能归入知识树：${why}${until ? `（${when(until)} 自动重试）` : ''}`;

export interface Announcement {
  text: string;
  /** 长进了哪个主题（只长进一个时）：点「查看」去那一页；别的去进度窗口 */
  topic: string | null;
  /** 有没做成的 */
  failed: boolean;
}

/** 一件做完、没拆成了，右下角说的那一句 */
export function announcement(job: ExtractJob): Announcement {
  // 提示条只有一行：名字长的截短，后面做得怎样才露得出来
  const name = itemName([{ lead: job.title }]);
  if (job.state === 'failed') return { text: `${name}拆解失败`, topic: null, failed: true };
  if (job.unplaced) return { text: `${name}有 ${job.unplaced.entries} 条未能归入知识树`, topic: null, failed: true };
  const [first] = job.grew;
  if (first && job.grew.length === 1) return { text: `已补充到「${first.topic.name}」`, topic: first.topic.id, failed: false };
  if (first) return { text: `已补充到 ${job.grew.length} 个主题`, topic: null, failed: false };
  return { text: total(job) ? `${name}已拆出 ${total(job)}` : `${name}没有可拆出的内容`, topic: null, failed: false };
}

/** 一批（一次存了几条）全做完了说的那一句；全是自己停下的不说 */
export function batchSaid(jobs: readonly ExtractJob[]): Announcement | null {
  const done = jobs.filter((job) => job.state === 'done');
  const failed = jobs.filter((job) => job.state === 'failed').length;
  if (!done.length && !failed) return null;
  const topics = new Set(done.flatMap((job) => job.grew.map((one) => one.topic.id)));
  const unplaced = done.filter((job) => job.unplaced).length;
  const said = [
    done.length && `已拆解 ${done.length} 条`, topics.size && `补充到 ${topics.size} 个主题`, unplaced && `${unplaced} 条未能归入知识树`,
    failed && `${failed} 条拆解失败`,
  ];
  const only = !failed && !unplaced && topics.size === 1 ? [...topics][0]! : null;
  return { text: said.filter(Boolean).join('，'), topic: only, failed: failed + unplaced > 0 };
}

/** 上回看到的状态（号 → 状态）和这回的比，哪几件刚做完、刚失败。头一回看到的不算（开窗口时不把旧的说一遍） */
export function justFinished(before: ReadonlyMap<string, ExtractJob['state']>, jobs: readonly ExtractJob[]): ExtractJob[] {
  return jobs.filter((job) => (job.state === 'done' || job.state === 'failed') && RUNNING.has(before.get(job.id) ?? job.state));
}
