// 「整理备份」的弹出窗口（备份整理第 04 张，照用户点过头的小样）：三步，选择（PickStep）→ 确认 → 整理（后两步一个布局，ConfirmStep）。
// 窗口定一个高，换步时按钮不跳。打开时向后台要四类差异（不用连着备份位置）；点「开始整理」才把这一回改了的记给后台，立即删除的再叫它马上删，
// 之后每秒要一回备份的样子看做到哪了（progress.ts），恢复做完重新列一回，写出每一条成没成（恢复那一行几条没成也照列出来的算）。
// 没整理完就关上，再打开还是关上时的样子（选好的不白选，正在整理的接着看进度）；整理完了再打开才重新开始：
// 本机异常的默认「从备份恢复」，仅在备份的一条都不替用户定。
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { Backup, BackupRunning, WindowShell } from '../../bridge';
import { Button, EmptyState, Sheet, showToast, StepBar } from '../../parts';
import { ConfirmStep } from './ConfirmStep';
import { decisionsOf, failedAfter, isEmpty, KINDS, leavingFailed, planOf, startEdits, toDifference, type Difference, type Edits } from './model';
import { PickStep } from './PickStep';
import { progressOf, startedFrom, type DropWhen, type Started } from './progress';
import type { Place } from './runTexts';
import { keepText, planText, type PlaceNames } from './texts';
import './tidy.css';

const STEPS = ['选择', '确认', '整理'] as const;
/** 整理时多久要一回备份的样子（毫秒） */
const POLL = 1000;

export interface TidySheetProps {
  open: boolean;
  shell: WindowShell;
  /** 备份的样子（备份位置叫什么、连着没有；整理时做到哪了也照它算） */
  backup: Backup | null;
  /** 后台回了新的备份样子（记决定、整理时每秒一回），备份页跟着改 */
  onBackup(next: Backup): void;
  onClose(): void;
  now?: Date;
}

export function TidySheet(props: TidySheetProps) {
  // 整理完、关上以后再打开，是新的一回
  const [round, setRound] = useState(0);
  const [over, setOver] = useState(false);
  const [wasOpen, setWasOpen] = useState(props.open);
  if (wasOpen !== props.open) {
    setWasOpen(props.open);
    if (props.open && over) {
      setRound(round + 1);
      setOver(false);
    }
  }
  const onOver = useCallback(() => setOver(true), []);
  return <Body key={round} {...props} onOver={onOver} />;
}

type Loaded = { state: 'loading' } | { state: 'error'; message: string } | { state: 'ready'; differences: Difference[] };

/** 四类都列出来；有一类没读到就算没读到 */
async function loadAll(shell: WindowShell): Promise<Loaded> {
  const lists = await Promise.all(KINDS.map((kind) => shell.backup.tidy.list(kind)));
  const failed = lists.find((one) => !one.ok);
  if (failed && !failed.ok) return { state: 'error', message: failed.message };
  return { state: 'ready', differences: lists.flatMap((one) => (one.ok ? one.value.map(toDifference) : [])) };
}

