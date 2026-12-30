// 助手那一页侧栏的下半截：写过的报告一共几份，下面是最近的几份，点一份打开它；正在写的前面有颗小点。右键能删。
import { useEffect, useRef, type MouseEvent } from 'react';
import type { ReportSummary, WindowShell } from '../../bridge';
import { assistantPage, navGo, navReplace, reportOf, reportPage, type Page } from '../../nav';
import { NavRow, openMenu, StatusDot } from '../../parts';
import { useReports } from '../../report';
import { reveal } from './reveal';

/** 列最近几份；正看着的那份更早，也列着 */
const RECENT = 12;

export function ReportScope({ shell, page }: { shell: WindowShell; page: Page }) {
  const { reports, data } = useReports(shell), here = reportOf(page), scope = useRef<HTMLDivElement>(null);
  const rows = reports.filter((one, at) => at < RECENT || one.id === here);
  useEffect(() => {
    const row = scope.current?.querySelector<HTMLElement>('[aria-current]');
    if (row) reveal(row);
  }, [here]);
  const menu = (event: MouseEvent, one: ReportSummary) => {
    event.preventDefault();
    const remove = async () => void ((await data.remove(one)) && one.id === here && navReplace(assistantPage()));
    openMenu({ x: event.clientX, y: event.clientY }, [{ label: '删除报告', icon: 'trash', danger: true, onSelect: () => void remove() }]);
  };
  return (
    <div className="sb-scope" ref={scope}>
      <NavRow icon="doc" label="写过的报告" count={reports.length} data-scope="" selected={here === null} onClick={() => navGo(assistantPage(), { root: true })} />
      {rows.map((one) => (
        <NavRow key={one.id} lead={one.state === 'writing' ? <StatusDot state="running" label="正在撰写" /> : null} label={one.title}
          data-content="" data-report-row={one.id} selected={one.id === here}
          onClick={() => navGo(reportPage(one.id), { root: true })} onContextMenu={(event) => menu(event, one)} />
      ))}
    </div>
  );
}
