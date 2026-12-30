// 设置「功能分配」里接在「GitHub 项目介绍」下面的几行（GitHub这条线第 08 张，introsState.ts 算字）：选了模型才有。
// 正在写、停住了写到哪、为什么；没写成的能重试；以前存的还没有介绍的写几个、大概多少钱，点了「全部生成」才写。都写好了一行都不出。
import { useEffect, useState } from 'react';
import type { IntrosAction, WindowShell } from '../../bridge';
import { Button, showToast, StatusMark, useNow } from '../../parts';
import { Row } from './Group';
import { INTRO_ACTIONS, introLines } from './introsState';
import { useRemote, valueOf } from './useRemote';

const POLL_MS = 3000;

export function IntroRows({ shell, online, chosen, subscribed }: {
  shell: WindowShell;
  online: boolean | null;
  /** 选了模型；没选的一行都不画 */
  chosen: boolean;
  /** 选的是本机 AI 工具、ChatGPT：用订阅里的额度，不走接口 */
  subscribed: boolean;
}) {
  const intros = useRemote('GitHub 项目介绍', () => shell.intros.read(), { online, every: (state) => (state?.waiting ? POLL_MS : undefined) });
  const now = useNow(POLL_MS);
  const [busy, setBusy] = useState<IntrosAction | null>(null);
  const state = valueOf(intros.remote), { reload } = intros;
  // 刚选上模型：没选那会儿要来的数可能旧了
  useEffect(() => {
    if (chosen) void reload();
  }, [chosen, reload]);
  if (!state || !chosen) return null;
  const act = async (action: IntrosAction) => {
    setBusy(action);
    const result = await shell.intros.act(action);
    setBusy(null);
    if (result.ok) intros.set(result.value);
    else showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
  };
  return introLines(state, subscribed, now).map(({ key, label, desc, tone, mark, action }) => (
    <Row key={key} lead={<StatusMark state={mark} label="项目介绍" />} label={label} data-row={`项目介绍-${key}`}
      desc={tone ? <span data-tone="error">{desc}</span> : desc}>
      {action && (
        <Button size="sm" busy={busy === action} disabled={online === false || busy !== null} onClick={() => void act(action)}>
          {INTRO_ACTIONS[action]}
        </Button>
      )}
    </Row>
  ));
}
