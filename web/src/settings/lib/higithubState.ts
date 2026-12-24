// 设置里从 HiGitHub 导入那一组写什么（GitHub这条线第 06 张，HiGitHubGroup 用）：导到哪了、说明书还剩几个、选了文件以后弹窗里那几行数。
// 只算字，不碰页面，好单独测。说明书停着等的（GitHub 限制了访问频率、连不上）写几点接着，不红。
import type { HiGitHubImport, HiGitHubLook } from '../../bridge';
import type { Fact, MarkState } from '../../parts';
import { countText, nextTimeText } from '../../shared';

export interface HiGitHubLine {
  label: string;
  desc: string;
  tone?: 'error';
  mark: MarkState;
  /** 进度到几（0～100） */
  progress?: number;
}

const count = (value: number) => countText(value, ' ');

/** 添了几个，已有的、读不懂的各几个（没有的不说） */
function tally({ added, had, unreadable }: HiGitHubImport): string {
  const parts = [`已添加 ${count(added)} 个`];
  if (had) parts.push(`${count(had)} 个已在 himind 中`);
  if (unreadable) parts.push(`${count(unreadable)} 个无法读取，已跳过`);
  return parts.join('，');
}

export function importedLine(state: HiGitHubImport): HiGitHubLine {
  switch (state.phase) {
    case 'idle':
      return { label: '导入 HiGitHub 中的项目', desc: '先在 HiGitHub 的「备份与导出」中下载完整导出，再选择下载的文件', mark: 'idle' };
    case 'running':
      return {
        label: `正在导入：${count(state.done)} / ${count(state.total)} 个项目`, desc: `${tally(state)}；导入期间可正常使用`,
        mark: 'progress', progress: state.total ? (state.done / state.total) * 100 : 0,
      };
    case 'done':
      return { label: '导入完成', desc: `${tally(state)}。再次导入时仅添加新增的项目`, mark: 'done' };
    case 'failed':
      return { label: '导入中断', desc: `${state.message ?? '原因未知'}。重新选择同一文件将从中断处继续`, tone: 'error', mark: 'failed' };
  }
}

/** 说明书那一行：还剩几个、为什么停着；都下完了是 null */
export function readmesLine(state: HiGitHubImport, now: Date): Omit<HiGitHubLine, 'tone' | 'progress'> | null {
  if (!state.left) return null;
  const rest = `还剩 ${count(state.left)} 个`;
  if (state.paused) return { label: `说明书下载已暂停，${rest}`, desc: '暂停期间点开的项目仍会下载说明书', mark: 'attention' };
  if (state.held) {
    const back = state.until ? `${nextTimeText(state.until, now)} ` : '稍后';
    return { label: `说明书等待下载，${rest}`, desc: `${state.held}，${back}自动继续`, mark: 'attention' };
  }
  return { label: `正在下载说明书，${rest}`, desc: '逐个从 GitHub 下载，点开的项目优先', mark: 'busy' };
}

/** 弹窗里最多列几个要新建的分类 */
const MAX_FRESH = 4;

export interface LookFacts {
  rows: Fact[];
  /** 要新建的分类 */
  list: Fact[];
  more: string;
}

/** 选了文件以后动手前说清楚的几行：几个新的、几个已有、分类怎么对、介绍和封面带没带 */
export function lookFacts(look: HiGitHubLook, archived: boolean): LookFacts {
  const sum = (what: 'total' | 'had' | 'intros' | 'covers') => look.active[what] + (archived ? look.archived[what] : 0);
  const [total, had] = [sum('total'), sum('had')];
  const rows: Fact[] = [['新增', `${count(total - had)} 个项目`]];
  if (had) rows.push(['已有', `${count(had)} 个，仅补充缺少的内容`]);
  rows.push(['中文介绍', `${count(sum('intros'))} 个`], ['封面', `${count(sum('covers'))} 张`]);
  if (look.unreadable) rows.push(['无法读取', `${count(look.unreadable)} 个，将跳过`]);
  rows.push(['分类', [look.matched && `${look.matched} 个已有`, look.fresh.length && `${look.fresh.length} 个新建`].filter(Boolean).join('，') || '无']);
  const rest = look.fresh.length - MAX_FRESH;
  return { rows, list: look.fresh.slice(0, MAX_FRESH).map((name): Fact => [name, '新建']), more: rest > 0 ? `另有 ${rest} 个` : '' };
}
