// 看着一份报告时右边那一栏：没点开哪条，列着凭哪几条写的；点了正文里的小数字、点了一条，换成那条收藏的详情，标黄那句话。
// 同一条收藏被引了几句的，详情工具栏上写「2 / 5」，上一处、下一处接着看。
import { useMemo } from 'react';
import type { ReportSource, WindowShell } from '../../bridge';
import { markSource } from '../../library';
import { navOpen } from '../../nav';
import { SourceList, useReport, useSpot, type ReportFeed } from '../../report';
import { isStep, type ListKey } from './listKeys';
import { openRef } from './openRef';
import { Pane } from './Pane';

export interface ReportSideInput {
  shell: WindowShell;
  feed: ReportFeed | null;
  /** 开着哪条 */
  detail: number | null;
  /** 右边放得下一栏 */
  beside: boolean;
  motion: { swap(dir: number): void };
  reach(page: string, id: number): void;
}

export function useReportSide({ shell, feed, detail, beside, motion, reach }: ReportSideInput) {
  const open = (source: ReportSource, quote?: string, dir = 0) => {
    if (!source.item) return openRef(shell, reach, { ...source, source: null }, quote);
    const { id } = source.item;
    feed?.hold(id, source.item);
    markSource(id, quote);
    if (detail !== null && detail !== id) motion.swap(dir);
    navOpen(id);
  };
  const seat = useSpot(feed, detail, ({ source, quote }) => open(source, quote));
  /** 按键：↑↓、空格照旧滚正文；右边开着一条的，J K 换着看它被引的几处，别的键（标星、放进分类……）对它做 */
  const key = (which: ListKey, rest: (which: ListKey) => unknown) => {
    if (seat && (which === 'next' || which === 'prev')) return seat.step(which);
    return detail !== null && !isStep(which) && which !== 'toggle' && which !== 'open' && rest(which);
  };
  return { open, seat, key, rest: feed && beside && <Sources feed={feed} onOpen={open} /> };
}

function Sources({ feed, onOpen }: { feed: ReportFeed; onOpen(source: ReportSource): void }) {
  const { report } = useReport(feed), now = useMemo(() => new Date(), [report]);
  if (!report?.sources.length) return null;
  return (
    <Pane className="detail-body" title="来源" count={report.sources.length}>
      <div className="detail-col"><SourceList {...{ report, now, onOpen }} /></div>
    </Pane>
  );
}
