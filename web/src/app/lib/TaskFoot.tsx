// 侧栏底部正在进行的任务（第 34 张工单，新原型 外壳.js 的 renderFoot、行为.js 的 tasksMenu）：有在整理、抓取失败的才出现，一行一件——
// 「● AI 正在整理 N 条」（呼吸的点）、「● N 条抓取失败」（红点）。点开列出是哪几条（点一条去它那个来源打开它）；
// 失败的能直接在这里重新抓取（「全部重新抓取（N 条）」），抓完说一声；最下面去设置里的「本地处理」。
// 跟着知识库藏着（Shell.later）；后台说哪条变了、重新连上时再问一次是哪几条。
// 知识库的拆解（save-to-library 的 useSplitTasks）：「● 正在拆解 N 条」「● 拆解已暂停」「● N 条拆解失败」，点开进进度窗口。
// 正在导出（媒体下载第 04 张，media-files 的 useExportJob）也在这里一行：「● 正在导出 3/10 条」「● 正在导出视频」，点开能取消；
// 它不跟着知识库藏。现下 YouTube 视频（和先下的 YouTube 工具，YouTube这条线第 09 张）时后面写到几成：「● 正在导出 · 35%」，点开的那一行写在下什么。
// 正在收拖进来的文件（电脑上的文件第 01 张，drop 的 useAdding）也在这里一行：「● 正在添加 1/3 · 42%」，点开能取消。
import { useEffect, useState } from 'react';
import type { ExportState, ExportStep, Item, Shell, Tasks, WindowShell } from '../../bridge';
import { useAdding } from '../../drop';
import { cancelExport, useExportJob } from '../../media-files';
import { navGo, reachItem, SETTINGS } from '../../nav';
import { openMenu, StatusDot, type MenuEntry } from '../../parts';
import { useSplitTasks } from '../../save-to-library';
import { sourceById } from '../../sources';
import { retryItems } from './retry';
import './taskFoot.css';

export function useTasks(shell: Shell): Tasks | null {
  const [tasks, setTasks] = useState<Tasks | null>(null);
  useEffect(() => {
    if (!shell.later) return;
    let alive = true;
    let asked = 0;
    const ask = () => {
      const mine = ++asked;
      void shell.tasks().then((result) => alive && mine === asked && result.ok && setTasks(result.value));
    };
    ask();
    const off = shell.subscribe((event) => {
      if (event.type === 'changed' || (event.type === 'agent' && event.online)) ask();
    });
    return () => {
      alive = false;
      off();
    };
  }, [shell]);
  return tasks;
}

const firstLine = (item: Item) => item.lead.split('\n')[0]?.trim() || '（无文字）';

export function TaskFoot({ shell, tasks, reach, openTab }: {
  shell: WindowShell;
  tasks: Tasks | null;
  reach(page: string, id: number): void;
  /** 去设置的一页 */
  openTab(tab: string): void;
}) {
  const adding = useAdding();
  const exporting = useExportJob();
  const exportingNow = exporting?.phase === 'running' ? exporting : null;
  const { running, failed } = tasks ?? { running: [], failed: [] };
  const split = useSplitTasks(shell, openTab);
  if (!running.length && !failed.length && !exportingNow && !adding && !split.rows.length) return null;
  const addingText = adding && `正在添加${adding.total > 1 ? ` ${adding.done + 1}/${adding.total}` : ''} · ${Math.floor(adding.progress * 100)}%`;
  const exportText = exportingNow && exportLine(exportingNow, percent);
  const exportHead = exportingNow && exportLine(exportingNow, stepText);
  const open = (item: Item) => reachItem(reach, item.source, item.id);
  const row = (item: Item, what: string): MenuEntry => {
    const source = sourceById(item.source);
    return { label: firstLine(item), icon: source?.icon, detail: `${source?.name ?? item.source} · ${what}`, onSelect: () => open(item) };
  };
  const retry = (items: readonly Item[]) => retryItems(shell, items);
  const menu = (button: HTMLElement) =>
    openMenu(button, [
      ...(adding
        ? [
            { kind: 'heading' as const, label: `正在添加「${adding.name}」` },
            { label: '取消添加', icon: 'close' as const, onSelect: () => shell.cancelAdding() },
          ]
        : []),
      ...(adding && (exportHead || running.length || failed.length) ? [{ kind: 'separator' as const }] : []),
      ...(exportHead ? [{ kind: 'heading' as const, label: exportHead }, { label: '取消导出', icon: 'close' as const, onSelect: () => void cancelExport() }] : []),
      ...(exportText && (running.length || failed.length) ? [{ kind: 'separator' as const }] : []),
      ...(running.length ? [{ kind: 'heading' as const, label: `AI 正在整理 ${running.length} 条` }, ...running.map((one) => row(one, '正在整理'))] : []),
      ...(failed.length
        ? [
            { kind: 'heading' as const, label: `${failed.length} 条抓取失败` },
            ...failed.map((one) => row(one, '评论区抓取失败')),
            { label: failed.length > 1 ? `全部重新抓取（${failed.length} 条）` : '重新抓取', icon: 'retry' as const, onSelect: () => retry(failed) },
          ]
        : []),
      ...(running.length || failed.length
        ? [
            { kind: 'separator' as const },
            { label: '本地处理设置', icon: 'gear' as const, onSelect: () => navGo({ source: SETTINGS, path: ['AI 功能', '处理进度'] }, { root: true }) },
          ]
        : []),
      ...(split.menu.length && (adding || exportHead || running.length || failed.length) ? [{ kind: 'separator' as const }] : []),
      ...split.menu,
    ]);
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
        {running.length > 0 && (
          <span className="sb-task-row">
            <StatusDot state="running" />
            {`AI 正在整理 ${running.length} 条`}
          </span>
        )}
        {failed.length > 0 && (
          <span className="sb-task-row">
            <StatusDot state="failed" />
            {`${failed.length} 条抓取失败`}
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
  step.what === 'tools' ? '下载 YouTube 工具' : step.what === 'convert' ? '转换视频格式' : '下载 YouTube 视频';

/** 导出那一行：导一个视频的一档、几条、一条；现下 YouTube 视频时后面接 how 写的那一截（到几成、在下什么） */
function exportLine(state: ExportState, how: (step: ExportStep) => string) {
  const base = state.format === 'video' ? '正在导出视频' : state.total > 1 ? `正在导出 ${state.done}/${state.total} 条` : '正在导出';
  return state.step ? `${base} · ${how(state.step)}` : base;
}
