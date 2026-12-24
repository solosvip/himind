// 上次更新没做成：写为什么，后面一颗「重试」，不用等它自己再来。点了排到最前面写，写好以后这一页自己换成新的，这一行也就没了。
import { useState } from 'react';
import type { Topic, WindowShell } from '../../bridge';
import { Button, showToast } from '../../parts';

export function Trouble({ shell, topic }: { shell: WindowShell; topic: Topic }) {
  const [busy, setBusy] = useState(false);
  /** 后台收下了重试的那一份；页面换成新的一份以后又没做成，还能再点 */
  const [asked, setAsked] = useState<Topic | null>(null);
  if (!topic.trouble) return null;
  if (asked === topic) return <p className="tp-trouble" data-asked="" role="status">等待更新正文</p>;
  const retry = async () => {
    setBusy(true);
    const done = await shell.extract.retry(topic.id);
    setBusy(false);
    if (done.ok) setAsked(topic);
    else showToast(done.message, { icon: 'alert' });
  };
  return (
    <p className="tp-trouble">
      {`上次更新未完成：${topic.trouble}`}
      <Button size="sm" busy={busy} onClick={() => void retry()}>
        重试
      </Button>
    </p>
  );
}
