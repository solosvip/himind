// 视频笔记的视频那一块（小红书这条线第 06 张）：照视频详情放在上面、往下滚时停在顶上跟着缩（PinnedStage，2026-12-16 用户在小样里
// 选了「和抖音、视频文件一样」，铺满窗口时也一样），形状照视频自己的比例（竖的最窄 9:16、横的最扁 16:9）。里面那一格是 VideoBox。
import { PinnedStage } from '../../media-detail';
import { VideoBox, type VideoBoxProps } from './VideoBox';

/** 视频那一块的比例（宽 / 高）：竖的最窄 9:16，横的最扁 16:9；不知道多大时当竖屏 */
export const videoRatio = (size: { width: number; height: number } | null | undefined) =>
  size ? Math.max(9 / 16, Math.min(16 / 9, size.width / size.height)) : 9 / 16;

/** ratio：播放区的比例（videoRatio）；cover 是笔记的第一张图 */
export function NoteVideo({ ratio, ...box }: VideoBoxProps & { ratio: number }) {
  return (
    <PinnedStage ratio={ratio} live={Boolean(box.video)}>
      <VideoBox {...box} />
    </PinnedStage>
  );
}
