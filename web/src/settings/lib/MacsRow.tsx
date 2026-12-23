// 另一台 Mac 也在往同一份备份里写（备份整理第 02 张，照用户点过头的小样）：备份页「备份状态」里一行问它还用不用。
// 「已不用」再确认一次，照常清理；「还在用」这台换一份单独的备份，两台各清各的。答了以后这一行没了，备份照常。
// 「已不用」先问后台那台多存了哪几条（第 11 张，要从备份里读它的数据库，按钮转着等），有的话确认框列出来、确认就一起并入这台（macsText）。
import { useState } from 'react';
import type { Backup, MacChoice, WindowShell } from '../../bridge';
import { askConfirm, Button, showToast } from '../../parts';
import { Row } from './Group';
import { quoted, retireQuestion } from './macsText';

/** 哪台在写（最近写的那台）、写到了哪几个位置；没有是 null */
export function otherMac(backup: Backup | null): { name: string; places: string[] } | null {
  const writing = (backup?.destinations ?? []).filter((one) => one.other);
  const newest = writing.reduce<Backup['destinations'][number] | null>((best, one) => (!best || one.other!.at > best.other!.at ? one : best), null);
  if (!newest?.other) return null;
  const name = newest.other.name;
  return { name, places: writing.filter((one) => one.other!.name === name).map((one) => one.name) };
}

export function MacsRow({ shell, backup, off, onBackup }: { shell: WindowShell; backup: Backup | null; off: boolean; onBackup(next: Backup): void }) {
  const [sending, setSending] = useState<MacChoice | null>(null);
  /** 正在问后台那台多存了哪几条（要从备份里读，服务器上的可能要一会儿） */
  const [looking, setLooking] = useState(false);
  const other = otherMac(backup);
  if (!other) return null;
  const answer = async (choice: MacChoice) => {
    let merge = false;
    let count = 0;
    if (choice === 'retired') {
      setSending(choice);
      setLooking(true);
      const extra = await shell.backup.macsExtra();
      setLooking(false);
      setSending(null);
      if (!extra.ok && extra.reason === 'offline') return showToast('无法连接后台，操作未完成', { icon: 'alert' });
      const question = retireQuestion(other.name, other.places, extra);
      if (!(await askConfirm(question.options))) return;
      merge = question.merge;
      count = extra.ok ? extra.value.count : 0;
    }
    setSending(choice);
    const reply = await shell.backup.macs(choice, merge);
    setSending(null);
    if (!reply.ok) return showToast(reply.reason === 'offline' ? '无法连接后台，操作未完成' : `操作失败：${reply.message}`, { icon: 'alert' });
    onBackup(reply.value);
    const done = choice === 'separate' ? '这台改用单独的一份备份，已恢复清理' : merge ? `正在将 ${count} 条收藏并入这台 Mac` : '已恢复清理';
    showToast(done, { icon: 'check' });
  };
  return (
    <Row
      label={`「${other.name}」还在用吗？`}
      desc={looking ? `正在读取「${other.name}」的备份` : <span data-tone="warn">{`它也在备份到${quoted(other.places)}，清理已暂停`}</span>}
      data-row="两台"
    >
      <Button size="sm" busy={sending === 'retired'} disabled={off || !!sending} onClick={() => void answer('retired')}>
        已不用
      </Button>
      <Button size="sm" busy={sending === 'separate'} disabled={off || !!sending} onClick={() => void answer('separate')}>
        还在用
      </Button>
    </Row>
  );
}
