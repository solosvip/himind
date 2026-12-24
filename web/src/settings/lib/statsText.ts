// 设置「统计」（统计页第 01 张）页上要的几样，从后台回的统计算出来：数字怎么写、来源照什么顺序列、最近 30 天每根柱子是哪天、
// 作者那根细条占多长、媒体表每行写什么（第 02 张）、AI 处理那几行的小字（第 03 张）、知识库问 AI 花了多少（知识库第 08 张）。只算不画，画在 StatsTab.tsx、StatsParts.tsx。
import {
  STORAGE_MEDIA, type LibraryStats, type Periods, type StatsAI, type StatsKnowledge, type StatsMedia, type Storage, type StorageMedia,
} from '../../bridge';
import type { IconName } from '../../icons';
import { SOURCES } from '../../sources';
import { countText, dateText } from '../../shared';

/** 数字写全、千位加逗号（统计页要准数，不写「1.2万」） */
export const numberText = (value: number) => value.toLocaleString('en-US');

export interface SourceLine {
  id: string;
  name: string;
  icon?: IconName;
  saved: Periods;
}

/** 来源照侧栏的顺序列；来源名单里没有的（以后的版本收的、这一版不认识的）排在最后，照编号写 */
export function sourceLines(stats: LibraryStats): SourceLine[] {
  const order = (id: string) => {
    const at = SOURCES.findIndex((one) => one.id === id);
    return at < 0 ? SOURCES.length : at;
  };
  return [...stats.sources]
    .sort((a, b) => order(a.source) - order(b.source) || a.source.localeCompare(b.source))
    .map(({ source, saved }) => {
      const known = SOURCES.find((one) => one.id === source);
      return known ? { id: source, name: known.name, icon: known.icon, saved } : { id: source, name: source, saved };
    });
}

/** 最近几天每根柱子是哪天：最后一根是今天（写「今天」），往前一天一根 */
export function dayLabels(count: number, now: Date): string[] {
  return Array.from({ length: count }, (_, index) => {
    const back = count - 1 - index;
    return back === 0 ? '今天' : dateText(new Date(now.getFullYear(), now.getMonth(), now.getDate() - back), now);
  });
}

/** 柱子多高（占那一排的百分之几）：最多的那天顶满；一条都没有的天是 0 */
export function barHeights(days: readonly number[]): number[] {
  const most = Math.max(0, ...days);
  return days.map((count) => (most ? (count / most) * 100 : 0));
}

/** 作者那根细条多长：收藏最多的那位顶满，别的照比例 */
export function meterShares(counts: readonly number[]): number[] {
  const most = Math.max(0, ...counts);
  return counts.map((count) => (most ? (count / most) * 100 : 0));
}

/** 表里的一格：几个（数），多大（字节），还没读到、读不到（null，写「—」） */
export type Cell = number | { bytes: number } | null;

/** 媒体表的几行，照这个顺序、这样叫（图片含文章插图、视频封面） */
const MEDIA_NAMES: Record<StorageMedia, string> = { image: '图片', clip: '动图', video: '视频', avatar: '头像' };

export interface MediaLine {
  id: StorageMedia;
  name: string;
  /** 已储存、占用空间、未下载、无法访问 */
  cells: [Cell, Cell, Cell, Cell];
}

/** 媒体表：几个照统计（stats.media），多大照已用空间（storage.media）；哪样没读到、升级前数的没分开数，那几格写「—」 */
export function mediaLines(media: StatsMedia | null, sizes: Storage['media'] | null): MediaLine[] {
  return STORAGE_MEDIA.map((id) => {
    const counts = media?.kinds.find((one) => one.name === id);
    const size = sizes?.find((one) => one.name === id);
    return {
      id,
      name: MEDIA_NAMES[id],
      cells: [counts?.stored ?? null, size ? { bytes: size.bytes } : null, counts?.remote ?? null, counts?.failed ?? null],
    };
  });
}

/** 最近 30 天那一行右边写的：一共几条、平均每天几条（四舍五入到整数）；收了、平均下来不到半条的写「不到 1 条」，不写 0 */
export function recentText(days: readonly number[]): string {
  const total = days.reduce((sum, one) => sum + one, 0), average = total / Math.max(1, days.length);
  return `${numberText(total)} 条，日均${average > 0 && average < 0.5 ? '不到 1' : ` ${numberText(Math.round(average))}`} 条`;
}

/** 视频文字合起来多长：「38 小时 20 分钟」「20 分钟」「3 小时」，照分钟四舍五入；不到半分钟写「不到 1 分钟」 */
export function durationText(seconds: number): string {
  const minutes = Math.round(seconds / 60);
  if (minutes < 1) return '不到 1 分钟';
  const [hours, rest] = [Math.floor(minutes / 60), minutes % 60];
  if (!hours) return `${rest} 分钟`;
  return rest ? `${numberText(hours)} 小时 ${rest} 分钟` : `${numberText(hours)} 小时`;
}

/** 「视频转写」下面的小字：总时长、几个等待转写、几个转写失败，是 0 的那样不写；一样都没有是 null（只写一行） */
export function transcribeNote(ai: StatsAI): string | null {
  const parts = [
    ai.transcribed > 0 ? `总时长 ${durationText(ai.seconds)}` : null,
    ai.waiting > 0 ? `${numberText(ai.waiting)} 个等待转写` : null,
    ai.failed > 0 ? `${numberText(ai.failed)} 个转写失败` : null,
  ].filter((part) => part !== null);
  return parts.length ? parts.join('，') : null;
}

/** 「语义搜索索引」下面的小字：一共几条（建好的加还差的），还差几条；都建好了写「都已建立索引」 */
export function indexNote({ indexed, remaining }: { indexed: number; remaining: number }): string {
  const all = numberText(indexed + remaining);
  return remaining ? `共 ${all} 条，${numberText(remaining)} 条尚未建立索引` : `共 ${all} 条，都已建立索引`;
}

/** 大约多少字：一万以内写到百位，往上写几万。小字里只要个大概，不写准数 */
export function wordsText(count: number): string {
  if (count < 100) return '不到 100 字';
  const near = count < 10_000 ? Math.round(count / 100) * 100 : count;
  return `约 ${countText(near, ' ')}${near < 10_000 ? ' ' : ''}字`;
}

/** 「向 AI 提问」下面的小字 */
export function askedNote({ recentAsks, sent, got }: StatsKnowledge): string {
  return `最近 30 天 ${numberText(recentAsks)} 次。共发送${wordsText(sent)}，收到${wordsText(got)}`;
}

/** 几美元，写到美分 */
export function costText(dollars: number): string {
  if (dollars > 0 && dollars < 0.01) return '不到 $0.01';
  return dollars.toLocaleString('en-US', { style: 'currency', currency: 'USD' });
}
