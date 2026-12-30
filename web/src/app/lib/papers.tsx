// 助手那几页里正看着的是哪一样：一份报告，或者改过的一批。两样都是专门的一页，右边那一栏照旧开收藏：说到的那几条当成一张列表给它（usePaperSide.tsx）。
// 是哪一样、名字、画哪一页、工具栏右边那一组、右边自己有没有一栏，都在这里分。
import type { ReactNode } from 'react';
import { toggleAsk } from '../../assistant';
import type { WindowShell } from '../../bridge';
import { EditPage, editFeed, EditTools, useEdits, type EditFeed, type EditPageProps } from '../../edits';
import { editOf, reportOf, type Page } from '../../nav';
import { ReportPage, ReportTools, reportFeed, useReports, type ReportFeed, type ReportPageProps } from '../../report';

export type Paper = { kind: 'report'; feed: ReportFeed } | { kind: 'edit'; feed: EditFeed };

export function paperAt(shell: WindowShell, page: Page): Paper | null {
  const report = reportOf(page), edit = editOf(page);
  if (report !== null) return { kind: 'report', feed: reportFeed(shell, report) };
  return edit === null ? null : { kind: 'edit', feed: editFeed(shell, edit) };
}

/** 写过几份报告，和一份报告、一批改动叫什么；on：在助手那几页才去要 */
export function usePapers(shell: WindowShell, on: boolean) {
  const { reports } = useReports(shell, on), edits = useEdits(shell, on);
  return {
    count: reports.length,
    report: (id: number) => reports.find((one) => one.id === id)?.title,
    edit: (id: number) => edits.find((one) => one.id === id)?.title,
    /** 点名改的一批，和收藏的列表一个排法 */
    lane: (paper: Paper | null) => paper?.kind === 'edit' && (paper.feed.batch() ?? edits.find((one) => one.id === paper.feed.id))?.kind === 'change',
  };
}

/** 右边自己有一栏：报告的来源、归过类的一批每类几条；还没要到的先留着地方 */
export function hasSide(paper: Paper | null, lane: boolean): boolean {
  if (!paper) return false;
  const known = paper.kind === 'report' ? paper.feed.report() : paper.feed.batch();
  return !lane && (known !== null || paper.feed.snapshot().status === 'loading');
}

export interface PaperPageProps extends Omit<EditPageProps, 'feed' | 'onOpen' | 'onSpot'>, Pick<ReportPageProps, 'beside'> {
  paper: Paper;
  side: { open: ReportPageProps['onOpen']; show: EditPageProps['onOpen']; goTo: EditPageProps['onSpot'] };
}

export function PaperPage({ paper, side, beside, opened, ...rest }: PaperPageProps) {
  if (paper.kind === 'report') return <ReportPage key={paper.feed.id} feed={paper.feed} {...{ beside, opened }} onOpen={side.open} onAsk={toggleAsk} />;
  return <EditPage key={paper.feed.id} feed={paper.feed} {...{ opened, ...rest }} onOpen={side.show} onSpot={side.goTo} />;
}

export function paperTools(shell: WindowShell, paper: Paper): ReactNode {
  if (paper.kind === 'report') return <ReportTools {...{ shell }} feed={paper.feed} />;
  return paper.feed.batch()?.kind === 'sort' && <EditTools feed={paper.feed} />;
}
