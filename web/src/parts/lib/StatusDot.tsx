// 状态小点（DESIGN.md「零件」）：在做的事一律是这颗呼吸的点，不转圈、不画骨架屏；失败是红点；排着队是灰点；做完就不画它。
import { cx } from './cx';
import './statusDot.css';

export type DotState = 'waiting' | 'running' | 'failed';

/** label：单独放着、要让读屏软件念出来时写（「处理中」）；放在按钮里、旁边已经有字的不写 */
export function StatusDot({ state, label, className }: { state: DotState; label?: string; className?: string }) {
  return (
    <span
      className={cx('status-dot', className)}
      data-state={state}
      role={label ? 'img' : undefined}
      aria-label={label}
      aria-hidden={label ? undefined : true}
    />
  );
}
