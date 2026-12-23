// 设置「资料库」里「导入旧推文」那一行在各个阶段怎么说（第 1 段第 35 张工单，ImportGroup 用）：标题、小字、进度、按钮。
// 只算字，不碰页面，好单独测。一个对话导成一条收藏；himind 里本来就有的不动，读不懂的跳过；导的时候图片、头像一律不下（媒体下载第 01 张），头像导完以后慢慢补（第 02 张）。
import type { OldTweetsImport } from '../../bridge';
import type { MarkState } from '../../parts';

export type ImportTone = 'warn' | 'error' | 'success';

export interface ImportLine {
  label: string;
  desc: string;
  tone?: ImportTone;
  /** 左边的状态标记（待定第 35 张）；进度圈到几看 progress */
  mark: MarkState;
  /** 进度到几（0～100）；没有是 null */
  progress: number | null;
  /** 那一行的按钮：选文件开始导、暂停、接着导 */
  action: 'start' | 'pause' | 'resume';
}

const count = (value: number) => value.toLocaleString('en-US');

/** 添了几条，本来就有的、读不懂的各几条（没有的不说） */
function tally({ added, existing, unreadable }: OldTweetsImport, verb: string): string {
  const parts = [`${verb} ${count(added)} 条`];
  if (existing) parts.push(`${count(existing)} 条已在 himind 中，未作改动`);
  if (unreadable) parts.push(`${count(unreadable)} 个对话无法读取，已跳过`);
  return parts.join('，');
}

export function importLine(state: OldTweetsImport): ImportLine {
  switch (state.phase) {
    case 'idle':
      return { label: '从旧的推文保存服务导入', desc: '选择旧服务的数据库文件（通常名为 twitter.db）', mark: 'idle', progress: null, action: 'start' };
    case 'running': {
      const label = `正在导入旧推文：${count(state.done)} / ${count(state.total)} 个对话`;
      const progress = state.total ? (state.done / state.total) * 100 : 0;
      if (state.paused) return { label, desc: '已暂停。点「继续导入」从暂停处继续', mark: 'attention', progress, action: 'resume' };
      return { label, desc: `${tally(state, '已添加')}；导入期间可正常使用`, mark: 'progress', progress, action: 'pause' };
    }
    case 'done':
      return {
        label: '旧推文导入完成', desc: `${tally(state, '已添加')}。旧服务之后保存的内容可再次导入，仅添加新增部分`, tone: state.unreadable ? 'warn' : 'success',
        mark: state.unreadable ? 'attention' : 'done', progress: null, action: 'start',
      };
    case 'failed':
      return { label: '导入中断', desc: `${state.message ?? '原因未知'}。再次导入将从中断处继续`, tone: 'error', mark: 'failed', progress: null, action: 'start' };
  }
}
