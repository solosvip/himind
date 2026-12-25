// 设置「GitHub」的「重新整理」（GitHub这条线第 16 张）：换了模型、改了标签以后，把已有的项目重新整理一遍。两种各一行，写着几个、大概多少钱；
// 开始以后换成一行写整理到哪了：先整理 20 个样本，点「查看样本」对比新旧（ReworkSheet），说替换才换上、接着整理剩下的。
// 能暂停、继续、结束；没整理成的列在下面，能单个重试、一起重试。整理着时三秒问一次，别的时候不问。
import { useState } from 'react';
import { CHATGPT_ID, type AIModels, type ProjectRework, type ReworkAct, type ReworkRun, type WindowShell } from '../../bridge';
import { navGo, SETTINGS } from '../../nav';
import { Button, showToast, StatusMark, useNow } from '../../parts';
import { countText } from '../../shared';
import { Group, Row } from './Group';
import { toolFor } from './localTools';
import { ReworkSheet } from './ReworkSheet';
import { MODE_NAMES, planText, reworkLine, type ReworkButton } from './reworkState';
import { useRemote, valueOf } from './useRemote';
import './projectTags.css';
import './rework.css';

const POLL_MS = 3000;
/** 没整理成的先列这么多 */
const FIRST = 5;
const moving = (state: ProjectRework | undefined) => state?.run?.phase === 'sampling' || state?.run?.phase === 'running';

const pickModel = () => navGo({ source: SETTINGS, path: ['AI 功能'] }, { root: true });

/** 用的是订阅里的额度，不走接口 */
const onPlan = (ai: AIModels, id: string) => id === CHATGPT_ID || toolFor(ai, id) !== undefined;

export function ReworkGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, set } = useRemote('重新整理项目', () => shell.rework.read(), { online, every: (state) => (moving(state) ? POLL_MS : undefined) });
  const ai = valueOf(useRemote('AI 模型', () => shell.ai.list(), { online }).remote);
  const now = useNow(POLL_MS);
  const [busy, setBusy] = useState<string | null>(null);
  const [viewing, setViewing] = useState(false);
  const state = valueOf(remote), run = state?.run ?? null;
  const chosen = ai?.uses.projectIntro, subscribed = !!ai && !!chosen && onPlan(ai, chosen);
  const off = online === false || !state || busy !== null;

  /** key 是按的哪颗；回成了没有 */
  const act = async (one: ReworkAct, key: string) => {
    setBusy(key);
    const result = await shell.rework.act(one);
    setBusy(null);
    if (result.ok) set(result.value);
    else if (result.reason === 'unset') showToast('未选择生成中文介绍的模型', { icon: 'alert', actions: [{ label: '选择模型', onClick: pickModel }] });
    else showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
    return result.ok;
  };
  const press = (button: ReworkButton) => (button === 'view' ? setViewing(true) : void act({ action: button }, button));
  const trouble = online === false ? '无法连接后台' : remote.state === 'error' ? `无法读取：${remote.message}` : '正在读取';

  return (
    <Group
      title="重新整理"
      note="更换模型或修改标签后使用。先整理一部分样本，确认效果后再替换并整理其余项目。自行修改过的内容、分类和封面保持不变。"
      data-group="重新整理"
    >
      {!state && <Row label={MODE_NAMES.all} desc={trouble} data-row="重新整理" />}
      {run && <RunRow run={run} now={now} off={off} busy={busy} onPress={press} />}
      {run && run.failed.length > 0 && <FailedRows run={run} off={off} busy={busy} onRetry={(id) => void act({ action: 'retry', id }, `retry${id ?? ''}`)} />}
      {state?.plans.map(({ mode, count }) => (
        <Row key={mode} label={MODE_NAMES[mode]} desc={ai && !chosen ? '未选择生成中文介绍的模型' : planText(mode, count, subscribed)} data-row={MODE_NAMES[mode]}>
          {ai && !chosen ? (
            <Button size="sm" onClick={pickModel}>
              选择模型
            </Button>
          ) : (
            <Button size="sm" busy={busy === mode} disabled={off || !ai || count === 0} onClick={() => void act({ action: 'start', mode }, mode)}>
              开始
            </Button>
          )}
        </Row>
      ))}
      <ReworkSheet
        for={viewing && run?.phase === 'sampled' ? run : null}
        shell={shell}
        subscribed={subscribed}
        onClose={() => setViewing(false)}
        onDecide={(action) => act({ action }, action)}
      />
    </Group>
  );
}

function RunRow({ run, now, off, busy, onPress }: { run: ReworkRun; now: Date; off: boolean; busy: string | null; onPress(button: ReworkButton): void }) {
  const { label, desc, tone, mark, progress, buttons } = reworkLine(run, now);
  return (
    <Row
      lead={<StatusMark state={mark} value={progress} label="重新整理的进度" />}
      label={label}
      desc={tone ? <span data-tone={tone}>{desc}</span> : desc}
      data-row="重新整理"
    >
      {buttons.map(({ act, name }) => (
        <Button key={act} size="sm" busy={busy === act} disabled={off} onClick={() => onPress(act)}>
          {name}
        </Button>
      ))}
    </Row>
  );
}

/** 停着的时候先点「继续」，这里不给重试 */
function FailedRows({ run, off, busy, onRetry }: { run: ReworkRun; off: boolean; busy: string | null; onRetry(id?: number): void }) {
  const [all, setAll] = useState(false);
  const { failed } = run, can = run.phase !== 'paused';
  const shown = all ? failed : failed.slice(0, FIRST);
  return (
    <>
      <Row lead={<StatusMark state="attention" />} label={`${countText(failed.length, ' ')} 个项目未能整理`} desc="项目保持原有内容" data-row="未能整理">
        {can && failed.length > 1 && (
          <Button size="sm" busy={busy === 'retry'} disabled={off} onClick={() => onRetry()}>
            全部重试
          </Button>
        )}
      </Row>
      {shown.map(({ id, name, problem }) => (
        <Row key={id} lead={<span className="rework-indent" />} label={name} desc={problem} data-row={`未能整理-${name}`} className="set-proposal">
          {can && (
            <Button size="sm" variant="plain" busy={busy === `retry${id}`} disabled={off} onClick={() => onRetry(id)}>
              重试
            </Button>
          )}
        </Row>
      ))}
      {shown.length < failed.length && (
        <div className="set-row set-proposals-more">
          <Button size="sm" variant="plain" onClick={() => setAll(true)}>
            {`显示全部 ${countText(failed.length, ' ')} 个`}
          </Button>
        </div>
      )}
    </>
  );
}
