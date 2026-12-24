// 侧栏底部从 HiGitHub 导入的那一行（GitHub这条线第 06 张，TaskFoot 用）：正在导时写到第几个，导完写说明书还剩几个，能暂停、继续。
// 一进来问一回（开始导在设置里点，从设置回来侧栏是重新画的）、后台重新连上时再问；有活时隔三秒问一次，没活不问。
import { useEffect, useState } from 'react';
import type { HiGitHubImport, WindowShell } from '../../bridge';
import { showToast, type DotState, type MenuEntry } from '../../parts';
import { countText, nextTimeText } from '../../shared';

const POLL_MS = 3000;

export interface Moving {
  state: DotState;
  text: string;
  menu: readonly MenuEntry[];
}

export function useMoving(shell: WindowShell, openTab: (tab: string) => void): Moving | null {
  const [now, setNow] = useState<HiGitHubImport | null>(null);
  const active = now?.phase === 'running' || !!now?.left;
  useEffect(() => {
    let live = true;
    const ask = () => void shell.higithub.read().then((result) => live && result.ok && setNow(result.value));
    ask();
    const off = shell.subscribe((event) => {
      if (event.type === 'agent' && event.online) ask();
    });
    return () => {
      live = false;
      off();
    };
  }, [shell]);
  useEffect(() => {
    if (!active) return;
    let live = true;
    const timer = setInterval(() => {
      if (document.visibilityState === 'visible') void shell.higithub.read().then((result) => live && result.ok && setNow(result.value));
    }, POLL_MS);
    return () => {
      live = false;
      clearInterval(timer);
    };
  }, [shell, active]);
  if (!now || !active) return null;

  const settings: MenuEntry = { label: 'GitHub 星标设置', icon: 'gear', onSelect: () => openTab('GitHub 星标') };
  if (now.phase === 'running') {
    const text = `正在导入 GitHub 项目 ${countText(now.done, ' ')}/${countText(now.total, ' ')}`;
    return { state: 'running', text, menu: [{ kind: 'heading', label: '正在从 HiGitHub 导入' }, settings] };
  }
  const rest = `还剩 ${countText(now.left, ' ')} 个`;
  const turn = (action: 'pause' | 'resume') =>
    void shell.higithub.readmes(action).then((result) => {
      if (result.ok) setNow(result.value);
      else showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
    });
  const heading = now.paused ? '点开的项目仍会下载说明书'
    : now.held ? `${now.held}，${now.until ? `${nextTimeText(now.until, new Date())} ` : '稍后'}自动继续` : '逐个从 GitHub 下载，点开的项目优先';
  return {
    state: now.paused || now.held ? 'waiting' : 'running',
    text: now.paused ? `说明书下载已暂停，${rest}` : now.held ? `说明书等待下载，${rest}` : `正在下载说明书，${rest}`,
    menu: [
      { kind: 'heading', label: heading },
      now.paused ? { label: '继续下载', icon: 'play', onSelect: () => turn('resume') } : { label: '暂停下载', icon: 'pause', onSelect: () => turn('pause') },
      settings,
    ],
  };
}
