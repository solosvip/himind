// 图片墙的大小（图片页第 01 张）：工具栏上一颗胶囊——小图标、滑块、大图标。拖着滑块墙跟着变，点两头的图标一档一档走，到头那颗变灰。
// 键盘 ⌘+ ⌘- ⌘0、触控板双指开合改的是同一份（photoZoom.ts）。墙不在页面上、只有一种排法时不出现；窄了先收起滑块，再窄整颗不出现（photoSize.css）。
import { CapButton, Capsule, Slider } from '../../parts';
import { usePhotoZoom, zoomBy, zoomTo } from './photoZoom';
import './photoSize.css';

export function PhotoSizeControl() {
  const { steps } = usePhotoZoom();
  if (!steps || steps.count < 2) return null;
  const { at, count } = steps;
  return (
    <Capsule label="图片大小" className="photo-size">
      <CapButton icon="image" iconSize="sm" label="调小" shortcut="⌘-" disabled={at === 0} onClick={() => zoomBy(-1)} />
      <Slider label="图片大小" valueText={`第 ${at + 1} 档，共 ${count} 档`} min={0} max={count - 1} value={at} onInput={zoomTo} onCommit={zoomTo} />
      <CapButton icon="image" label="调大" shortcut="⌘+" disabled={at === count - 1} onClick={() => zoomBy(1)} />
    </Capsule>
  );
}
