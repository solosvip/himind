// 视频正中的播放标记：深色半透明的圆，里面一个白三角（和 X 的一样，只是看的）。
import { Icon } from '../../icons';

export function PlayMark() {
  return (
    <span className="tw-play" aria-hidden>
      <Icon name="play" size="lg" />
    </span>
  );
}