function Body({ open, shell, backup, onBackup, onClose, now = new Date(), onOver }: TidySheetProps & { onOver(): void }) {
  const [loaded, setLoaded] = useState<Loaded>({ state: 'loading' });
  const [edits, setEdits] = useState<Edits | null>(null);
  const [at, setAt] = useState(0);
  const [when, setWhen] = useState<DropWhen>('later');
  const [sending, setSending] = useState(false);
  const [started, setStarted] = useState<{ started: Started; backup: Backup } | null>(null);
  const seen = useRef(new Set<BackupRunning['phase']>());
  const [after, setAfter] = useState<ReadonlyMap<string, Difference> | null>(null);

  // 打开的那一下、还在选的时候重新列一回（关上的这段时间后台可能做完了几条）；换步、已经点了开始的不重列
  const picking = at === 0;
  const reload = useCallback(() => {
    void loadAll(shell).then((next) => {
      setLoaded((now) => (next.state === 'error' && now.state === 'ready' ? now : next));
      if (next.state === 'ready') setEdits((had) => had ?? startEdits(next.differences));
    });
  }, [shell]);
  const pickingNow = useRef(picking);
  pickingNow.current = picking;
  useEffect(() => {
    if (open && pickingNow.current) reload();
  }, [open, reload]);

  const differences = useMemo(() => (loaded.state === 'ready' ? loaded.differences : []), [loaded]);
  const plan = planOf(differences, edits ?? new Map());
  const outcome = after && edits ? failedAfter(differences, edits, after) : null;
  // 照备份页手里的那份算（这里每秒要的、备份页自己要的都在里面）：备份页上等着删的那一行没了，这里同时算做完，关着时也一样
  const progress = started ? progressOf(started.started, backup ?? started.backup, seen.current, outcome) : null;
  const done = progress?.done ?? false;

  // 整理时每秒要一回备份的样子，做完就停
  useEffect(() => {
    if (!started || done) return;
    const timer = setInterval(() => {
      void shell.backup.state().then((reply) => {
        if (!reply.ok) return;
        if (reply.value.running) seen.current.add(reply.value.running.phase);
        onBackup(reply.value);
      });
    }, POLL);
    return () => clearInterval(timer);
  }, [started, done, shell, onBackup]);

  // 恢复做完就重新列要决定的两类：还在、带着原因的是没恢复成的（不等删除：删不掉的要过一会儿再来，没恢复成的这会儿就该写出来）
  const restoreOver = progress?.restore.state === 'done' || progress?.restore.state === 'failed';
  useEffect(() => {
    if (!restoreOver || after) return;
    void Promise.all([shell.backup.tidy.list('only'), shell.backup.tidy.list('broken')]).then((lists) => {
      const left = lists.flatMap((one) => (one.ok ? one.value.map(toDifference) : []));
      setAfter(new Map(left.map((one) => [one.key, one])));
    });
  }, [restoreOver, after, shell]);
  // 都做完了：关上再打开是新的一回
  useEffect(() => {
    if (done) onOver();
  }, [done, onOver]);

  const start = async () => {
    if (!edits) return;
    setSending(true);
    // 记决定以前的样子：几条没恢复成照它数，记决定那一下就被拒的（整条收藏放不回去）才算得出是这一回没成的
    const before = await shell.backup.state();
    const decisions = decisionsOf(differences, edits);
    const decided = await shell.backup.tidy.decide(decisions);
    let reply = decided;
    // 立即删的只是这一回定了删的（以前就定了删、这回又点了一下的不在清单上，不跟着马上删）
    const folders = decisions.filter((one) => one.choice === 'delete').map((one) => one.folder);
    if (decided.ok && when === 'now' && folders.length) reply = await shell.backup.tidy.erase(folders);
    setSending(false);
    if (!reply.ok) {
      showToast(`未能开始整理：${reply.message}`, { icon: 'alert' });
      return;
    }
    onBackup(reply.value);
    if (reply.value.running) seen.current.add(reply.value.running.phase);
    const counted = { restore: plan.restore.count, erase: plan.delete.count, when };
    setStarted({ started: startedFrom(counted, reply.value, before.ok ? before.value : null, leavingFailed(differences, edits)), backup: reply.value });
    setAt(2);
  };

  const places: Place[] = (backup?.destinations ?? []).map((one) => ({ name: one.name, reachable: one.reachable, added: one.lastAdded }));
  const names: PlaceNames = new Map((backup?.destinations ?? []).map((one) => [one.id, one.name]));
  const foot =
    at === 0 ? (
      <>
        <span className="sheet-note">{loaded.state === 'ready' ? planText(plan) : ''}</span>
        <Button onClick={onClose}>取消</Button>
        <Button variant="primary" disabled={isEmpty(plan)} onClick={() => setAt(1)}>
          下一步
        </Button>
      </>
    ) : at === 1 ? (
      <>
        <span className="sheet-note">{keepText(plan)}</span>
        <Button disabled={sending} onClick={() => setAt(0)}>
          返回修改
        </Button>
        <Button variant="primary" busy={sending} onClick={() => void start()}>
          开始整理
        </Button>
      </>
    ) : (
      <>
        <span className="sheet-note">{done ? '整理完成' : '关闭窗口后，整理将在后台继续'}</span>
        <Button variant={done ? 'primary' : 'secondary'} onClick={onClose}>
          {done ? '完成' : '关闭'}
        </Button>
      </>
    );
  return (
    <Sheet open={open} onClose={onClose} title="整理备份" width="wide" steps bodyClassName="tidy" aside={<StepBar steps={STEPS} at={at} done={done} />} foot={foot}>
      {loaded.state === 'loading' && <EmptyState icon="cloud" title="正在读取备份与本机的差异" />}
      {loaded.state === 'error' && (
        <EmptyState icon="alert" title="无法读取备份与本机的差异" note={loaded.message}>
          <Button size="sm" onClick={reload}>
            重试
          </Button>
        </EmptyState>
      )}
      {loaded.state === 'ready' && edits && at === 0 && <PickStep differences={differences} edits={edits} onEdits={setEdits} now={now} names={names} />}
      {loaded.state === 'ready' && edits && at > 0 && (
        <ConfirmStep
          differences={differences}
          edits={edits}
          plan={plan}
          places={places}
          when={when}
          onWhen={setWhen}
          progress={progress}
          after={after}
          now={now}
          names={names}
        />
      )}
    </Sheet>
  );
}
