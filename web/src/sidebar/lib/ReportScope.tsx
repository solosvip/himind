// 助手那一页侧栏的下半截，三样并排：每日检查，后面写着还有几处没点；写过的报告，一共几份；改动，一共几批。后两样下面各列最近的几个，点一个打开它，正在做的前面有颗小点；
// 报告右键能改名、在访达里看、移到废纸篓。以前几天每日检查列的、点过改的也在改动里，名字后面带哪天。最下面隔开的是报告的废纸篓。
import { useEffect, useRef, type MouseEvent } from 'react';
import type { ReportSummary, WindowShell } from '../../bridge';
import { DOING, nameOf, useCheck, useEdits } from '../../edits';
import {
  assistantPage, binPage, CHECK, checkPage, editOf, editPage, editsPage, inBin, inCheck, inEdits, navGo, navReplace, reportOf, reportPage, type Page,
} from '../../nav';
import { NavRow, openMenu, StatusDot } from '../../parts';
import { reportMenu, useReports } from '../../report';
import { reveal } from './reveal';

/** 列最近几份、几批；正看着的更早，也列着 */
const RECENT = 8;
const recent = <T extends { id: number }>(all: readonly T[], here: number | null) => all.filter((one, at) => at < RECENT || one.id === here);

export function ReportScope({ shell, page }: { shell: WindowShell; page: Page }) {
  const { reports, trashed, data } = useReports(shell), here = reportOf(page), scope = useRef<HTMLDivElement>(null);
  const { batches, total } = useEdits(shell), edit = editOf(page), check = useCheck(shell), checking = inCheck(page), now = new Date();
  const edits = inEdits(page), bin = inBin(page);
  useEffect(() => {
    const row = scope.current?.querySelector<HTMLElement>('[aria-current]');
    if (row) reveal(row);
  }, [here, edit, checking, edits, bin]);
  const menu = (event: MouseEvent, one: ReportSummary) => {
    const at = event.currentTarget as HTMLElement;
    event.preventDefault();
    const remove = async () => void ((await data.remove(one)) && one.id === here && navReplace(assistantPage()));
    openMenu({ x: event.clientX, y: event.clientY }, reportMenu(one, data, { at, remove: () => void remove() }));
  };
  return (
    <div className="sb-scope" ref={scope}>
      <NavRow label={CHECK} count={check?.left} data-scope="" data-check-row="" selected={checking}
        {...(check?.running ? { lead: <StatusDot state="running" label="正在检查" /> } : { icon: 'cat-checklist' })}
        onClick={() => navGo(checkPage(), { root: true })} />
      <NavRow icon="doc" label="写过的报告" count={reports.length} data-scope="" selected={here === null && edit === null && !checking && !edits && !bin}
        onClick={() => navGo(assistantPage(), { root: true })} />
      {recent(reports, here).map((one) => (
        <NavRow key={one.id} lead={one.state === 'writing' ? <StatusDot state="running" label="正在撰写" /> : null} label={one.title}
          data-content="" data-report-row={one.id} selected={one.id === here}
          onClick={() => navGo(reportPage(one.id), { root: true })} onContextMenu={(event) => menu(event, one)} />
      ))}
      <NavRow icon="pencil" label="改动" count={total} data-scope="" data-edits-row="" selected={edits} onClick={() => navGo(editsPage(), { root: true })} />
      {recent(batches, edit).map((one) => (
        <NavRow key={one.id} lead={one.state === 'running' ? <StatusDot state="running" label={DOING[one.kind]} /> : null} label={nameOf(one, now)}
          data-content="" data-edit-row={one.id} selected={one.id === edit} onClick={() => navGo(editPage(one.id), { root: true })} />
      ))}
      <div className="sb-scope-gap">
        <NavRow icon="trash" label="废纸篓" count={trashed.length} data-scope="" data-bin-row="" selected={bin} onClick={() => navGo(binPage(), { root: true })} />
      </div>
    </div>
  );
}
