// 侧栏底部、齿轮上面的几块（外壳交给侧栏的 tasks）：「开始使用」、自动分类失败的、正在进行的任务。没有的那块不出现。
import type { WindowShell } from '../../bridge';
import { FilingFoot } from './FilingFoot';
import { reachItem } from '../../nav';
import { StartFoot } from './StartFoot';
import { TaskFoot, useTasks } from './TaskFoot';

interface SideFootProps {
  shell: WindowShell;
  advanced: boolean;
  reach(page: string, id: number): void;
  /** 去设置的「模型」 */
  pickModel(): void;
  /** 去设置的一页（拆解停住时照原因挑） */
  openTab(tab: string): void;
}

export function SideFoot({ shell, advanced, reach, pickModel, openTab }: SideFootProps) {
  const tasks = useTasks(shell);
  return (
    <>
      <StartFoot shell={shell} advanced={advanced} />
      <FilingFoot shell={shell} open={(item) => reachItem(reach, item.source, item.id)} pickModel={pickModel} />
      <TaskFoot shell={shell} tasks={tasks} reach={reach} openTab={openTab} />
    </>
  );
}
