// 写过的报告，新的在前：题目、开头那段答、哪天写的用了几条。右键能改名、在访达里看、移到废纸篓。一份都没有时说清怎么让助手写。
import { useRef } from 'react';
import type { ReportSummary, WindowShell } from '../../bridge';
import { Failed } from '../../library';
import { navGo, reportPage } from '../../nav';
import { Button, EmptyState, StatusDot, useContextMenu, useKeptScroll, openMenu } from '../../parts';
import { factsOf } from './facts';
import { reportMenu } from './reportMenu';
import { useReports } from './reportsData';
import '../../styles/reportPage.css';
import './reportList.css';

export interface ReportListProps {
  shell: WindowShell;
  /** 叫开底下的框 */
  onAsk(): void;
}

export function ReportList({ shell, onAsk }: ReportListProps) {
  const { status, message, reports, data } = useReports(shell), now = new Date(), box = useRef<HTMLDivElement>(null);
  useKeptScroll(box, reports.length ? 'reports' : null);
  const menu = useContextMenu((at, _, target) => {
    const row = target.closest<HTMLElement>('[data-report]')!, one = reports.find((had) => String(had.id) === row.dataset.report);
    if (one) openMenu(at, reportMenu(one, data, { at: row, remove: () => void data.remove(one) }));
  }, (target) => target.closest('[data-report]') !== null);
  if (status === 'loading') return null;
  if (status !== 'ready') return <Failed title="无法读取报告" offline={status === 'offline'} message={message ?? ''} again={data.again} />;
  if (!reports.length) {
    return (
      <EmptyState icon="doc" title="还没有报告" note="提出需要综合多条内容才能回答的问题，例如「怎么选录音设备」「大家都怎么学剪辑」，助手会读完相关收藏，写成一份报告保存在这里。">
        <Button variant="primary" onClick={onAsk}>提问</Button>
      </EmptyState>
    );
  }
  return (
    <div className="rp-list-page" ref={box} {...menu}>
      <ul>{reports.map((one) => <li key={one.id}><Row {...{ one, now }} /></li>)}</ul>
    </div>
  );
}

function Row({ one, now }: { one: ReportSummary; now: Date }) {
  return (
    <button type="button" className="rp-row part-focus" data-report={one.id} onClick={() => navGo(reportPage(one.id))}>
      <b>{one.title}</b>
      {one.lead && <span>{one.lead}</span>}
      <small>{one.state === 'writing' ? <><StatusDot state="running" />正在撰写</> : factsOf(one, now)}</small>
    </button>
  );
}
