// 每日检查工具栏右边：立即检查；两处以上等着点的，一颗「N 处都改」，改完提示条里能一起撤。
import { useSyncExternalStore } from 'react';
import { Button, CapButton, Capsule, showToast } from '../../parts';
import type { CheckFeed } from './checkFeed';
import { askedIn } from './readCheck';
import { useEdit } from './useEdit';
import './checkPage.css';

export function CheckTools({ feed }: { feed: CheckFeed }) {
  const { batch } = useEdit(feed), sheet = useSyncExternalStore(feed.sheet.subscribe, feed.sheet.get), left = batch ? askedIn(batch) : [];
  if (!sheet?.on && left.length < 2) return null;
  const all = async () => {
    await feed.redo(left);
    const done = feed.batch()?.rows.filter((one) => left.includes(one.id) && one.state === 'done').map((one) => one.id) ?? [];
    if (done.length) showToast(`已修改 ${done.length} 处`, { icon: 'check', actions: [{ label: '撤销', onClick: () => void feed.undo(done) }] });
  };
  return (
    <>
      {sheet?.on && <Capsule><CapButton icon="retry" label={sheet.running ? '正在检查' : '立即检查'} busy={sheet.running} onClick={() => void feed.run()} /></Capsule>}
      {left.length > 1 && <Button className="ck-all" variant="primary" onClick={() => void all()}>{left.length} 处都改</Button>}
    </>
  );
}
