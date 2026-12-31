// 设置「知识库」最上面那一组「自动读取」（知识库第 39 张，studyState.ts 算字）：每存一条收藏自己读一遍、写进知识树。
// 第一行是开关；下面的有事才出：一次存入太多等着确认、读到哪了、为什么停着、今天读了几条和这个月花了多少、没读成的、以前收的还有多少。
// 「选择」打开挑来源、分类的窗口（StudyOlderSheet）。后台说读收藏那边动了（STUDY_SIGN）就重取。后台不让列的时候整组不画。
import { useEffect, useState } from 'react';
import { CHATGPT_ID, STUDY_SIGN, type StudyAct, type WindowShell } from '../../bridge';
import { Button, showToast, StatusMark, Switch, useNow } from '../../parts';
import { Group, Row } from './Group';
import { toolFor } from './localTools';
import { paidBy } from './paidBy';
import { StudyOlderSheet } from './StudyOlderSheet';
import { STUDY_BUTTONS, studyRows } from './studyState';
import { useRemote, valueOf } from './useRemote';

const TITLE = '自动读取';
const SWITCH = '保存后自动读取';
const TICK_MS = 30_000;

export function StudyGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, reload, set } = useRemote(TITLE, () => shell.study.state(), { online });
  const ai = valueOf(useRemote('AI 模型', () => shell.ai.list(), { online }).remote);
  const now = useNow(TICK_MS);
  const [busy, setBusy] = useState<StudyAct['action'] | null>(null);
  const [choosing, setChoosing] = useState(false);
  useEffect(() => shell.subscribe((event) => void (event.type === 'kb' && event.ids?.includes(STUDY_SIGN) && reload())), [shell, reload]);

  const state = valueOf(remote);
  if (!state?.offered) return null;
  const chosen = ai?.uses.knowledgeSettle;
  const off = online === false || busy !== null;
  const act = async (asked: StudyAct): Promise<boolean> => {
    setBusy(asked.action);
    const result = await shell.study.act(asked);
    setBusy(null);
    if (result.ok) set(result.value);
    else showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
    return result.ok;
  };
  const paid = chosen === CHATGPT_ID || !!(ai && chosen && toolFor(ai, chosen));
  const desc = ai && !chosen ? '尚未选择模型，请在「AI 功能」中为「知识树沉淀」选择' : `每存一条收藏读一遍，将其中的说法写进知识树，${paidBy(paid)}`;
  return (
    <>
      <Group title={TITLE} warn="自己添加的文件在 10 分钟后读取；设为「不给其他 AI 看」的内容不会读取。" data-group={TITLE}>
        <Row label={SWITCH} desc={desc} data-row={SWITCH}>
          <Switch
            checked={busy === 'on' || (busy !== 'off' && state.on)}
            label={SWITCH}
            disabled={off || (!state.on && !chosen)}
            onChange={(on) => void act({ action: on ? 'on' : 'off' })}
          />
        </Row>
        {studyRows(state, now).map(({ key, label, desc, tone, mark, buttons }) => (
          <Row key={key} lead={<StatusMark state={mark} label={TITLE} />} label={label} data-row={`自动读取-${key}`}
            desc={tone ? <span data-tone="error">{desc}</span> : desc}>
            {buttons.length > 0 && buttons.map((button) => (
              <Button key={button} size="sm" busy={busy === button} disabled={off}
                onClick={() => (button === 'older' ? setChoosing(true) : void act({ action: button }))}>
                {STUDY_BUTTONS[button]}
              </Button>
            ))}
          </Row>
        ))}
      </Group>
      <StudyOlderSheet open={choosing} shell={shell} state={state} onClose={() => setChoosing(false)} onStart={(pick) => act({ action: 'fill', ...pick })} />
    </>
  );
}
