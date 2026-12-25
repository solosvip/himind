// 时间轴和墙之间的一行（GitHub这条线第 11 张）：有项目还没有中文介绍时当场说清楚、能做什么——没选模型的去选；选了的，补写以前收的；没写成的重试。
// 不想管的可以收起来：同样这几个不再提，又有新的才出来。
import { useState } from 'react';
import type { HomeFacts, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Button, RowButton, showToast } from '../../parts';
import { countText } from '../../shared';

const HIDDEN = 'github-intro-notice';

export interface HomeNoticeProps {
  shell: WindowShell;
  facts: ReadonlyMap<number, HomeFacts>;
  onPickModel(): void;
}

type Kind = 'unset' | 'failed' | 'idle';

/** 先说要用户动手的：没选模型、没写成的、以前收的没有 */
export function noticeOf(facts: ReadonlyMap<number, HomeFacts>): { kind: Kind; ids: number[] } | null {
  for (const kind of ['unset', 'failed', 'idle'] as const) {
    const ids = [...facts.values()].filter((one) => one.state?.phase === kind).map((one) => one.id);
    if (ids.length) return { kind, ids };
  }
  return null;
}

const mark = (kind: Kind, ids: readonly number[]) => `${kind}:${Math.max(...ids)}`;

export function HomeNotice({ shell, facts, onPickModel }: HomeNoticeProps) {
  const [hidden, setHidden] = useState(() => localStorage.getItem(HIDDEN));
  const [busy, setBusy] = useState(false);
  const found = noticeOf(facts);
  if (!found || hidden === mark(found.kind, found.ids)) return null;
  const { kind, ids } = found;
  const n = countText(ids.length, ' ');
  const act = async (action: 'fill' | 'retry') => {
    setBusy(true);
    const result = await shell.intros.act(action);
    setBusy(false);
    if (result.ok) showToast('正在生成中文介绍，完成后自动显示');
    else if (result.reason === 'unset') onPickModel();
    else showToast(result.reason === 'offline' ? '无法连接后台，未能生成中文介绍' : result.message, { icon: 'alert' });
  };
  const say = {
    unset: { text: `${n} 个项目没有中文介绍：尚未选择生成介绍的模型`, button: '选择模型', run: onPickModel },
    failed: { text: `${n} 个项目未能生成中文介绍`, button: '重试', run: () => void act('retry') },
    idle: { text: `${n} 个项目没有中文介绍`, button: '生成介绍', run: () => void act('fill') },
  }[kind];
  return (
    <div className="home-notice" data-kind={kind}>
      <Icon name={kind === 'failed' ? 'alert' : 'spark'} size="md" />
      <span>{say.text}</span>
      <Button size="sm" busy={busy} onClick={say.run}>
        {say.button}
      </Button>
      <RowButton
        icon="close"
        label="不再提示"
        onClick={() => {
          localStorage.setItem(HIDDEN, mark(kind, ids));
          setHidden(mark(kind, ids));
        }}
      />
    </div>
  );
}
