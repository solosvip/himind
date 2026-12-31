// 助手那几页里正看着的是哪一样：一份报告、改过的一批，或者每日检查那张单子。都是专门的一页，右边那一栏照旧开收藏：说到的那几条当成一张列表给它（usePaperSide.tsx）。
// 是哪一样、名字、画哪一页、工具栏右边那一组、右边自己有没有一栏，都在这里分。
import type { ReactNode } from 'react';
import { toggleAsk } from '../../assistant';
import type { WindowShell } from '../../bridge';
import {
  checkFeed, CheckPane, CheckTools, EditPage, editFeed, EditTools, useEdits, type CheckFeed, type EditFeed, type EditPageProps,
} from '../../edits';
import { editOf, inCheck, reportOf, type Page } from '../../nav';
import { pickFeatureModel } from '../../settings';
import { ReportPage, ReportTools, reportFeed, useReports, type ReportFeed, type ReportPageProps } from '../../report';

export type Paper = { kind: 'report'; feed: ReportFeed } | { kind: 'edit'; feed: EditFeed } | { kind: 'check'; feed: CheckFeed };

export function paperAt(shell: WindowShell, page: Page): Paper | null {
  const report = reportOf(page), edit = editOf(page);
  if (inCheck(page)) return { kind: 'check', feed: checkFeed(shell) };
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
    /** 点名改的一批、每日检查，和收藏的列表一样宽 */
    lane: (paper: Paper | null) => {
      if (paper?.kind !== 'edit') return paper?.kind === 'check';
      const kind = (paper.feed.batch() ?? edits.find((one) => one.id === paper.feed.id))?.kind;
      return kind !== undefined && kind !== 'sort';
    },
  };
}

/** 右边自己有一栏：报告的来源、归过类的一批每类几条；还没要到的先留着地方 */
export function hasSide(paper: Paper | null, lane: boolean): boolean {
  if (!paper || paper.kind === 'check') return false;
  const known = paper.kind === 'report' ? paper.feed.report() : paper.feed.batch();
  return !lane && (known !== null || paper.feed.snapshot().status === 'loading');
}

export interface PaperPageProps extends Omit<EditPageProps, 'feed' | 'onOpen' | 'onSpot' | 'onModel'>, Pick<ReportPageProps, 'beside'> {
  shell: WindowShell;
  openTab(tab: string): void;
  paper: Paper;
  side: { open: ReportPageProps['onOpen']; show: EditPageProps['onOpen']; goTo: EditPageProps['onSpot'] };
}

export function PaperPage({ shell, openTab, paper, side, beside, opened, ...rest }: PaperPageProps) {
  const onModel = (at: HTMLElement) => void pickFeatureModel({ shell, feature: 'dailyCheck', at, openTab, title: '选择每日检查使用的模型' });
  if (paper.kind === 'report') return <ReportPage key={paper.feed.id} feed={paper.feed} {...{ beside, opened }} onOpen={side.open} onAsk={toggleAsk} />;
  if (paper.kind === 'check') return <CheckPane key="check" feed={paper.feed} {...{ opened, onModel, ...rest }} onOpen={side.show} onSpot={side.goTo} />;
  return <EditPage key={paper.feed.id} feed={paper.feed} {...{ opened, onModel, ...rest }} onOpen={side.show} onSpot={side.goTo} />;
}

export function paperTools(shell: WindowShell, paper: Paper): ReactNode {
  if (paper.kind === 'report') return <ReportTools {...{ shell }} feed={paper.feed} />;
  if (paper.kind === 'check') return <CheckTools feed={paper.feed} />;
  return paper.feed.batch()?.kind === 'sort' && <EditTools feed={paper.feed} />;
}
