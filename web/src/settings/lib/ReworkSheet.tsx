// 重新整理的样本窗口（GitHub这条线第 16 张）：整理好的样本一个接一个列着，每个只列不一样的几样，左边现有、右边新的；和原来一样的几个收成一句。
// 「放弃」一个项目都不变；「替换并整理其余」把样本换上、接着整理剩下的，旁边写着大概多少钱。
import { useEffect, useState } from 'react';
import type { ReworkRun, ReworkSample, WindowShell } from '../../bridge';
import { Button, Sheet } from '../../parts';
import { IntroCompare, introDiff } from '../../project-detail';
import { countText } from '../../shared';
import { reworkFee } from './reworkState';
import { useSheetFor } from './sheetForm';
import './rework.css';

interface Props {
  shell: WindowShell;
  subscribed: boolean;
  onClose(): void;
  /** 回办成了没有 */
  onDecide(action: 'proceed' | 'finish'): Promise<boolean>;
}

export function ReworkSheet({ for: run, ...rest }: Props & { for: ReworkRun | null }) {
  const { shown, key } = useSheetFor(run);
  return shown && <Body key={key} open={run !== null} run={shown} {...rest} />;
}

function Body({ open, run, shell, subscribed, onClose, onDecide }: Props & { open: boolean; run: ReworkRun }) {
  const [samples, setSamples] = useState<ReworkSample[] | null>(null);
  const [problem, setProblem] = useState<string | null>(null);
  const [busy, setBusy] = useState<'proceed' | 'finish' | null>(null);
  useEffect(() => {
    let live = true;
    void shell.rework.samples().then((result) => {
      if (!live) return;
      if (result.ok) setSamples(result.value);
      else setProblem(result.reason === 'offline' ? '无法连接后台，无法读取样本' : result.message);
    });
    return () => {
      live = false;
    };
  }, [shell]);
  const decide = async (action: 'proceed' | 'finish') => {
    setBusy(action);
    const done = await onDecide(action);
    setBusy(null);
    if (done) onClose();
  };
  const rest = run.total - run.target;
  const changed = samples?.filter((one) => introDiff(one.intro, one.fresh).length > 0) ?? [];
  const same = samples?.filter((one) => !changed.includes(one)) ?? [];
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="查看样本"
      width="wide"
      steps
      bodyClassName="rework-samples"
      foot={
        <>
          {rest > 0 && <span className="rework-fee">{`其余 ${countText(rest, ' ')} 个：${reworkFee(run.mode, rest, subscribed)}`}</span>}
          <span className="sheet-gap" />
          <Button busy={busy === 'finish'} disabled={busy !== null} onClick={() => void decide('finish')}>
            放弃
          </Button>
          <Button variant="primary" busy={busy === 'proceed'} disabled={busy !== null || !samples} onClick={() => void decide('proceed')}>
            {rest > 0 ? '替换并整理其余' : '替换'}
          </Button>
        </>
      }
    >
      {problem && <p className="rework-note" role="alert">{problem}</p>}
      {changed.map(({ id, name, intro, fresh }) => (
        <section key={id} className="rework-sample" aria-label={name}>
          <h2>{name}</h2>
          <IntroCompare intro={intro} fresh={fresh} />
        </section>
      ))}
      {same.length > 0 && <p className="rework-note">{`${countText(same.length, ' ')} 个项目与现有内容相同：${same.map((one) => one.name).join('、')}`}</p>}
    </Sheet>
  );
}
