// 正文下面属于这一条内容的一行「视频文字」（视频转文字待定第 29 张）：推文、公众号原版里有视频的才有，没有就什么都不画。
// 一个视频一颗胶囊，点开的卡片在这一行下面展开（transcript 模块的 VideoTexts，由详情交进来）。分类、为什么收、复制路径在最底下那一条里（InfoBar.tsx）。
// 离上面多远由放它的地方定（这里不带外边距）。
import type { ReactNode } from 'react';
import './itemInfo.css';

export function ItemInfo({ videoText }: { videoText?: ReactNode }) {
  if (!videoText) return null;
  return (
    <section className="item-info" aria-label="视频文字">
      <div className="item-info-row" data-row="video-text">
        <span className="item-info-k">视频文字</span>
        <div className="item-info-v">{videoText}</div>
      </div>
    </section>
  );
}
