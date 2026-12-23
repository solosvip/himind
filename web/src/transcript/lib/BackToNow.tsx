// 「回到正在说的」（文字稿跟着滚，useFollowNow）：自己滚过、正在说的那一句不在眼前时，贴着详情这一栏的底边浮在文字稿正中，
// 一颗白胶囊（和工具栏上的一样），箭头朝那一句在的方向；点了滚回去、接着跟。
import { Capsule, CapButton } from '../../parts';

export function BackToNow({ toward, onBack }: { toward: 'up' | 'down'; onBack(): void }) {
  return (
    <div className="vt-back" data-toward={toward}>
      <Capsule>
        <CapButton icon={toward} onClick={onBack}>
          回到正在说的
        </CapButton>
      </Capsule>
    </div>
  );
}
