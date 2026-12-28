// 废纸篓里大字和墙之间的那一句，后面跟着「清空」（先确认）。空了不画。
import { Button } from '../../parts';
import './binLine.css';

export function BinLine({ onEmpty }: { onEmpty(): void }) {
  return (
    <div className="prompt-bin">
      <span>废纸篓不会自动清空，其中的内容可随时放回。</span>
      <Button size="sm" onClick={onEmpty}>
        清空
      </Button>
    </div>
  );
}
