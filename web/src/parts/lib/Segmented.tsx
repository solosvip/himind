// 分段切换（DESIGN.md「零件」④）：几个里选一个。
// 玻璃上（surface="glass"，默认）是白胶囊，选中的那一格垫一块灰色小胶囊，换选中时小胶囊滑过去；
// 白块里面（surface="block"）是灰底胶囊，选中的那一格是白的。
// 键盘和单选一组一样（segmentedKeys.ts）：Tab 进来停在选中的那一格，←→（↑↓）换选中，Home、End 到头尾。眼下用不上（disabled）时整组字变灰、点不了；
// 只有某一格用不上（option.disabled，搜索面板的「图片」「视频」还没做时）就只那一格变灰，键盘换选中时跳过它。
// 格子后面可以带一个浅灰数字（option.count，列表右上角的「未读 3」，待定第 39 张）：画在 data-count 上，格子的字还是那几个字。
import { useLayoutEffect, useRef, useState, type CSSProperties, type KeyboardEvent, type RefObject } from 'react';
import { cx } from './cx';
import { keyStep, tabStop, type SegmentedOption } from './segmentedKeys';
import './focus.css';
import './segmented.css';

export type { SegmentedOption } from './segmentedKeys';

export function Segmented<V extends string>({
  options,
  value,
  onChange,
  label,
  surface = 'glass',
  disabled = false,
  className,
}: {
  options: readonly SegmentedOption<V>[];
  value: V;
  onChange: (value: V) => void;
  /** 这一组是选什么的（读屏软件念） */
  label: string;
  surface?: 'glass' | 'block';
  disabled?: boolean;
  className?: string;
}) {
  const group = useRef<HTMLDivElement>(null);
  const buttons = useRef<(HTMLButtonElement | null)[]>([]);
  const index = options.findIndex((option) => option.value === value);
  const lens = useLens(group, buttons, surface === 'glass' ? index : -1);

  const stop = tabStop(options, value);

  const key = (event: KeyboardEvent<HTMLButtonElement>) => {
    const to = keyStep(options, value, event.key);
    if (to === undefined) return;
    event.preventDefault();
    const next = options[to]!;
    if (next.value !== value) onChange(next.value);
    buttons.current[to]?.focus();
  };

  return (
    <div ref={group} className={cx('segmented', className)} data-surface={surface} role="radiogroup" aria-label={label} aria-disabled={disabled || undefined}>
      {lens && <span className="segmented-lens" style={lens} aria-hidden="true" />}
      {options.map((option, i) => (
        <button
          key={option.value}
          ref={(button) => {
            buttons.current[i] = button;
          }}
          type="button"
          role="radio"
          aria-checked={i === index}
          disabled={disabled || option.disabled}
          data-count={option.count || undefined}
          tabIndex={i === stop ? 0 : -1}
          className="segmented-option part-focus"
          onClick={() => option.value !== value && onChange(option.value)}
          onKeyDown={key}
        >
          {option.label}
        </button>
      ))}
    </div>
  );
}

/** 灰色小胶囊该在哪、多宽：量选中那一格；胶囊组变宽变窄（字体晚到、文字换了）时重新量 */
function useLens(group: RefObject<HTMLDivElement | null>, buttons: RefObject<(HTMLButtonElement | null)[]>, index: number) {
  const [lens, setLens] = useState<CSSProperties | null>(null);
  useLayoutEffect(() => {
    const box = group.current;
    if (index < 0 || !box) {
      setLens(null);
      return;
    }
    const measure = () => {
      const button = buttons.current[index];
      if (button) setLens({ '--lens-x': `${button.offsetLeft}px`, '--lens-w': `${button.offsetWidth}px` } as CSSProperties);
    };
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(box);
    return () => observer.disconnect();
  }, [group, buttons, index]);
  return lens;
}
