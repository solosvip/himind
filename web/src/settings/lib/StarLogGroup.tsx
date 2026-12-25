// 设置「GitHub 星标」的「同步记录」（GitHub这条线第 17 张）：未能保存的在最上面、写为什么，能重试；下面一天一行写保存了哪几个、归档了哪几个。
// 只有最近三十天的（后台 StarRecords.log），先列一部分。一条都没有时整组不出现。
import { useState } from 'react';
import type { StarLogEntry, WindowShell } from '../../bridge';
import { Button, showToast, StatusMark, useNow } from '../../parts';
import { countText } from '../../shared';
import { Group, Row } from './Group';
import { dayText } from './scheduleText';
import { logRows, projectName } from './starLog';
import { useRemote, valueOf } from './useRemote';
import './projectTags.css';

const POLL = 10_000;
/** 未能保存的、按天的，先各列这么多 */
const FIRST = 5;

export function StarLogGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, reload } = useRemote('GitHub 同步记录', () => shell.stars.log(), { online, every: POLL });
  const now = useNow(POLL);
  const [all, setAll] = useState(false);
  const [busy, setBusy] = useState<string | null>(null);
  const entries = valueOf(remote) ?? [];
  if (!entries.length) return null;
  const failed = entries.filter((one) => one.kind === 'failed'), days = logRows(entries, now);
  const cut = <T,>(list: T[]) => (all ? list : list.slice(0, FIRST));
  const hidden = failed.length + days.length - cut(failed).length - cut(days).length;

  const retry = async ({ name }: StarLogEntry) => {
    setBusy(name);
    const result = await shell.phone.retryWaiting(`https://github.com/${name}`);
    if (!result.ok) showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
    await reload();
    setBusy(null);
  };
  return (
    <Group title="同步记录" note="最近 30 天随星标自动保存和归档的项目。未能保存的也在收件箱中。" data-group="同步记录">
      {cut(failed).map((one) => (
        <Row key={one.name} lead={<StatusMark state="attention" />} label={`${projectName(one.name)} 未能保存`} data-row={`未能保存-${projectName(one.name)}`}
          desc={`${dayText(one.at, now)} · ${one.problem ?? '原因未知'}`}>
          <Button size="sm" busy={busy === one.name} disabled={online === false || busy !== null} onClick={() => void retry(one)}>
            重试
          </Button>
        </Row>
      ))}
      {cut(days).map(({ key, label, desc }) => (
        <Row key={key} label={label} desc={desc} data-row={key} />
      ))}
      {hidden > 0 && (
        <div className="set-row set-proposals-more">
          <Button size="sm" variant="plain" onClick={() => setAll(true)}>
            {`显示其余 ${countText(hidden, ' ')} 条`}
          </Button>
        </div>
      )}
    </Group>
  );
}
