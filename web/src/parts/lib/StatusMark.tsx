// 状态标记（DESIGN.md「零件」，待定第 35 张：设置里不放方块图标，有状态的行左边放它）：
// 做完是绿勾，在做是强调色的进度圈（知道做到几成时）或呼吸的小点（不知道时），停着、要留意是黄点，失败是红点，还没开始是灰点。
// 行里的字已经写了是什么状态：标记只给眼睛看，读屏不念；进度圈例外，它就是这一行的进度条，读屏念得出几成。
import { Icon } from '../../icons';
import './statusMark.css';

export type MarkState = 'done' | 'progress' | 'busy' | 'attention' | 'failed' | 'idle';

/** value：进度圈到几（0～100），state 是 progress 时才看；label：进度圈读屏念的名字（「补下载的进度」） */
export function StatusMark({ state, value = 0, label }: { state: MarkState; value?: number; label?: string }) {
  if (state === 'progress') {
    const pct = Math.max(0, Math.min(100, value));
    return (
      <span className="status-mark" data-state={state} role="progressbar" aria-label={label} aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(pct)}>
        <svg className="status-ring" viewBox="0 0 36 36" aria-hidden="true">
          <circle className="status-ring-track" cx="18" cy="18" r="15" pathLength={100} />
          <circle className="status-ring-done" cx="18" cy="18" r="15" pathLength={100} strokeDasharray={`${pct} 100`} />
        </svg>
      </span>
    );
  }
  return (
    <span className="status-mark" data-state={state} aria-hidden="true">
      {state === 'done' ? <Icon name="checkCircle" size="lg" /> : <i className="status-mark-dot" />}
    </span>
  );
}
