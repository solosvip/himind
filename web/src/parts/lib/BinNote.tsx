// 废纸篓最上面那一句，后面跟着「清空」（先确认，由用它的页面问）。收藏、提示词、报告的废纸篓一个说法，怎么排各页自己写。空了不画。
import { Button } from './Button';

export function BinNote({ className, onEmpty }: { className: string; onEmpty(): void }) {
  return (
    <div className={className}>
      <span>废纸篓不会自动清空，其中的内容可随时放回。</span>
      <Button size="sm" data-act="empty-trash" onClick={onEmpty}>清空</Button>
    </div>
  );
}
