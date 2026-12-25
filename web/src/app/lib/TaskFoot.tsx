// 侧栏底部正在进行的任务（第 34 张工单，新原型 外壳.js 的 renderFoot、行为.js 的 tasksMenu）：有在做的才出现，一行一件，点开是明细和能做的事。
// 正在收拖进来的文件（电脑上的文件第 01 张，drop 的 useAdding）：「● 正在添加 1/3 · 42%」，点开能取消。
// 正在导出（媒体下载第 04 张，media-files 的 useExportJob）：「● 正在导出 3/10 条」「● 正在导出视频」，点开能取消；
// 现下 YouTube 视频（和先下的视频下载工具，YouTube这条线第 09 张）时后面写到几成：「● 正在导出 · 35%」，点开的那一行写在下什么。
// 从 HiGitHub 导入、导完以后一个个下说明书（GitHub这条线第 06 张，useMoving）：「● 正在下载说明书，还剩 N 个」，点开能暂停、继续。
// 补写 GitHub 项目的中文介绍（GitHub这条线第 08 张，useIntroJob）：「● 正在生成项目介绍，还剩 N 个」，点开能停；停住了写为什么、能重试。
// 重做 GitHub 项目的封面（GitHub这条线第 09 张，useCoverJob）：「● 正在重做封面」；没画成的「● N 个封面未能重做」，点开看为什么。
// 重新整理 GitHub 项目（GitHub这条线第 16 张，useReworkJob）：「● 正在重新整理项目，还剩 N 个」，点开能暂停、继续；样本好了写「待查看」，点开去设置里看。
// 知识库的拆解（save-to-library 的 useSplitTasks）：「● 正在拆解 N 条」「● 拆解已暂停」「● N 条拆解失败」，点开进进度窗口。
import type { ExportState, ExportStep, WindowShell } from '../../bridge';
import { useAdding } from '../../drop';
import { cancelExport, useExportJob } from '../../media-files';
import { openMenu, StatusDot, type MenuEntry } from '../../parts';
import { useSplitTasks } from '../../save-to-library';
import { useCoverJob } from './useCoverJob';
import { useIntroJob } from './useIntroJob';
import { useMoving } from './useMoving';
import { useReworkJob } from './useReworkJob';
import './taskFoot.css';

export function TaskFoot({ shell, openTab, openProject }: {
  shell: WindowShell;
  /** 去设置的一页 */
  openTab(tab: string): void;
  /** 打开一个 GitHub 项目 */
  openProject(id: number): void;
}) {
  const adding = useAdding();
  const exporting = useExportJob();
  const exportingNow = exporting?.phase === 'running' ? exporting : null;
  const split = useSplitTasks(shell, openTab);
  const moving = useMoving(shell, openTab);
  const intros = useIntroJob(shell, openTab);
  const covers = useCoverJob(shell, openProject);
  const rework = useReworkJob(shell, openTab);
  if (!exportingNow && !adding && !moving && !intros && !covers && !rework && !split.rows.length) return null;
  const addingText = adding && `正在添加${adding.total > 1 ? ` ${adding.done + 1}/${adding.total}` : ''} · ${Math.floor(adding.progress * 100)}%`;
  const exportText = exportingNow && exportLine(exportingNow, percent);
  const menu = (button: HTMLElement) => {
    const blocks: MenuEntry[][] = [
      adding ? [{ kind: 'heading', label: `正在添加「${adding.name}」` }, { label: '取消添加', icon: 'close', onSelect: () => shell.cancelAdding() }] : [],
      exportingNow
        ? [{ kind: 'heading', label: exportLine(exportingNow, stepText) }, { label: '取消导出', icon: 'close', onSelect: () => void cancelExport() }]
        : [],
      [...(moving?.menu ?? [])],
      [...(intros?.menu ?? [])],
      [...(rework?.menu ?? [])],
      [...(covers?.menu ?? [])],
      [...split.menu],
    ];
    // 一件一段，中间一条线
    openMenu(button, blocks.filter((block) => block.length > 0).flatMap((block, i): MenuEntry[] => (i ? [{ kind: 'separator' }, ...block] : block)));
  };
  return (
    <div className="sb-tasks">
      <button type="button" className="sb-task part-focus" aria-label="正在进行的任务：查看明细" onClick={(event) => menu(event.currentTarget)}>
        {addingText && (
          <span className="sb-task-row" data-task="adding">
            <StatusDot state="running" />
            {addingText}
          </span>
        )}
        {exportText && (
          <span className="sb-task-row" data-task="export">
            <StatusDot state="running" />
            {exportText}
          </span>
        )}
        {moving && (
          <span className="sb-task-row" data-task="moving">
            <StatusDot state={moving.state} />
            {moving.text}
          </span>
        )}
        {intros && (
          <span className="sb-task-row" data-task="intros">
            <StatusDot state={intros.state} />
            {intros.text}
          </span>
        )}
        {rework && (
          <span className="sb-task-row" data-task="rework">
            <StatusDot state={rework.state} />
            {rework.text}
          </span>
        )}
        {covers && (
          <span className="sb-task-row" data-task="covers">
            <StatusDot state={covers.state} />
            {covers.text}
          </span>
        )}
        {split.rows.map((row) => (
          <span key={row.text} className="sb-task-row" data-task="split">
            <StatusDot state={row.state} />
            {row.text}
          </span>
        ))}
      </button>
    </div>
  );
}

const percent = (step: ExportStep) => `${Math.floor(step.progress * 100)}%`;
/** 点开的那一行写在下什么、不写几成（菜单开着时不跟着变） */
const stepText = (step: ExportStep) =>
  step.what === 'tools' ? '下载视频下载工具' : step.what === 'convert' ? '转换视频格式' : '下载 YouTube 视频';

/** 导出那一行：导一个视频的一档、几条、一条；现下 YouTube 视频时后面接 how 写的那一截（到几成、在下什么） */
function exportLine(state: ExportState, how: (step: ExportStep) => string) {
  const base = state.format === 'video' ? '正在导出视频' : state.total > 1 ? `正在导出 ${state.done}/${state.total} 条` : '正在导出';
  return state.step ? `${base} · ${how(state.step)}` : base;
}
