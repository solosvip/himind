// 存到知识库的小窗：方向已经勾好，灰字一句为什么；点「开始」就关掉，进度到侧栏底下看。
// 开着自动读取时（知识库第 39 张），里头有没读过的多一行「读进知识树」，默认勾着：一个方向都不拆、只读也行。
// 详情最底下那颗「知识库」、右键、快捷键 L 都开它，选中几条能一起。知识库条目页的「重新拆解」也开它，只勾着那一个方向。
import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import type { WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Button, CheckRow, Sheet, showToast, StatusDot } from '../../parts';
import { sourceById } from '../../sources';
import { expectJobs } from './announce';
import { emptyChoice, isChecked, picked, suggest, toggle } from './choose';
import { needsSettings, settingsFor } from './progress';
import { closeSave, keyOf, saving, type Savable } from './saveStore';
import { usePlan } from './usePlan';
import { useSaveDirections } from './useSaveDirections';
import './saveSheet.css';

const titleOf = (item: Savable) => item.lead.split('\n')[0]?.trim() || '（无文字）';

export function SaveSheet({ shell, openSettings }: {
  shell: WindowShell;
  /** 去设置里的一页：选模型、开拆解方向 */
  openSettings(tab: string): void;
}) {
  const asking = useSyncExternalStore(saving.subscribe, saving.get);
  const items = asking?.items ?? null;
  // 收上去的那几帧还照原来的画
  const last = useRef(asking);
  if (asking) last.current = asking;
  const shown = last.current?.items ?? null;
  const only = last.current?.only;
  const directions = useSaveDirections(shell, shown !== null);
  const [choice, setChoice] = useState(emptyChoice);
  /** 勾没勾「读进知识树」 */
  const [reads, setReads] = useState(true);
  const [starting, setStarting] = useState(false);
  const [refused, setRefused] = useState<string | null>(null);
  /** 点过几回「重试」 */
  const [turn, setTurn] = useState(0);
  /** 这一回开出来过了：重新要方向的那一会儿窗口不收 */
  const opened = useRef<readonly Savable[] | null>(null);
  const { plan, error } = usePlan(shell, items, turn);

  useEffect(() => {
    if (!items) return;
    setChoice(emptyChoice);
    setReads(true);
    setStarting(false);
    setRefused(null);
  }, [items]);
  useEffect(() => {
    if (plan) setChoice((now) => suggest(now, only ? [only] : plan.checked));
  }, [plan]);

  const open = directions.list?.filter((one) => one.on) ?? [];
  const chosen = picked(choice, open);
  /** 里头没读过的几条；重新拆解一个方向时不提 */
  const unread = only ? 0 : (plan?.unread ?? 0);
  const reading = unread > 0 && reads;
  const none = directions.list !== undefined && !open.length && !unread;
  // 方向和默认勾哪几个都要到了才亮出来：打开以后窗口不自己长高
  if (items && !directions.loading && (plan !== null || error !== null)) opened.current = items;
  // 方向都没要到时只说这一句，别的原因先不提
  const why = directions.lost ? null : none ? '没有开启的拆解方向' : (plan?.cannot ?? null);
  /** 只读、不拆的，用不着拆解的模型：没选它也能开始 */
  const cannot = why && reading && !chosen.length && needsSettings(why) ? null : why;
  const start = async () => {
    if (!items) return;
    setStarting(true);
    setRefused(null);
    const keys = items.map((item) => keyOf(item)!);
    const read = reading ? await shell.study.act({ action: 'read', keys }) : null;
    const done = chosen.length && (!read || read.ok) ? await shell.extract.start(keys, chosen) : null;
    setStarting(false);
    const wrong = [read, done].find((one) => one && !one.ok);
    if (wrong && !wrong.ok) return setRefused(wrong.message);
    if (done?.ok) expectJobs(shell, done.value.jobs.map((job) => job.id));
    else showToast('已开始读取', { icon: null });
    closeSave();
  };
  const settings = () => {
    closeSave();
    openSettings(none ? '知识库' : settingsFor(cannot ?? ''));
  };

  if (!shown) return null;
  const one = shown.length === 1 ? shown[0]! : null;
  const failed = directions.lost ? `无法读取拆解方向：${directions.lost}` : (refused ?? error);
  const retry = () => {
    setTurn((now) => now + 1);
    directions.again();
  };
  return (
    <Sheet
      open={items !== null && opened.current === items}
      onClose={closeSave}
      title={only ? '重新拆解' : '存到知识库'}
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
          <Button onClick={closeSave}>取消</Button>
          <Button variant="primary" busy={starting} disabled={!plan || !!cannot || !(chosen.length || reading)} onClick={() => void start()}>
            开始
          </Button>
        </>
      }
    >
      <div className="save-item">
        {one ? <Icon name={sourceById(one.source)?.icon ?? 'book'} size="sm" /> : <Icon name="book" size="sm" />}
        <span className="save-item-name">{one ? titleOf(one) : `${shown.length} 条收藏`}</span>
      </div>
      <div className="save-list" role="group" aria-label="拆解方向">
        {unread > 0 && (
          <CheckRow className="save-row" data-direction="read" checked={reads} onChange={setReads}>
            <Icon name={directions.tree} size="sm" />
            <span className="save-name">读进知识树</span>
            {shown.length > 1 && <span className="save-split">{unread} 条未读取</span>}
          </CheckRow>
        )}
        {open.map((direction) => {
          const split = plan?.split.find((each) => each.direction === direction.id);
          return (
            <CheckRow
              key={direction.id}
              className="save-row"
              data-direction={direction.id}
              data-tip={direction.when}
              checked={isChecked(choice, direction.id)}
              onChange={(next) => setChoice((now) => toggle(now, direction.id, next))}
            >
              <Icon name={direction.icon} size="sm" />
              <span className="save-name">{direction.name}</span>
              {direction.note && <span className="save-note">{direction.note}</span>}
              {split && <span className="save-split">已拆出 {split.says === null ? `${split.entries} 条` : `${split.says} 句`}</span>}
            </CheckRow>
          );
        })}
      </div>
      {/* 这一行一开始就占着位置：「为什么」是后来才有的 */}
      <p className="save-line" data-line="why" aria-live="polite">
        {only ? (
          '你改过的内容和星标会保留'
        ) : plan?.thinking ? (
          <>
            <StatusDot state="running" />
            正在挑选方向
          </>
        ) : (
          plan?.why
        )}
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
