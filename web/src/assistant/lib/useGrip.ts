// 按住框的左边、展开时最上面那一条：拖开了是挪框（停在哪记在 moved.ts），没拖开是点进框里。拉到最高的只能横着挪。
import { useRef } from 'react';
import { keepMoved, moved, movedTo, type Moved } from './moved';
import { settled, type Place, type PlaceInput } from './place';
import { keepSized, sized } from './sized';

/** 拖开这么多才算拖，不然是点 */
const DRAG = 4;

export interface GripOptions {
  /** 现在停在哪 */
  at: Place;
  place: Omit<PlaceInput, 'moved'>;
  onDrag(on: boolean): void;
  onTap(): void;
}

export function useGrip({ at, place, onDrag, onTap }: GripOptions) {
  const held = useRef<{ x: number; y: number; middle: number; bottom: number; to: Moved | null } | null>(null);
  return {
    // 光标留在框里
    onMouseDown: (event: React.MouseEvent) => event.preventDefault(),
    onPointerDown(event: React.PointerEvent) {
      // 那一条上的按钮照旧是按钮
      if (event.button || (event.target as Element).closest('button')) return;
      event.currentTarget.setPointerCapture(event.pointerId);
      held.current = { x: event.clientX, y: event.clientY, middle: at.left + at.width / 2, bottom: at.bottom, to: null };
    },
    onPointerMove(event: React.PointerEvent) {
      const hold = held.current;
      if (!hold) return;
      const x = event.clientX - hold.x, y = event.clientY - hold.y;
      if (!hold.to && Math.hypot(x, y) < DRAG) return;
      if (!hold.to) {
        onDrag(true);
        // 拉过两边的记着自己停在哪：挪开了，以后跟着收着的那一条
        if (sized.get().at) keepSized({ ...sized.get(), at: null });
      }
      hold.to = movedTo(hold.middle + x, hold.bottom - (place.talk && place.sized.full ? 0 : y), place.window.width);
      moved.set(hold.to);
    },
    onPointerUp() {
      const to = held.current?.to;
      held.current = null;
      onDrag(false);
      if (to) keepMoved(settled(to, place));
      else onTap();
    },
    onPointerCancel() {
      held.current = null;
      onDrag(false);
      keepMoved(moved.get());
    },
  };
}
