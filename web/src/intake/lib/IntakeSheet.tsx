// 进知识库的弹出窗口（第 34 张工单，新原型 入库.js；照知识库技能的入库步骤）：判断 → 你确认 → 编译 → 预览 → 入库。
// 从窗口顶上滑下来（parts 的 Sheet，宽的那种、一样高：换步骤时窗口不忽大忽小）；页头右边是三步的步骤条（做完的是绿色的勾）。
// - 一打开先问后台怎么判断（呼吸的点「正在按你的知识库规则判断」），回来是第 1 步（JudgeStep），底下「确认后 AI 才开始编译」「取消」「确认，开始编译」；
// - 第 2 步一边让后台编译、一边七行打勾（CompileStep），都好了进第 3 步；
// - 第 3 步是编好的条目的样子（kb 模块的 KbEntryView），底下「返回修改」「取消」「确认入库」。
// 一步一步走在 useFlow（flow.tsx）里；这里只把它摆进窗口。几条一起进是逐条处理（intakeStore），标题写着第几条。
// 关上的那一下里面还是刚才那一条（窗口滑上去时不变空）。
import { useRef } from 'react';
import type { Shell } from '../../bridge';
import { Sheet, StepBar } from '../../parts';
import { useFlow } from './flow';
import { closeIntake, useIntakeRun } from './intakeStore';
import './intake.css';

const STEPS = ['判断', '编译', '预览入库'] as const;

export interface IntakeSheetProps {
  shell: Shell;
  /** 去看刚入库的那一条 */
  onOpenEntry(id: number): void;
}

export function IntakeSheet({ shell, onOpenEntry }: IntakeSheetProps) {
  const run = useIntakeRun();
  const last = useRef(run);
  if (run) last.current = run;
  const shown = run ?? last.current;
  const flow = useFlow({ shell, run: shown, active: run !== null, onOpenEntry });
  const many = shown !== null && shown.items.length > 1;
  return (
    <Sheet
      open={run !== null}
      onClose={closeIntake}
      title={many ? `进知识库（第 ${shown.at + 1} 条，共 ${shown.items.length} 条）` : '进知识库'}
      width="wide"
      steps
      bodyClassName="ing"
      aside={<StepBar steps={STEPS} at={flow.at} />}
      foot={flow.foot}
    >
      {flow.body}
    </Sheet>
  );
}
