// 设置「外观」里「公众号列表」一组（2026-12-05 用户要的：放不放封面二选一，有人喜欢紧凑、有人喜欢大图）：
// 和「窗口背景」里纸那一行一样：左边名字和一句说明，右边两个小样图，点了列表马上换；一组单选，←→ 换、Tab 进出这一组。
// 记在哪见 item-list 的 articleLook.ts。
import { useRef, type KeyboardEvent } from 'react';
import { setWechatLook, useWechatLook, type ArticleLook } from '../../item-list';
import { Group, Row } from './Group';
import './wechatLook.css';

const LOOKS: { id: ArticleLook; name: string }[] = [
  { id: 'rows', name: '列表' },
  { id: 'cards', name: '大图' },
];

export function WechatLookGroup() {
  const look = useWechatLook();
  const picks = useRef<(HTMLButtonElement | null)[]>([]);
  const at = LOOKS.findIndex((one) => one.id === look);
  const step = (event: KeyboardEvent, by: number) => {
    event.preventDefault();
    const next = (at + by + LOOKS.length) % LOOKS.length;
    setWechatLook(LOOKS[next]!.id);
    picks.current[next]?.focus();
  };
  return (
    <Group title="公众号列表" note="列表：标题和摘要，不放封面。大图：封面占满一栏，放在标题和摘要下面。" data-group="公众号列表">
      <Row label="样式" desc="不放封面，或封面占满一栏" data-row="样式">
        <div className="set-papers" role="radiogroup" aria-label="公众号列表的样式">
          {LOOKS.map((one, i) => {
            const on = one.id === look;
            return (
              <button
                key={one.id}
                ref={(el) => void (picks.current[i] = el)}
                type="button"
                className="set-paper set-look part-focus"
                role="radio"
                aria-checked={on}
                tabIndex={on ? 0 : -1}
                data-look={one.id}
                onClick={() => setWechatLook(one.id)}
                onKeyDown={(event) => {
                  if (event.key === 'ArrowRight' || event.key === 'ArrowDown') step(event, 1);
                  if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') step(event, -1);
                }}
              >
                <i>{one.id === 'rows' ? <RowsSketch /> : <CardsSketch />}</i>
                {one.name}
              </button>
            );
          })}
        </div>
      </Row>
    </Group>
  );
}

/** 不放封面：三条，每条头像、标题、一句摘要 */
function RowsSketch() {
  return (
    <svg viewBox="0 0 64 44" aria-hidden="true">
      {[0, 1, 2].map((n) => (
        <g key={n} transform={`translate(0 ${n * 13})`}>
          <circle className="sk-avatar" cx="10" cy="9" r="3" />
          <rect className="sk-title" x="17" y="6" width="34" height="3" rx="1.5" />
          <rect className="sk-text" x="17" y="11" width="26" height="2.5" rx="1.25" />
        </g>
      ))}
    </svg>
  );
}

/** 大图：同一条，封面占满一栏放在字下面 */
function CardsSketch() {
  return (
    <svg viewBox="0 0 64 44" aria-hidden="true">
      <circle className="sk-avatar" cx="10" cy="9" r="3" />
      <rect className="sk-title" x="17" y="6" width="34" height="3" rx="1.5" />
      <rect className="sk-text" x="17" y="11" width="26" height="2.5" rx="1.25" />
      <rect className="sk-cover" x="17" y="17" width="40" height="21" rx="3" />
    </svg>
  );
}
