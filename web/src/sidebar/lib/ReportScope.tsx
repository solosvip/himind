// 助手那一页侧栏的下半截：最上面是每日检查，后面写着还有几处没点，正在看的前面有颗小点；接着是写过的报告，一共几份、最近的几份，点一份打开它；正在写的前面有颗小点。右键能在访达里看、能删。
// 再下面是助手改过的，最近的几批，后面写着改了几处；正在整理的前面也有颗小点。以前几天每日检查列的、点过改的也在这里，名字后面带哪天。
import { useEffect, useRef, type MouseEvent } from 'react';
import type { EditSummary, ReportSummary, WindowShell } from '../../bridge';
import { useCheck, useEdits } from '../../edits';
import { assistantPage, CHECK, checkPage, editOf, editPage, inCheck, navGo, navReplace, reportOf, reportPage, type Page } from '../../nav';
import { NavRow, openMenu, StatusDot } from '../../parts';
import { reportMenu, useReports } from '../../report';
import { dateText } from '../../shared';
import { reveal } from './reveal';

/** 列最近几份、几批；正看着的更早，也列着 */
const RECENT = 12;
const recent = <T extends { id: number }>(all: readonly T[], here: number | null) => all.filter((one, at) => at < RECENT || one.id === here);

const ICONS = { sort: 'grid', change: 'pencil', check: 'cat-checklist' } as const;
/** 每日检查的几批都叫一个名字：带上哪天 */
const nameOf = ({ kind, title, beganAt }: EditSummary) => (kind === 'check' ? `${CHECK} · ${dateText(beganAt, new Date())}` : title);

export function ReportScope({ shell, page }: { shell: WindowShell; page: Page }) {
  const { reports, data } = useReports(shell), here = reportOf(page), scope = useRef<HTMLDivElement>(null);
  const edits = useEdits(shell), edit = editOf(page), check = useCheck(shell), checking = inCheck(page);
  useEffect(() => {
    const row = scope.current?.querySelector<HTMLElement>('[aria-current]');
    if (row) reveal(row);
  }, [here, edit, checking]);
  const menu = (event: MouseEvent, one: ReportSummary) => {
    event.preventDefault();
    const remove = async () => void ((await data.remove(one)) && one.id === here && navReplace(assistantPage()));
    openMenu({ x: event.clientX, y: event.clientY }, reportMenu(one, data, () => void remove()));
  };
  return (
    <div className="sb-scope" ref={scope}>
      <NavRow label={CHECK} count={check?.left} data-scope="" data-check-row="" selected={checking}
        {...(check?.running ? { lead: <StatusDot state="running" label="正在检查" /> } : { icon: 'cat-checklist' })}
        onClick={() => navGo(checkPage(), { root: true })} />
      <NavRow icon="doc" label="写过的报告" count={reports.length} data-scope="" selected={here === null && edit === null && !checking}
        onClick={() => navGo(assistantPage(), { root: true })} />
      {recent(reports, here).map((one) => (
        <NavRow key={one.id} lead={one.state === 'writing' ? <StatusDot state="running" label="正在撰写" /> : null} label={one.title}
          data-content="" data-report-row={one.id} selected={one.id === here}
          onClick={() => navGo(reportPage(one.id), { root: true })} onContextMenu={(event) => menu(event, one)} />
      ))}
      {edits.length > 0 && <div className="sb-sec sb-scope-gap">改动</div>}
      {recent(edits, edit).map((one) => (
        <NavRow key={one.id} label={nameOf(one)} count={one.done} data-content="" data-edit-row={one.id} selected={one.id === edit}
          {...(one.state === 'running' ? { lead: <StatusDot state="running" label="正在整理" /> } : { icon: ICONS[one.kind] })}
          onClick={() => navGo(editPage(one.id), { root: true })} />
      ))}
    </div>
  );
}
