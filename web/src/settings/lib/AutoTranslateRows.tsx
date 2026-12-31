// 设置「功能分配」里接在「翻译」下面的几行（待定第 274 张，autoTranslateState.ts 算字）：选了模型才有。
// 第一行是「保存后自动翻译」的开关；下面的有事才出：正在翻、停住了为什么、几条没翻成，以前存的还有几条没翻、大概多少钱，点了「全部翻译」才翻。
import { useEffect, useState } from 'react';
import type { AutoTranslateAction, WindowShell } from '../../bridge';
import { Button, showToast, StatusMark, Switch, useNow } from '../../parts';
import { TRANSLATE_ACTIONS, translateRows } from './autoTranslateState';
import { Row } from './Group';
import { paidBy } from './paidBy';
import { useRemote, valueOf } from './useRemote';

const POLL_MS = 3000;
const NAME = '保存后自动翻译';

export function AutoTranslateRows({ shell, online, chosen, subscribed }: {
  shell: WindowShell;
  online: boolean | null;
  /** 选了模型；没选的一行都不画 */
  chosen: boolean;
  /** 选的是本机 AI 工具、ChatGPT：用订阅里的额度，不走接口 */
  subscribed: boolean;
}) {
  const auto = useRemote(NAME, () => shell.autoTranslate.read(), { online, every: (state) => (state?.waiting ? POLL_MS : undefined) });
  const now = useNow(POLL_MS);
  const [busy, setBusy] = useState<AutoTranslateAction | null>(null);
  const state = valueOf(auto.remote), { reload } = auto;
  // 刚选上模型：没选那会儿要来的数可能旧了
  useEffect(() => {
    if (chosen) void reload();
  }, [chosen, reload]);
  if (!state || !chosen) return null;
  const act = async (action: AutoTranslateAction) => {
    setBusy(action);
    const result = await shell.autoTranslate.act(action);
    setBusy(null);
    if (result.ok) auto.set(result.value);
    else showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
  };
  const off = online === false || busy !== null;
  return (
    <>
      <Row label={NAME} desc={`外文内容自动译为中文，${paidBy(subscribed)}`} data-row={NAME}>
        <Switch
          checked={busy === 'on' || (busy !== 'off' && state.on)}
          label={NAME}
          disabled={off}
          onChange={(on) => void act(on ? 'on' : 'off')}
        />
      </Row>
      {translateRows(state, subscribed, now).map(({ key, label, desc, tone, mark, action }) => (
        <Row key={key} lead={<StatusMark state={mark} label="翻译" />} label={label} data-row={`自动翻译-${key}`}
          desc={tone ? <span data-tone="error">{desc}</span> : desc}>
          {action && (
            <Button size="sm" busy={busy === action} disabled={off} onClick={() => void act(action)}>
              {TRANSLATE_ACTIONS[action]}
            </Button>
          )}
        </Row>
      ))}
    </>
  );
}
