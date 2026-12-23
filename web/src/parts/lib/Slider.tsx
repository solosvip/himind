// 滑块（DESIGN.md「零件」）：一条细轨道、一颗白圆钮，走过的一段是强调色（照新原型 样式-设置.css 的 set-range）。
// 拖的时候每一帧都跟着手（onInput，拿来改旁边的数字）；松手、用键盘挪一格才算定下来（onCommit，拿来存）。
// 用的是浏览器自带的滑块：←→↑↓ 一格、Page Up/Down、Home/End 都能用，读屏软件念 valueText。两头的小字写这一头是什么意思。
import { useEffect, useRef, type CSSProperties } from 'react';
import { cx } from './cx';
import './slider.css';

export function Slider({
  value,
  min,
  max,
  label,
  valueText,
  startLabel,
  endLabel,
  onInput,
  onCommit,
  disabled,
  className,
}: {
  value: number;
  min: number;
  max: number;
  /** 管的是什么（读屏软件念） */
  label: string;
  /** 读屏软件念的现在是多少（「80，约为原图的 15%」）；不写念数字 */
  valueText?: string;
  startLabel?: string;
  endLabel?: string;
  onInput(value: number): void;
  onCommit(value: number): void;
  disabled?: boolean;
  className?: string;
}) {
  const input = useRef<HTMLInputElement>(null);
  const commit = useRef(onCommit);
  commit.current = onCommit;
  // React 的 onChange 其实是每一帧的 input；定下来要听原生的 change（松手、键盘挪一格各一次）
  useEffect(() => {
    const el = input.current;
    if (!el) return;
    const done = () => commit.current(Number(el.value));
    el.addEventListener('change', done);
    return () => el.removeEventListener('change', done);
  }, []);
  const fill = max > min ? ((value - min) / (max - min)) * 100 : 0;
  return (
    <div className={cx('slider', className)} data-disabled={disabled || undefined}>
      <input
        ref={input}
        type="range"
        className="slider-input"
        min={min}
        max={max}
        step={1}
        value={value}
        disabled={disabled}
        aria-label={label}
        aria-valuetext={valueText}
        style={{ '--fill': `${fill}%` } as CSSProperties}
        onChange={(event) => onInput(Number(event.target.value))}
      />
      {(startLabel || endLabel) && (
        <div className="slider-ends" aria-hidden="true">
          <span>{startLabel}</span>
          <span>{endLabel}</span>
        </div>
      )}
    </div>
  );
}
