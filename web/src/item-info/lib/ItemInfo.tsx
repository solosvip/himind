// 正文下面属于这一条内容的几行（一行都没有就什么都不画），一行 40 高、行间一条细线。分类、为什么收、复制路径在最底下那一条里（InfoBar.tsx）。
// 「处理」一行（第 34 张工单）跟着知识库藏着（proc 不给就没有）：AI 整理好了没有（正在整理是呼吸的点；评论区没抓到是红点和「重试」；好了是对勾和存了几张原图）。
// 「视频文字」一行（视频转文字待定第 29 张）：推文里有视频的才有，放在最后——一个视频一颗胶囊，点开的卡片在这一行下面展开（transcript 模块的 VideoTexts，由详情交进来）。
// 离上面多远由放它的地方定（这里不带外边距）。
import type { ReactNode } from 'react';
import { Icon } from '../../icons';
import { Button, StatusDot } from '../../parts';
import './itemInfo.css';

export interface ItemInfoProps {
  /** 处理那一行：AI 整理到哪了（null 是整理好了）、存了几张原图、重新抓取 */
  proc?: { state: 'running' | 'failed' | null; images: number; retry(): void };
}

export function ItemInfo({ proc, videoText }: ItemInfoProps & { videoText?: ReactNode }) {
  if (!proc && !videoText) return null;
  return (
    // 处理到哪了不是收藏的字，从搜索结果点开时不标黄；视频文字稿要标（data-hits，待定第 44 张）
    <section className="item-info" aria-label="处理和视频文字" data-no-hits="">
      {proc && (
        <div className="item-info-row" data-row="proc">
          <span className="item-info-k">处理</span>
          <div className="item-info-v">
            {proc.state === 'running' ? (
              <span className="item-info-ok">
                <StatusDot state="running" />
                AI 正在整理，完成后自动更新
              </span>
            ) : proc.state === 'failed' ? (
              <>
                <span className="item-info-ok">
                  <StatusDot state="failed" />
                  评论区抓取失败
                </span>
                <Button size="sm" icon="retry" data-act="retry" onClick={proc.retry}>
                  重试
                </Button>
              </>
            ) : (
              <>
                <span className="item-info-ok" data-done="">
                  <Icon name="check" size="md" />
                  AI 已整理
                </span>
                {proc.images > 0 && (
                  <span className="item-info-ok" data-done="">
                    <Icon name="check" size="md" />
                    {`已保存 ${proc.images} 张原图`}
                  </span>
                )}
              </>
            )}
          </div>
        </div>
      )}
      {videoText && (
        <div className="item-info-row" data-row="video-text" data-hits="">
          <span className="item-info-k">视频文字</span>
          <div className="item-info-v">{videoText}</div>
        </div>
      )}
    </section>
  );
}
