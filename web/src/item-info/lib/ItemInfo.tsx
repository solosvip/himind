// 正文下面属于这一条内容的两行：「图片文字」（图片识别，picture-text 模块）和「视频文字」（视频转文字待定第 29 张）；没有图、没有视频的不画那一行。
// 一个视频一颗胶囊，点开的卡片在这一行下面展开（transcript 模块的 VideoTexts，由详情交进来）。分类、为什么收、复制路径在最底下那一条里（InfoBar.tsx）。
// 离上面多远由放它的地方定（这里不带外边距）。
import type { ReactNode } from 'react';
import './itemInfo.css';

const Row = ({ row, name, children }: { row: string; name: string; children: ReactNode }) => (
  <div className="item-info-row" data-row={row}>
    <span className="item-info-k">{name}</span>
    <div className="item-info-v">{children}</div>
  </div>
);

export function ItemInfo({ videoText, pictureText }: { videoText?: ReactNode; pictureText?: ReactNode }) {
  if (!videoText && !pictureText) return null;
  return (
    <section className="item-info" aria-label="图片和视频里的文字">
      {pictureText && <Row row="picture-text" name="图片文字">{pictureText}</Row>}
      {videoText && <Row row="video-text" name="视频文字">{videoText}</Row>}
    </section>
  );
}
