// 设置「备份」里的「备份方式」那一组（第 1 段第 29 张工单；照新原型 设置.js 的 backup「备份方式」）：
// 什么时候备份（每小时……只手动，下面小字说下次大约几点、或者为什么现在不备份）、每天几点（选了每天一次才有）、只在插电时备份、留几份历史版本。
// 第 30 张：恢复演练（每月自动一回，能关，待定第 302 张；小字说上回通过没有；「现在演练」有好几个地方时先问演练哪一个，只列备份成过、连着的）。
// 改了马上存：存的那一下先照改了的显示，后台不收就回到原来的、弹一句为什么。
import { useState } from 'react';
import type { Backup, BackupDestination, BackupSchedule, WindowShell } from '../../bridge';
import { Button, openMenu, Select, showToast, Switch } from '../../parts';
import { AutomaticRow } from './AutomaticRow';
import { drillLine } from './backupState';
import { Group, Row } from './Group';
import { CHOICES, choiceOf, HOURS, KEEP_TEXT, nextText, withChoice } from './scheduleText';

export function ScheduleGroup({ backup, shell, online, off, onSaved }: {
  backup: Backup | undefined;
  shell: WindowShell;
  online: boolean | null;
  /** 后台没开、还没读到、还没设密码：整组变淡 */
  off: boolean;
  onSaved(backup: Backup): void;
}) {
  const [draft, setDraft] = useState<BackupSchedule | null>(null);
  const schedule = draft ?? backup?.schedule;
  const save = async (next: BackupSchedule) => {
    setDraft(next);
    const result = await shell.backup.setSchedule(next);
    setDraft(null);
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${result.message}`, { icon: 'alert' });
    onSaved(result.value);
  };
  const next = backup && schedule ? nextText({ ...backup, schedule }, new Date()) : null;
  return (
    <Group title="自动备份" note="电脑睡眠时错过的备份，将在唤醒后自动进行。" off={off} data-group="备份方式">
      <Row label="备份频率" desc={next && <span data-tone={next.tone}>{next.text}</span>} data-row="什么时候备份">
        {schedule && (
          <Select label="备份频率" value={choiceOf(schedule)} options={CHOICES} disabled={draft !== null} onChange={(choice) => void save(withChoice(schedule, choice))} />
        )}
      </Row>
      {schedule?.mode === 'daily' && (
        <Row label="备份时间" desc="每天到这个时间备份" data-row="每天几点">
          <Select label="备份时间" value={String(schedule.hour)} options={HOURS} disabled={draft !== null} onChange={(hour) => void save({ ...schedule, hour: Number(hour) })} />
        </Row>
      )}
      <Row label="仅在接通电源时备份" desc="使用电池时不自动备份" data-row="插电">
        {schedule && <Switch checked={schedule.onlyOnPower} label="仅在接通电源时备份" disabled={draft !== null} onChange={(onlyOnPower) => void save({ ...schedule, onlyOnPower })} />}
      </Row>
      <AutomaticRow {...{ shell, online }} which="drill" name="每月自动演练"
        desc={(on) => (on ? '备份后随机还原一些文件，与本机比对' : '已关闭，可点「立即演练」')} />
    </Group>
  );
}

/** 「还原」那一组里看历史版本的一行：有好几个地方时先问看哪一个 */
export function HistoryRow({ backup, onHistory }: { backup: Backup | undefined; onHistory(destination: BackupDestination): void }) {
  const destinations = backup?.destinations ?? [];
  const history = (at: HTMLElement) => {
    if (destinations.length === 1) return onHistory(destinations[0]!);
    openMenu(at, destinations.map((one) => ({ label: one.name, onSelect: () => onHistory(one) })), { align: 'end' });
  };
  return (
    <Row label="历史版本" desc={KEEP_TEXT} data-row="历史版本">
      <Button
        size="sm"
        disabled={!destinations.length}
        aria-haspopup={destinations.length > 1 ? 'menu' : 'dialog'}
        onClick={(event) => history(event.currentTarget)}
      >
        查看
      </Button>
    </Row>
  );
}

/** 「备份状态」那一组里恢复演练的一行 */
export function DrillRow({ backup, onDrill }: { backup: Backup | undefined; onDrill(destination: BackupDestination): void }) {
  const drillable = (backup?.destinations ?? []).filter((one) => one.lastOkAt && one.reachable);
  const drill = (at: HTMLElement) => {
    if (drillable.length === 1) return onDrill(drillable[0]!);
    openMenu(at, drillable.map((one) => ({ label: one.name, onSelect: () => onDrill(one) })), { align: 'end' });
  };
  const drilling = backup?.running?.phase === 'drill';
  const line = backup ? drillLine(backup, new Date()) : null;
  return (
    <Row label="恢复演练" desc={line && <span data-tone={line.tone}>{line.text}</span>} data-row="恢复演练">
      <Button
        size="sm"
        busy={drilling}
        disabled={!drillable.length || (!!backup?.running && !drilling)}
        aria-haspopup={drillable.length > 1 ? 'menu' : undefined}
        onClick={(event) => drill(event.currentTarget)}
      >
        {drilling ? '正在演练' : '立即演练'}
      </Button>
    </Row>
  );
}
