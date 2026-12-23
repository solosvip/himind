// 停在顶上的播放区：一打开铺满这一栏（高按比例，竖屏最高到看得见的高度减去给标题、作者留的一截），往下滚时停在工具栏下面跟着缩，
// 下面的字从它底下滚过（usePinnedPlayer 算多大，pinnedStage.css 管停住那一层的样子）。
// 视频详情（第 1 段第 33 张工单）和小红书视频笔记的详情（小红书这条线第 06 张，2026-12-16 用户在小样里选「和抖音、视频文件一样」）共用。
import { useRef, type CSSProperties, type ReactNode } from 'react';
import { usePinnedPlayer } from './usePinnedPlayer';
import './pinnedStage.css';

export interface PinnedStageProps {
  /** 播放区的比例（宽 / 高） */
  ratio: number;
  /** 视频真在放的（不是只露封面）：底换成深灰，和推文的视频一样 */
  live?: boolean;
  /** 播放区里面：播放器、封面，或放不出来时的替换图 */
  children: ReactNode;
}

export function PinnedStage({ ratio, live = false, children }: PinnedStageProps) {
  const stage = useRef<HTMLDivElement>(null);
  const pad = useRef<HTMLDivElement>(null);
  usePinnedPlayer(stage, pad, ratio);
  return (
    <>
      {/* data-pinned：工具栏认得它，作者那一行钻到它底下就写上作者（Pane.tsx） */}
      <div ref={stage} className="vd-stage" data-pinned="">
        <div className="vd-player" style={{ '--r': ratio.toFixed(4) } as CSSProperties} data-live={live ? '' : undefined}>
          {children}
        </div>
      </div>
      <div ref={pad} className="vd-pad" />
    </>
  );
}
