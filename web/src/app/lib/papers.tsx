// 助手那几页里正看着的是哪一样：一份报告、改过的一批，或者每日检查那张单子。都是专门的一页，右边那一栏照旧开收藏：说到的那几条当成一张列表给它（usePaperSide.tsx）。
// 是哪一样、名字、画哪一页、工具栏右边那一组、右边自己有没有一栏，都在这里分。
import type { ReactNode } from 'react';
import { toggleAsk } from '../../assistant';
import type { WindowShell } from '../../bridge';
import {
  checkFeed, CheckPane, CheckTools, EditList, EditPage, editFeed, EditTools, useEdits, type CheckFeed, type EditFeed, type EditPageProps,
} from '../../edits';
import { editOf, inAssistant, inBin, inCheck, inEdits, reportOf, type Page } from '../../nav';
import { pickFeatureModel } from '../../settings';
import { ReportBin, ReportList, ReportPage, ReportTools, reportFeed, useReports, type ReportFeed, type ReportPageProps } from '../../report';

export type Paper = { kind: 'report'; feed: ReportFeed } | { kind: 'edit'; feed: EditFeed } | { kind: 'check'; feed: CheckFeed };

export function paperAt(shell: WindowShell, page: Page): Paper | null {
  const report = reportOf(page), edit = editOf(page);
  if (inCheck(page)) return { kind: 'check', feed: checkFeed(shell) };
  if (report !== null) return { kind: 'report', feed: reportFeed(shell, report) };
  return edit === null ? null : { kind: 'edit', feed: editFeed(shell, edit) };
}

/** 列在一起的那几页（写过的报告、改动、报告的废纸篓）各有几份，和一份报告、一批改动叫什么；在助手那几页才去要 */
export function usePapers(shell: WindowShell, page: Page, open: Paper | null) {
  const on = inAssistant(page), { reports, trashed } = useReports(shell, on), { batches, total } = useEdits(shell, on);
  return {
    count: open ? undefined : inEdits(page) ? total : (inBin(page) ? trashed : reports).length,
    report: (id: number) => reports.find((one) => one.id === id)?.title,
    // 早先的一批不在名单里（平时只要最近的）：正看着的照它自己写
    edit: (id: number) => (open?.kind === 'edit' && open.feed.id === id && open.feed.batch()?.title) || batches.find((one) => one.id === id)?.title,
    /** 点名改的一批、每日检查，和收藏的列表一样宽 */
    lane: (paper: Paper | null) => {
      if (paper?.kind !== 'edit') return paper?.kind === 'check';
      const kind = (paper.feed.batch() ?? batches.find((one) => one.id === paper.feed.id))?.kind;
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

/** 都列在一起的那几页 */
export function PaperList({ shell, page }: { shell: WindowShell; page: Page }) {
  if (inBin(page)) return <ReportBin shell={shell} />;
  return inEdits(page) ? <EditList shell={shell} onAsk={toggleAsk} /> : <ReportList shell={shell} onAsk={toggleAsk} />;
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
