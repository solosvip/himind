// 「下载媒体」那一组里补下载怎么说（媒体下载第 02 张，BackfillRow、backfillPrompts 用）：那一行的标题、小字、进度、按钮，两个弹窗的字。
// 只算字，不碰页面，好单独测。速度规矩照后台 app/Sources/Agent/Library/BackfillPace.swift（2026-11-21 用户定）：同一网站每个隔 1～3 秒，每 1000 个歇 500～800 秒。
import type { Backfill, BackfillPlan, LocalMedia } from '../../bridge';
import type { Fact, MarkState } from '../../parts';
import { sizeText } from '../../shared';

/** 设置里写明为什么慢（规格用户故事 30）：500～800 秒写成分钟 */
export const SPEED_RULE = '同一网站每个间隔 1～3 秒，每 1000 个暂停 8～13 分钟，以免被网站限制';

const count = (value: number) => value.toLocaleString('en-US');

/** 「3,230 张图片、30 个视频」：是 0 的那样不说 */
export function missingText({ images, videos }: Pick<BackfillPlan, 'images' | 'videos'>): string {
  const parts = [];
  if (images) parts.push(`${count(images)} 张图片`);
  if (videos) parts.push(`${count(videos)} 个视频`);
  return parts.join('、');
}

export const isEmptyPlan = (plan: Pick<BackfillPlan, 'images' | 'videos'>) => plan.images === 0 && plan.videos === 0;

/** 「约 25 分钟」「约 3 小时」「约 2 天」：本来就是个大概，不写到分秒 */
export function durationText(seconds: number): string {
  if (seconds < 60) return '不到 1 分钟';
  if (seconds < 3600) return `约 ${Math.round(seconds / 60)} 分钟`;
  if (seconds < 48 * 3600) return `约 ${Math.round(seconds / 3600)} 小时`;
  return `约 ${Math.round(seconds / 86400)} 天`;
}

export interface BackfillLine {
  label: string;
  desc: string;
  tone?: 'success';
  /** 左边的状态标记（待定第 35 张）：下完绿勾，在下、在等都是进度圈，暂停黄点，还没开始灰点 */
  mark: MarkState;
  /** 进度到几（0～100）；没有是 null */
  progress: number | null;
  /** 那一行的按钮：立即下载、暂停、继续；没有按钮是 null */
  action: 'start' | 'pause' | 'resume' | null;
}

/** 按钮上的字 */
export const ACTION_LABEL = { start: '立即下载', pause: '暂停', resume: '继续' } as const;

/** 那一行怎么说。downloading：总开关开着、有勾着能下的来源；关着又没在补时不显示这一行（null） */
export function backfillLine(state: Backfill, downloading: boolean, now: Date): BackfillLine | null {
  if (state.phase === 'idle') {
    if (!downloading) return null;
    if (isEmptyPlan(state.missing)) return { label: '图片和视频', desc: '已全部下载', tone: 'success', mark: 'done', progress: null, action: null };
    return {
      label: `${missingText(state.missing)}未下载`,
      desc: `约 ${sizeText(state.missing.bytes)}，慢速下载预计需${durationText(state.missing.seconds)}`,
      mark: 'idle',
      progress: null,
      action: 'start',
    };
  }
  const tally = `${count(state.done)} / ${count(state.total)}`;
  const progress = state.total ? (state.done / state.total) * 100 : 0;
  switch (state.phase) {
    case 'running':
      return { label: `正在下载 · ${tally}`, desc: `预计还需${durationText(state.seconds)}；${SPEED_RULE}`, mark: 'progress', progress, action: 'pause' };
    case 'resting': {
      const left = state.restUntil ? Math.max(0, (state.restUntil.getTime() - now.getTime()) / 1000) : 0;
      return {
        label: `正在下载 · ${tally}`,
        desc: `${durationText(left)}后继续，预计还需${durationText(state.seconds)}（每下载 1000 个，或网络连接中断时，会暂停一段时间）`,
        mark: 'progress', progress, action: 'pause',
      };
    }
    case 'paused':
      return { label: `已暂停 · ${tally}`, desc: `还需${durationText(state.seconds)}，继续后将从暂停处下载`, mark: 'attention', progress, action: 'resume' };
  }
}

/** 打开下载、勾上一样时问补不补（names：「X」「X、小红书」；what：「图片」「视频」「图片和视频」） */
export function planQuestion(plan: BackfillPlan, names: string, what: string): { title: string; facts: Fact[]; detail: string } {
  const facts: Fact[] = [];
  if (plan.images) facts.push(['图片', `${count(plan.images)} 张`]);
  if (plan.videos) facts.push(['视频', `${count(plan.videos)} 个`]);
  facts.push(['大小', `约 ${sizeText(plan.bytes)}`], ['预计用时', durationText(plan.seconds)]);
  return {
    title: `下载 ${names} 以前未保存的${what}？`,
    facts,
    // 为什么慢只说一句后果，隔几秒、歇多久不写（「十五、界面文字」：内部机制不写）
    detail: '为避免被网站限制，下载会分批慢速进行；也可以稍后在设置中开始。',
  };
}

/** 关掉下载、去掉一样时问已经下好的删不删（规格用户故事 36～38：默认保留，写明后果）；数的是自动下好的，单独下载的另算（singlesCheck） */
export function removeQuestion(local: LocalMedia, names: string, what: string): { title: string; facts: Fact[]; detail: string; confirmLabel: string } {
  return {
    title: `删除 ${names} 已下载的${what}？`,
    facts: [['文件', `${count(local.files)} 个`], ['可释放', sizeText(local.bytes)]],
    detail: '删除后改为从原网站加载，原网站已删除的内容将无法显示；备份中的旧版本仍会保留一段时间。',
    confirmLabel: `删除并释放 ${sizeText(local.bytes)}`,
  };
}

/** 这几样里有单独下载的：按钮上面那个勾（默认不勾、留着），勾上后按钮上的字连它们算上（下载与导出第 05 张）；没有的不出勾 */
export function singlesCheck({ bytes, singles }: LocalMedia): { label: string; confirmLabel: string } | null {
  if (!singles?.files) return null;
  return { label: `同时删除单独下载的 ${count(singles.files)} 个（${sizeText(singles.bytes)}）`, confirmLabel: `删除并释放 ${sizeText(bytes + singles.bytes)}` };
}
