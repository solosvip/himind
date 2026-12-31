// 看着一份报告时工具栏右边：复制全文、更多（撤销上一次修改、重命名、在访达中显示、移到废纸篓）。正在写的还没定稿，都不出。
import type { WindowShell } from '../../bridge';
import { assistantPage, navReplace } from '../../nav';
import { CapButton, Capsule, openMenu, showToast } from '../../parts';
import { reportText } from './readReport';
import type { ReportFeed } from './reportFeed';
import { reportMenu } from './reportMenu';
import { reportsData } from './reportsData';
import { changingAt } from './swap';
import { useReport } from './useReport';

export function ReportTools({ shell, feed }: { shell: WindowShell; feed: ReportFeed }) {
  const { report } = useReport(feed);
  if (!report || report.state === 'writing') return null;
  const copy = () => {
    shell.copyText(reportText(report, new Date()));
    showToast('已复制报告全文', { icon: 'copy' });
  };
  const data = reportsData(shell), { id } = report, still = changingAt(report) < 0;
  const remove = async () => void ((await data.remove(report)) && navReplace(assistantPage()));
  const more = (at: HTMLElement) =>
    openMenu(at, [
      ...(report.edits > 0 && still ? [{ label: '撤销上一次修改', icon: 'undo', onSelect: () => void data.undo(id) } as const] : []),
      ...reportMenu(report, data, { at, align: 'end', remove: () => void remove() }),
    ], { align: 'end' });
  return (
    <Capsule>
      <CapButton icon="copy" label="复制全文" onClick={copy} />
      <CapButton icon="more" label="更多" aria-haspopup="menu" onClick={(event) => more(event.currentTarget)} />
    </Capsule>
  );
}
