// 侧栏下面的「开始使用」清单（第 1 段第 36 张第二件，推特这条线第 22 张定的样子）：第一次打开只问资料库放哪，别的列在这里，做一件打一个勾。
// 样子和底部正在进行的任务一样是浅灰的一块：「开始使用」、做完了几件（2/6）；点开是一张菜单，一件一行（每一件见 startSteps.ts）：
// 做完的换成勾、写「好了」，没做的是那一页设置的图标、下面写做了有什么用；点一件去设置里那一页。最下面「关闭清单」（记在资料库里，提示条上能撤销）。
// 导入旧推文只给少数人用（待定第 37 张）：设置里的「高级」露着才列它，点了去「高级」；平常清单少这一件、数也不算它。
// 做没做后台照资料库里记着的算：一出来（从设置回来时侧栏换回来也算）、后台重新连上、窗口回到前台、点开菜单时再问一回。关掉了、后台没开就不出这一块。
import { useEffect, useState } from 'react';
import type { StartState, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { openMenu, showToast, type MenuEntry } from '../../parts';
import { settingsTab } from '../../settings';
import { navGo } from '../../nav';
import { START_STEPS } from './startSteps';
import './taskFoot.css';
import './startFoot.css';

/** 列哪几件：「高级」藏着时不列导入旧推文 */
const listed = (now: StartState, advanced: boolean) => now.items.filter((item) => advanced || item.key !== 'old_tweets');

export function StartFoot({ shell, advanced }: { shell: WindowShell; advanced: boolean }) {
  const [state, setState] = useState<StartState | null>(null);
  useEffect(() => {
    let alive = true;
    let asked = 0;
    const ask = () => {
      const mine = ++asked;
      void shell.start.read().then((result) => alive && mine === asked && setState(result.ok ? result.value : null));
    };
    ask();
    const off = shell.subscribe((event) => {
      if ((event.type === 'agent' && event.online) || (event.type === 'active' && event.active)) ask();
    });
    return () => {
      alive = false;
      off();
    };
  }, [shell]);
  if (!state || state.hidden) return null;

  const setHidden = async (hidden: boolean) => {
    const result = await shell.start.setHidden(hidden);
    if (!result.ok) return showToast(`${hidden ? '关闭' : '打开'}「开始使用」失败：${result.message}`, { icon: 'alert' });
    setState(result.value);
    if (hidden) showToast('已关闭「开始使用」', { icon: 'check', actions: [{ label: '撤销', onClick: () => void setHidden(false) }] });
  };
  const entries = (now: StartState): MenuEntry[] => {
    const items = listed(now, advanced);
    const left = items.filter((item) => !item.done).length;
    return [
      { kind: 'heading', label: left ? `还有 ${left} 项未完成` : '已全部完成' },
      ...items.map(({ key, done }): MenuEntry => {
        const step = START_STEPS[key];
        const go = () => navGo(settingsTab(step.tab, shell.later), { root: true });
        return { label: step.label, icon: done ? 'checkCircle' : step.icon, detail: done ? '已完成' : step.why, onSelect: go };
      }),
      { kind: 'separator' },
      { label: '关闭清单', icon: 'close', onSelect: () => void setHidden(true) },
    ];
  };
  // 点开时再问一回：在设置里下好了模型、导完了旧推文，回来不用等下一回就是勾上的
  const menu = async (button: HTMLElement) => {
    const result = await shell.start.read();
    const now = result.ok ? result.value : state;
    if (result.ok) setState(now);
    if (!now.hidden) openMenu(button, entries(now));
  };

  const items = listed(state, advanced);
  const done = items.filter((item) => item.done).length;
  return (
    <div className="sb-tasks" data-start="">
      <button type="button" className="sb-task part-focus" aria-haspopup="menu" aria-label={`开始使用：已完成 ${done} 项，共 ${items.length} 项`} onClick={(event) => void menu(event.currentTarget)}>
        <span className="sb-task-row">
          <Icon name="checkCircle" size="md" />
          开始使用
          <span className="sb-task-count">{`${done}/${items.length}`}</span>
        </span>
      </button>
    </div>
  );
}
