// 设置「备份」里「从备份还原」那一行在各个阶段怎么说（第 1 段第 30 张工单，RestoreGroup 用）：标题、小字、进度、按钮。
// 只算字，不碰页面，好单独测。还原分几步：拿回列表和设置 → 后台重开一下 → 从新到旧下收藏里的文件 → 逐个核对 → 好了。
import { RESTORING, type Restore } from '../../bridge';
import type { MarkState } from '../../parts';
import { versionText } from './scheduleText';

export type RestoreTone = 'warn' | 'error' | 'success';

export interface RestoreLine {
  label: string;
  desc: string;
  tone?: RestoreTone;
  /** 左边的状态标记（待定第 35 张）；进度圈到几看 progress */
  mark: MarkState;
  /** 进度到几（0～100）；没有是 null */
  progress: number | null;
  /** 那一行的按钮：开始（点了弹还原的窗口）、暂停、接着下；没有按钮是 null */
  action: 'start' | 'pause' | 'resume' | null;
}

export const isRestoring = (restore: Restore) => RESTORING.includes(restore.phase);

const count = (value: number) => value.toLocaleString('en-US');

export function restoreLine(restore: Restore, now: Date): RestoreLine {
  const { phase, paused, message } = restore;
  // going：在做时的标记（知道几成是进度圈，不知道是呼吸的点）；停着、后台说了要留意的话是黄点
  const running = (desc: string, going: MarkState): Pick<RestoreLine, 'desc' | 'tone' | 'action' | 'mark'> =>
    paused
      ? { desc: '已暂停。点「继续下载」继续', action: 'resume', mark: 'attention' }
      : message ? { desc: message, tone: 'warn', action: 'pause', mark: 'attention' } : { desc, action: 'pause', mark: going };
  switch (phase) {
    case 'idle':
      // 不能还原时后台回的原因（资料库里已有几条）不照搬，统一写这一句短的（设置页微调小样定的）；按钮点不了
      return restore.blocked
        ? { label: '从备份还原', desc: '仅适用于空资料库，如更换 Mac 时', mark: 'idle', progress: null, action: 'start' }
        : { label: '更换 Mac 后还原', desc: '从以前的备份还原收藏和设置', mark: 'idle', progress: null, action: 'start' };
    case 'database':
      return { label: '正在还原列表和设置', desc: '还原后 himind 后台将重新启动，需要几秒钟', mark: 'progress', progress: (restore.fraction ?? 0) * 100, action: null };
    case 'restart':
      return { label: 'himind 后台正在重新启动', desc: '需要几秒钟，完成后此页面自动刷新', mark: 'busy', progress: null, action: null };
    case 'files':
      return {
        label: `正在下载收藏中的文件：${count(restore.done)} / ${count(restore.total)} 条`,
        progress: restore.total ? (restore.done / restore.total) * 100 : 0,
        ...running('下载完成前也可正常使用；打开尚未下载的收藏时将优先下载', 'progress'),
      };
    case 'verify':
      return { label: '正在逐一核对', progress: null, ...running('检查每个文件是否存在、大小是否正确', 'busy') };
    case 'done': {
      const from = restore.snapshotTime ? `使用 ${versionText(restore.snapshotTime, now)} 的备份：` : '';
      return restore.mismatched
        ? { label: `还原完成，${count(restore.mismatched)} 个文件不一致`, desc: message ?? '', tone: 'warn', mark: 'attention', progress: null, action: null }
        : { label: '还原完成', desc: `${from}${count(restore.total)} 条收藏已全部下载并逐一核对`, tone: 'success', mark: 'done', progress: null, action: null };
    }
    case 'failed':
      return { label: '还原失败', desc: message ?? '原因未知', tone: 'error', mark: 'failed', progress: null, action: 'start' };
  }
}
