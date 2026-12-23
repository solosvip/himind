// 设置「视频转写」一组的最后一行「YouTube 工具」（YouTube这条线第 08 张）：转写无字幕的 YouTube 视频要的两样小工具，不打进安装包。
// 说明、按钮照 youtubeToolsText.ts；在下、在看新版时每秒问一回下到哪了，点过的做完时提示条说结果。
import { useEffect, useRef, useState } from 'react';
import type { WindowShell, YouTubeToolsStatus } from '../../bridge';
import { Button, showToast } from '../../parts';
import { Row } from './Group';
import { useRemote, valueOf } from './useRemote';
import { toolsDone, toolsRow } from './youtubeToolsText';

/** 在下、在看新版时隔多久再问一回 */
const POLL = 1000;

export function YouTubeToolsRow({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const [busy, setBusy] = useState(false);
  const { remote, set } = useRemote('YouTube 工具', () => shell.transcribe.tools(), { online, every: busy ? POLL : undefined });
  const now = valueOf(remote);
  if (busy !== (now?.state === 'downloading')) setBusy(now?.state === 'downloading');
  /** 点按钮之前的样子：做完时拿它比，说下好了、换了新版还是已是最新 */
  const asked = useRef<YouTubeToolsStatus | null>(null);
  useEffect(() => {
    if (!now || !asked.current) return;
    const done = toolsDone(asked.current, now);
    if (!done) return;
    asked.current = null;
    showToast(done.text, done.alert ? { icon: 'alert' } : undefined);
  }, [now]);

  const row = toolsRow(now, remote.state === 'error' ? remote.message : null, new Date());
  const act = async (action: 'download' | 'update') => {
    const before = now;
    const result = await shell.transcribe.toolsAct(action);
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : `操作未完成：${result.message}`, { icon: 'alert' });
    asked.current = before ?? null;
    set(result.value);
  };
  return (
    <Row label="YouTube 工具" desc={<span title={row.title}>{row.desc}</span>} data-row="YouTube 工具">
      <Button size="sm" disabled={online === false || row.action === null} onClick={() => row.action && void act(row.action)}>
        {row.button}
      </Button>
    </Row>
  );
}
