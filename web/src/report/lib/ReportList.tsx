// 写过的报告，新的在前：题目、开头那段答、哪天写的用了几条。右键能在访达里看、能删。一份都没有时说清怎么让助手写。
import type { ReportSummary, WindowShell } from '../../bridge';
import { Failed } from '../../library';
import { navGo, reportPage } from '../../nav';
import { Button, EmptyState, StatusDot, useContextMenu, openMenu } from '../../parts';
import { dateText } from '../../shared';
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
  const { status, message, reports, data } = useReports(shell), now = new Date();
  const menu = useContextMenu((at, _, target) => {
    const one = reports.find((had) => String(had.id) === target.closest<HTMLElement>('[data-report]')?.dataset.report);
    if (one) openMenu(at, reportMenu(one, data, () => void data.remove(one)));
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
    <ul className="rp-list-page" {...menu}>
      {reports.map((one) => <li key={one.id}><Row {...{ one, now }} /></li>)}
    </ul>
  );
}

function Row({ one, now }: { one: ReportSummary; now: Date }) {
  const facts = [dateText(one.beganAt, now), one.used > 0 && `用了 ${one.used} 条`, one.state === 'stopped' && '写到一半停下了', one.state === 'failed' && '未写完'];
  return (
    <button type="button" className="rp-row part-focus" data-report={one.id} onClick={() => navGo(reportPage(one.id))}>
      <b>{one.title}</b>
      {one.lead && <span>{one.lead}</span>}
      <small>{one.state === 'writing' ? <><StatusDot state="running" />正在撰写</> : facts.filter(Boolean).join(' · ')}</small>
    </button>
  );
}
