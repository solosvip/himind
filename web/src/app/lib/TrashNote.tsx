// 废纸篓列表最上面一行（照新原型 行为.js 的 trashNote）：淡淡的说明，右边一个「清空」（先确认，和访达一样）。废纸篓空着时不画（列表画「废纸篓为空」）。
import { Button } from '../../parts';
import './trashNote.css';

export function TrashNote({ onEmpty }: { onEmpty(): void }) {
  return (
    <div className="trash-note">
      <span>废纸篓不会自动清空，其中的内容可随时放回。</span>
      <Button size="sm" data-act="empty-trash" onClick={onEmpty}>
        清空
      </Button>
    </div>
  );
}
