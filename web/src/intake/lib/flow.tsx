// 进知识库一条从判断到入库（第 34 张工单，新原型 入库.js 的 loading、judge、compile、preview）：IntakeSheet 照它摆窗口里的内容和底下那一排按钮。
// 换了一条（intakeStore 的 turn、at 变了）从头来；前一条还没回来的回话不算数。
// 入完库留在原处、不跳走：提示条「已入库到「分类」」带「撤销」「查看」，⌘Z 也撤得了（undo 模块记一步），撤了提示条跟着走；行上的「进知识库」按钮跳一下。
// 后台出错就说为什么；判断过了的能退回第 1 步改了再来。
import { useEffect, useRef, useState, type ReactNode } from 'react';
import type { KbFull, KbPlan, Shell } from '../../bridge';
import { KbEntryView, useKb } from '../../kb';
import { Button, celebrate, EmptyState, showToast, StatusDot } from '../../parts';
import { recordUndo, undoFromToast } from '../../undo';
import { CompileStep } from './CompileStep';
import { closeIntake, nextIntake, type IntakeRun } from './intakeStore';
import { JudgeStep } from './JudgeStep';

type Phase =
  | { step: 'judging' }
  | { step: 'judge'; plan: KbPlan }
  | { step: 'compile'; plan: KbPlan; draft: KbFull | null; ticked: boolean }
  | { step: 'preview'; plan: KbPlan; draft: KbFull }
  | { step: 'failed'; message: string; plan: KbPlan | null };

const JUDGING: Phase = { step: 'judging' };

export interface Flow {
  /** 步骤条上在第几步（从 0 数） */
  at: number;
  body: ReactNode;
  foot: ReactNode;
}

export function useFlow({ shell, run, active, onOpenEntry }: { shell: Shell; run: IntakeRun | null; active: boolean; onOpenEntry(id: number): void }): Flow {
  const { kb } = useKb(shell);
  const item = run?.items[run.at];
  const key = run ? `${run.turn}-${run.at}` : '';
  const [state, setState] = useState<{ key: string; phase: Phase }>({ key, phase: JUDGING });
  const [adding, setAdding] = useState(false);
  const phase = state.key === key ? state.phase : JUDGING;
  const here = useRef(key);
  here.current = key;
  /** 改这一条的步骤；换了一条以后才回来的不算 */
  const set = (mine: string, next: Phase | ((now: Phase) => Phase)) =>
    setState((was) => {
      if (mine !== here.current) return was;
      const now = was.key === mine ? was.phase : JUDGING;
      return { key: mine, phase: typeof next === 'function' ? next(now) : next };
    });

  useEffect(() => {
    if (!active || !item) return;
    const mine = key;
    void shell.kb.judge(item.id).then((result) => set(mine, result.ok ? { step: 'judge', plan: result.value } : { step: 'failed', message: result.message, plan: null }));
    // 一条只判断一次：key 变了才再判断
  }, [active, key]);

  const compile = (plan: KbPlan) => {
    if (!item) return;
    const mine = key;
    set(mine, { step: 'compile', plan, draft: null, ticked: false });
    void shell.kb.compile(item.id, plan).then((result) =>
      set(mine, (now) => {
        if (now.step !== 'compile' || now.plan !== plan) return now;
        if (!result.ok) return { step: 'failed', message: result.message, plan };
        return now.ticked ? { step: 'preview', plan, draft: result.value } : { ...now, draft: result.value };
      }),
    );
  };
  const ticked = () => set(key, (now) => (now.step !== 'compile' ? now : now.draft ? { step: 'preview', plan: now.plan, draft: now.draft } : { ...now, ticked: true }));

  const add = async (plan: KbPlan) => {
    if (!item) return;
    const mine = key;
    setAdding(true);
    const result = await shell.kb.add(item.id, plan);
    setAdding(false);
    if (!result.ok) return set(mine, { step: 'failed', message: result.message, plan });
    // 撤了（⌘Z 或提示条的「撤销」）这条提示条跟着走：留着的话「查看」去的是已经没了的条目
    let toast: { close(): void } | undefined;
    const entry = recordUndo({ label: `进知识库「${plan.title}」`, items: [item.id], steps: [result.value.undo], after: () => toast?.close() });
    nextIntake();
    celebrate(document.querySelector(`.list-pane [data-item-id="${item.id}"] [data-act="kb"]`) ?? document.querySelector('.sb-nav [data-kb] .nav-row-lead'));
    toast = showToast(`已入库到「${plan.dir}」`, {
      icon: 'book',
      actions: [...(entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : []), { label: '查看', onClick: () => onOpenEntry(result.value.entry) }],
    });
  };

  const back = (plan: KbPlan) => set(key, { step: 'judge', plan });
  const cancel = <Button onClick={closeIntake}>取消</Button>;
  const at = phase.step === 'judging' || phase.step === 'judge' ? 0 : phase.step === 'compile' ? 1 : phase.step === 'preview' ? 2 : phase.plan ? 1 : 0;

  const body = (
    // 换一步时整块换掉、从右边滑进来；同一步里改选项还是这一块，原地换
    <div key={phase.step} className="sheet-stage ing-stage" data-step={phase.step}>
      {phase.step === 'judging' && (
        <div className="ing-wait" role="status">
          <StatusDot state="running" />
          <div>
            <b>正在按你的知识库规则判断</b>
            <div>条目类型、分类、标签、重复条目、相关条目</div>
          </div>
        </div>
      )}
      {phase.step === 'judge' && kb && <JudgeStep kb={kb} plan={phase.plan} onChange={(plan) => set(key, { step: 'judge', plan })} />}
      {phase.step === 'compile' && <CompileStep onTicked={ticked} />}
      {phase.step === 'preview' && (
        <div className="ing-preview">
          <KbEntryView shell={shell} entry={phase.draft} kb={kb} preview />
        </div>
      )}
      {phase.step === 'failed' && <EmptyState icon="alert" title="这一步未完成" note={phase.message} />}
    </div>
  );

  const foot =
    phase.step === 'judge' ? (
      <>
        <span className="sheet-note">确认后 AI 开始编译</span>
        {cancel}
        <Button variant="primary" onClick={() => compile(phase.plan)}>
          确认并编译
        </Button>
      </>
    ) : phase.step === 'preview' ? (
      <>
        <Button onClick={() => back(phase.plan)}>返回修改</Button>
        <span className="sheet-gap" />
        {cancel}
        <Button variant="primary" busy={adding} onClick={() => void add(phase.plan)}>
          确认入库
        </Button>
      </>
    ) : phase.step === 'failed' && phase.plan ? (
      <>
        <Button onClick={() => back(phase.plan!)}>返回修改</Button>
        <span className="sheet-gap" />
        {cancel}
      </>
    ) : (
      <>
        <span className="sheet-note">{phase.step === 'compile' ? '正在编译' : ''}</span>
        {cancel}
      </>
    );

  return { at, body, foot };
}
