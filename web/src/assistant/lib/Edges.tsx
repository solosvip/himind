// 展开说过的话时，框的上边、左右两边、两个上角能按住拉（算多大在 pull.ts，记在 sized.ts）。双击那一边回到平常那么大，上边是在平常和最高之间换。
// 键盘也能用：Tab 停到上边、右边，方向键每次一档，↩ 和双击一样。
import { useRef } from 'react';
import type { Place, PlaceInput } from './place';
import { pulled, restored, type Edge } from './pull';
import { keepSized, sized, type Sized } from './sized';

/** 手抖一下不算拉 */
const SHAKE = 3;
const EDGES: readonly { edge: Edge; label?: string }[] = [
  { edge: 'left' }, { edge: 'right', label: '聊天的宽度' }, { edge: 'top', label: '聊天的高度' }, { edge: 'top-left' }, { edge: 'top-right' },
];
/** 上边 ↑ 是变高，右边 → 是变宽；按一下等于手挪了这么多 */
const KEYS: Record<string, { edge: Edge; x: number; y: number }> = {
  ArrowUp: { edge: 'top', x: 0, y: -1 }, ArrowDown: { edge: 'top', x: 0, y: 1 },
  ArrowLeft: { edge: 'right', x: -1, y: 0 }, ArrowRight: { edge: 'right', x: 1, y: 0 },
};

export interface EdgesProps {
  at: Place;
  place: PlaceInput;
  /** 键盘按一下挪多少 */
  step: number;
  /** 在拉哪一边；没在拉是 null */
  pulling: Edge | null;
  onPull(edge: Edge | null): void;
}

export function Edges({ at, place, step, pulling, onPull }: EdgesProps) {
  const held = useRef<{ edge: Edge; x: number; y: number; from: Place; was: Sized; on: boolean } | null>(null);
  const end = () => {
    if (held.current?.on) keepSized(sized.get());
    held.current = null;
    onPull(null);
  };
  // 在拉的时候只留按住的那一边：它铺满整扇窗口（talk.css），别的几边不露自己的箭头
  return EDGES.filter((one) => !pulling || one.edge === pulling).map(({ edge, label }) => (
    <div
      key={edge}
      className="askbar-edge"
      data-edge={edge}
      data-held={pulling === edge || undefined}
      {...(label ? { role: 'separator', tabIndex: 0, 'aria-label': label, 'aria-orientation': edge === 'top' ? 'horizontal' : 'vertical',
        'aria-valuenow': edge === 'top' ? at.height : at.width } : { 'aria-hidden': true })}
      // 光标留在框里
      onMouseDown={(event) => event.preventDefault()}
      onPointerDown={(event) => {
        if (event.button) return;
        event.currentTarget.setPointerCapture(event.pointerId);
        held.current = { edge, x: event.clientX, y: event.clientY, from: at, was: place.sized, on: false };
      }}
      onPointerMove={(event) => {
        const hold = held.current;
        if (!hold) return;
        const by = { x: event.clientX - hold.x, y: event.clientY - hold.y };
        if (!hold.on && Math.hypot(by.x, by.y) < SHAKE) return;
        if (!hold.on) onPull(edge);
        hold.on = true;
        sized.set(pulled(edge, hold.from, by, { ...place, sized: hold.was }));
      }}
      onPointerUp={end}
      onPointerCancel={end}
      onDoubleClick={() => keepSized(restored(edge, sized.get()))}
      onKeyDown={(event) => {
        if (event.metaKey || event.altKey || event.ctrlKey) return;
        const key = KEYS[event.key];
        if (event.key === 'Enter') keepSized(restored(edge, sized.get()));
        else if (key?.edge === edge) keepSized(pulled(edge, at, { x: key.x * step, y: key.y * step }, place));
        else return;
        event.preventDefault();
      }}
    />
  ));
}
