// 看着一份报告时工具栏右边：复制全文、更多（删除）。正在写的还没定稿，都不出。
import type { WindowShell } from '../../bridge';
import { assistantPage, navReplace } from '../../nav';
import { CapButton, Capsule, openMenu, showToast } from '../../parts';
import { reportText } from './readReport';
import type { ReportFeed } from './reportFeed';
import { reportsData } from './reportsData';
import { useReport } from './useReport';

export function ReportTools({ shell, feed }: { shell: WindowShell; feed: ReportFeed }) {
  const { report } = useReport(feed);
  if (!report || report.state === 'writing') return null;
  const copy = () => {
    shell.copyText(reportText(report, new Date()));
    showToast('已复制报告全文', { icon: 'copy' });
  };
  const remove = async () => void ((await reportsData(shell).remove(report)) && navReplace(assistantPage()));
  return (
    <Capsule>
      <CapButton icon="copy" label="复制全文" onClick={copy} />
      <CapButton icon="more" label="更多" aria-haspopup="menu"
        onClick={(event) => openMenu(event.currentTarget, [{ label: '删除报告', icon: 'trash', danger: true, onSelect: () => void remove() }], { align: 'end' })} />
    </Capsule>
  );
}
