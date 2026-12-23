// 开关（DESIGN.md「零件」）：Mac 的样子，开着是强调色；按住时白圆点拉长一点。空格、回车都能拨（它就是一颗按钮）。
import { cx } from './cx';
import './focus.css';
import './switch.css';

export function Switch({
  checked,
  onChange,
  label,
  disabled,
  className,
}: {
  checked: boolean;
  onChange: (checked: boolean) => void;
  /** 开关管的是什么（读屏软件念）；旁边写着字的，也写同一句 */
  label: string;
  disabled?: boolean;
  className?: string;
}) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={label}
      disabled={disabled}
      className={cx('switch part-focus', className)}
      onClick={() => onChange(!checked)}
    >
      <span className="switch-knob" />
    </button>
  );
}
