// 进度条（DESIGN.md「零件」，新原型 样式-设置.css 的 set-bar）：浅灰的槽、强调色的一截，变的时候滑过去。
// size：sm 是放在一行右边的（下载模型，progress-w 宽），lg 是一块里的大条（本地处理已处理多少，铺满）。
// moving：正在做、下一截什么时候到说不准的（翻译）：槽里有一道光慢慢走，停在 0% 时也看得出在动。
import './progress.css';

export function Progress({ value, size = 'sm', moving = false, label }: { value: number; size?: 'sm' | 'lg'; moving?: boolean; label: string }) {
  const pct = Math.max(0, Math.min(100, value));
  return (
    <span
      className="progress"
      data-size={size}
      data-moving={moving || undefined}
      role="progressbar"
      aria-label={label}
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={Math.round(pct)}
    >
      <i style={{ width: `${pct}%` }} />
    </span>
  );
}
