// 看着一份报告、改过的一批时右边那一栏。没点开哪条：报告列着凭哪几条写的，归过类的画每类几条。点了一条，换成那条收藏的详情，
// 从正文里的小数字点过来的标黄那句话。
// 报告里同一条收藏被引了几句的，详情工具栏上写「2 / 5」，上一处、下一处接着看；改动那几页 ↑↓ J K 照页上的先后换着看。
import { useMemo } from 'react';
import type { Category, EditRow, Item, ReportSource, WindowShell } from '../../bridge';
import { ShelfChart, stepIn } from '../../edits';
import { markSource } from '../../library';
import { navOpen } from '../../nav';
import { SourceList, useReport, useSpot, type ReportFeed } from '../../report';
import { isStep, type ListKey } from './listKeys';
import { openRef, openSpot } from './openRef';
import { Pane } from './Pane';
import type { Paper } from './papers';

export interface PaperSideInput {
  shell: WindowShell;
  paper: Paper | null;
  /** 开着哪条 */
  detail: number | null;
  /** 右边放得下一栏 */
  beside: boolean;
  categories: readonly Category[];
  motion: { swap(dir: number): void };
  reach(page: string, id: number): void;
}

export function usePaperSide({ shell, paper, detail, beside, categories, motion, reach }: PaperSideInput) {
  const report = paper?.kind === 'report' ? paper.feed : null, edit = paper && paper.kind !== 'report' ? paper.feed : null;
  const show = (item: Item, dir = 0) => {
    paper?.feed.hold(item.id, item);
    if (detail !== null && detail !== item.id) motion.swap(dir);
    navOpen(item.id);
  };
  const open = (source: ReportSource, quote?: string) => {
    if (!source.item) return openRef(shell, reach, { ...source, source: null }, quote);
    markSource(source.item.id, quote);
    show(source.item);
  };
  const seat = useSpot(report, detail, ({ source, quote }) => open(source, quote));
  const walk = (dir: 'prev' | 'next') => {
    const to = edit && detail !== null && stepIn(edit, categories, detail, dir === 'next' ? 1 : -1);
    if (!to) return;
    show(to, dir === 'next' ? 1 : -1);
    edit.reveal?.(to.id);
  };
  const step = seat?.step ?? (edit ? walk : undefined);
  /** 按键：右边开着一条的，J K 换着看（报告里换它被引的几处，改动里换上一条、下一条），别的键（标星、放进分类……）对它做；没开着的，↑↓、空格照旧滚正文 */
  const key = (which: ListKey, rest: (which: ListKey) => unknown) => {
    if (step && (which === 'next' || which === 'prev')) return step(which);
    if (edit && detail !== null && (which === 'down' || which === 'up')) return walk(which === 'down' ? 'next' : 'prev');
    return detail !== null && !isStep(which) && which !== 'toggle' && which !== 'open' && rest(which);
  };
  const rest = beside && (report ? <Sources feed={report} onOpen={open} /> : edit && (
    <Pane className="detail-body" title="每类几条"><div className="detail-col"><ShelfChart {...{ feed: edit, categories }} /></div></Pane>
  ));
  const goTo = (row: EditRow) => edit && openSpot(shell, reach, edit.id, row);
  return { open, show, goTo, seat: seat?.text ?? null, step, key, rest: rest || null };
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
