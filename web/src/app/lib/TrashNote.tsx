// 废纸篓列表最上面一行（照新原型 行为.js 的 trashNote）：淡淡的说明，右边一个「清空」（先确认，和访达一样）。废纸篓空着时不画（列表画「废纸篓为空」）。
import { Button } from '../../parts';
import './trashNote.css';

/** 归档是什么：写在那一页最上面 */
const ARCHIVED = '归档的项目不在首页显示，也不出现在搜索结果中。在 GitHub 上取消星标的项目会自动归档，重新标星后恢复。';

/** 归档那一页最上面的一行（GitHub这条线第 14 张） */
export function ArchiveNote() {
  return (
    <div className="trash-note">
      <span>{ARCHIVED}</span>
    </div>
  );
}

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
