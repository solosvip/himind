// 「重新拆解」的小窗（知识库条目页）：照现在的说明把这条收藏再拆一回，先只勾着它那个方向，别的也能一起勾；点「开始」就关掉，进度到侧栏底下看。
import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import type { WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Button, CheckRow, Sheet } from '../../parts';
import { sourceById } from '../../sources';
import { expectJobs } from './announce';
import { needsSettings, settingsFor } from './progress';
import { closeResplit, resplitting, type Resplit } from './saveStore';
import { usePlan } from './usePlan';
import { useSaveDirections } from './useSaveDirections';
import './saveSheet.css';

export function ResplitSheet({ shell, openSettings }: {
  shell: WindowShell;
  /** 去设置里的一页：选模型、开拆解方向 */
  openSettings(tab: string): void;
}) {
  const asking = useSyncExternalStore(resplitting.subscribe, resplitting.get);
  // 收上去的那几帧还照原来的画
  const last = useRef(asking);
  if (asking) last.current = asking;
  const shown = last.current;
  const directions = useSaveDirections(shell, shown !== null);
  const [checked, setChecked] = useState<ReadonlySet<string>>(new Set());
  const [starting, setStarting] = useState(false);
  const [refused, setRefused] = useState<string | null>(null);
  /** 点过几回「重试」 */
  const [turn, setTurn] = useState(0);
  /** 这一回开出来过了：重新要方向的那一会儿窗口不收 */
  const opened = useRef<Resplit | null>(null);
  const { plan, error } = usePlan(shell, asking, turn);

  useEffect(() => {
    if (!asking) return;
    setChecked(new Set([asking.direction]));
    setStarting(false);
    setRefused(null);
  }, [asking]);

  const open = directions.list?.filter((one) => one.on) ?? [];
  const chosen = open.map((one) => one.id).filter((id) => checked.has(id));
  const none = directions.list !== undefined && !open.length;
  // 方向和拆过哪几样都要到了才亮出来：打开以后窗口不自己长高
  if (asking && !directions.loading && (plan !== null || error !== null)) opened.current = asking;
  // 方向都没要到时只说这一句，别的原因先不提
  const cannot = directions.lost ? null : none ? '没有开启的拆解方向' : (plan?.cannot ?? null);
  const start = async () => {
    if (!asking) return;
    setStarting(true);
    setRefused(null);
    const done = await shell.extract.start([asking.key], chosen);
    setStarting(false);
    if (!done.ok) return setRefused(done.message);
    expectJobs(shell, done.value.jobs.map((job) => job.id));
    closeResplit();
  };
  const settings = () => {
    closeResplit();
    openSettings(none ? '知识库' : settingsFor(cannot ?? ''));
  };
  const toggle = (id: string, next: boolean) =>
    setChecked((now) => {
      const all = new Set(now);
      if (next) all.add(id);
      else all.delete(id);
      return all;
    });

  if (!shown) return null;
  const failed = directions.lost ? `无法读取拆解方向：${directions.lost}` : (refused ?? error);
  const retry = () => {
    setTurn((now) => now + 1);
    directions.again();
  };
  return (
    <Sheet
      open={asking !== null && opened.current === asking}
      onClose={closeResplit}
      title="重新拆解"
      width="narrow"
      foot={
        <>
          <span className="sheet-note save-why" data-tone={failed && !cannot ? 'error' : undefined}>
            {cannot ?? failed}
            {cannot && (none || needsSettings(cannot)) && (
              <Button size="sm" variant="plain" onClick={settings}>
                前往设置
              </Button>
            )}
            {(directions.lost !== null || (error !== null && !cannot)) && (
              <Button size="sm" variant="plain" onClick={retry}>
                重试
              </Button>
            )}
          </span>
          <Button onClick={closeResplit}>取消</Button>
          <Button variant="primary" busy={starting} disabled={!plan || !!cannot || !chosen.length} onClick={() => void start()}>
            开始
          </Button>
        </>
      }
    >
      <div className="save-item">
        <Icon name={sourceById(shown.source)?.icon ?? 'book'} size="sm" />
        <span className="save-item-name">{shown.title}</span>
      </div>
      <div className="save-list" role="group" aria-label="拆解方向">
        {open.map((direction) => {
          const split = plan?.split.find((each) => each.direction === direction.id);
          return (
            <CheckRow
              key={direction.id}
              className="save-row"
              data-direction={direction.id}
              data-tip={direction.when}
              checked={checked.has(direction.id)}
              onChange={(next) => toggle(direction.id, next)}
            >
              <Icon name={direction.icon} size="sm" />
              <span className="save-name">{direction.name}</span>
              {direction.note && <span className="save-note">{direction.note}</span>}
              {split && <span className="save-split">已拆出 {split.says === null ? `${split.entries} 条` : `${split.says} 句`}</span>}
            </CheckRow>
          );
        })}
      </div>
      <p className="save-line" data-line="kept">
        你改过的内容和星标会保留
      </p>
      {plan?.note && (
        <p className="save-line" data-line="note">
          <Icon name="info" size="sm" />
          {plan.note}
        </p>
      )}
    </Sheet>
  );
}
