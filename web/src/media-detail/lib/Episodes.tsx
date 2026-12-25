// 多集的哔哩哔哩视频那一列（哔哩哔哩这条线第 07 张，照 2026-12-24 用户选的小样）：信息行和简介中间，一集一行：
// 第几集（正在放的换成三根跳动的短条）、标题、多长、下没下。没下的字是灰的、右边一个向下的箭头，在下的写到几成、一圈进度，没下成的写「下载失败」。
// 点一集换成那一集；怎么换、怎么下由用它的地方管（useEpisodes）。收着露五行，露哪五行在 episodeRows。
import { useState, type CSSProperties } from 'react';
import type { VideoPart } from '../../bridge';
import { Icon } from '../../icons';
import { StatusMark } from '../../parts';
import { layout, rowTip, sideText, summary } from './episodeRows';
import './episodes.css';

export interface EpisodesProps {
  parts: readonly VideoPart[];
  /** 正在看第几集 */
  page: number | null;
  /** 这一集正在放 */
  playing: boolean;
  onChoose(part: VideoPart): void;
}

export function Episodes({ parts, page, playing, onChoose }: EpisodesProps) {
  const [all, setAll] = useState(false);
  const at = Math.max(0, parts.findIndex((one) => one.page === page));
  const { folds, first, count } = layout(parts.length, at, all);
  const facts = summary(parts);
  return (
    <section className="eps" aria-label="选集" data-all={all || undefined}>
      <div className="eps-head">
        <h2 className="eps-h">共 {parts.length} 集</h2>
        {facts && <span className="eps-facts">{facts}</span>}
        {folds && (
          <button type="button" className="eps-all part-focus" aria-expanded={all} onClick={() => setAll(!all)}>
            {all ? '收起' : '展开全部'}
            <Icon name="chevronD" size="sm" />
          </button>
        )}
      </div>
      <div className="eps-box" style={{ '--count': count, '--first': first } as CSSProperties}>
        <ol className="eps-list">
          {parts.map((one, k) => {
            const current = k === at;
            return (
              <li key={one.page}>
                <button
                  type="button"
                  className="ep part-focus"
                  data-state={one.state}
                  data-playing={(current && playing) || undefined}
                  aria-current={current}
                  // 收着时露不出来的那几行不能按 Tab 走到
                  tabIndex={k >= first && k < first + count ? undefined : -1}
                  data-tip={rowTip(one)}
                  onClick={() => onChoose(one)}
                >
                  <span className="ep-n">
                    <span className="ep-num">{one.page}</span>
                    <span className="ep-bars" aria-hidden="true">
                      <i />
                      <i />
                      <i />
                    </span>
                  </span>
                  <span className="ep-t" data-content="">
                    {one.title}
                  </span>
                  <span className="ep-d">{sideText(one)}</span>
                  <span className="ep-s">
                    <Side part={one} />
                  </span>
                </button>
              </li>
            );
          })}
        </ol>
      </div>
    </section>
  );
}

function Side({ part }: { part: VideoPart }) {
  if (part.state === 'remote') return <Icon name="download" size="sm" />;
  if (part.state === 'failed') return <Icon name="retry" size="sm" />;
  if (part.state !== 'pending') return null;
  return <StatusMark state={part.progress === null ? 'busy' : 'progress'} value={part.progress ?? 0} label={`第 ${part.page} 集的下载进度`} />;
}
