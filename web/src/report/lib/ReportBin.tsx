// 报告的废纸篓：移进来的报告，刚移进来的在前。和收藏、提示词的一样，不会自动清空，能放回，能彻底删除。
import type { WindowShell } from '../../bridge';
import { Failed } from '../../library';
import { BinNote, Button, EmptyState } from '../../parts';
import { factsOf } from './facts';
import { useReports } from './reportsData';
import '../../styles/reportPage.css';
import './reportList.css';

export function ReportBin({ shell }: { shell: WindowShell }) {
  const { status, message, trashed, data } = useReports(shell), now = new Date();
  if (status === 'loading') return null;
  if (status !== 'ready') return <Failed title="无法读取废纸篓" offline={status === 'offline'} message={message ?? ''} again={data.again} />;
  if (!trashed.length) return <EmptyState icon="trash" title="废纸篓为空" note="移到废纸篓的报告保留在此处，不会自动清空，可随时放回。" />;
  return (
    <div className="rp-list-page">
      <BinNote className="rp-bin-note" onEmpty={() => void data.empty()} />
      <ul>
        {trashed.map((one) => (
          <li key={one.id} className="rp-row rp-bin-row" data-binned={one.id}>
            <b>{one.title}</b>
            {one.lead && <span>{one.lead}</span>}
            <small>{factsOf(one, now)}</small>
            <div>
              <Button size="sm" onClick={() => void data.restore(one.id)}>放回</Button>
              <Button size="sm" onClick={() => void data.purge(one)}>彻底删除</Button>
            </div>
          </li>
        ))}
      </ul>
    </div>
  );
}
