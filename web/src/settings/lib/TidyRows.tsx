// 设置「备份」里整理备份的两行（备份整理第 04 张，照用户点过头的小样）：有差异时「备份与本机有 N 处不同」和「整理备份」
// （没有要定的、但有正在恢复、没恢复成、只留在备份的，也给这一行，以后还能改主意）；有等着删的时「N 条将于…从备份删除」，能撤销、能立即删除。
// 各有几条照备份的回话（Backup.tidy）；等着删的是哪几条、多大，列一回仅在备份（等着删的数变了再列）。正在从备份删除时两个按钮都点不了（后台不收）。
// 删不掉的（存储桶开了防删除）等着删那一行标黄写后台说的原因。
import { useEffect, useState } from 'react';
import type { Backup, TidyItem, WindowShell } from '../../bridge';
import { askConfirm, Button, showToast } from '../../parts';
import { sizeText } from '../../shared';
import { deleteLine, tidyLine, TidySheet } from '../../tidy';
import { Row } from './Group';

export function TidyRows({ shell, backup, off, onBackup }: { shell: WindowShell; backup: Backup | null; off: boolean; onBackup(next: Backup): void }) {
  const [open, setOpen] = useState(false);
  const counts = backup?.tidy ?? null;
  const line = tidyLine(counts);
  const deleting = counts?.deleting ?? 0;
  const due = counts?.due?.getTime() ?? null;
  const [pending, setPending] = useState<TidyItem[] | null>(null);
  useEffect(() => {
    if (!deleting) return setPending(null);
    let live = true;
    void shell.backup.tidy.list('only').then((reply) => {
      if (live && reply.ok) setPending(reply.value.filter((one) => one.choice === 'delete'));
    });
    return () => void (live = false);
  }, [shell, deleting, due]);
  const bytes = pending && pending.reduce((sum, one) => sum + (one.bytes ?? 0), 0);
  const drop = deleting ? deleteLine(deleting, counts?.due ?? null, bytes, new Date(), counts?.eraseMessage ?? null) : null;
  const erasing = backup?.running?.phase === 'erase';

  const undo = async () => {
    if (!pending) return;
    const reply = await shell.backup.tidy.decide(pending.map((one) => ({ kind: one.kind, folder: one.folder, choice: null })));
    if (!reply.ok) return showToast(`未能撤销：${reply.message}`, { icon: 'alert' });
    onBackup(reply.value);
    showToast('已撤销，内容继续保留在备份中', { icon: 'undo' });
  };
  const eraseNow = async () => {
    if (!pending) return;
    const facts: [string, string][] = [['内容', `${pending.length} 条`], ...(bytes ? [['大小', `约 ${sizeText(bytes)}`] as [string, string]] : [])];
    const yes = await askConfirm({ title: '立即从备份删除？', facts, detail: '将从所有备份版本中永久删除，无法恢复。', confirmLabel: '立即删除' });
    if (!yes) return;
    const reply = await shell.backup.tidy.erase(pending.map((one) => one.folder));
    if (!reply.ok) return showToast(`未能删除：${reply.message}`, { icon: 'alert' });
    onBackup(reply.value);
    showToast(`正在从备份删除 ${pending.length} 条内容`, { icon: 'trash' });
  };

  return (
    <>
      {line && (
        <Row label={line.label} desc={line.desc && <span data-tone={line.tone}>{line.desc}</span>} data-row="整理备份">
          <Button size="sm" disabled={off} onClick={() => setOpen(true)}>
            整理备份
          </Button>
        </Row>
      )}
      {drop && (
        <Row label={drop.label} desc={<span data-tone={drop.tone}>{drop.desc}</span>} data-row="等着删">
          <Button size="sm" disabled={off || !pending || erasing} onClick={() => void undo()}>
            撤销
          </Button>
          <Button size="sm" variant="danger" disabled={off || !pending || erasing} onClick={() => void eraseNow()}>
            立即删除
          </Button>
        </Row>
      )}
      <TidySheet open={open} shell={shell} backup={backup} onBackup={onBackup} onClose={() => setOpen(false)} />
    </>
  );
}
