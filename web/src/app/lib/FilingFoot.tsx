// 侧栏底部「● N 条自动分类失败」（快速决策和技能第 12 张）：后台试了几回都没问通、不再自己试的那几条。收藏本身好好的，只是没分类。
// 和「抓取失败」同一块地方、同一个样子（TaskFoot）：点开写为什么、列出是哪几条（点一条去打开它），能全部重试、去设置里换模型。没有失败的就不出现。
// 一进来问一回；后台说哪条变了、重新连上时再问。
import { useEffect, useState } from 'react';
import type { Item, Shell, StuckFilings } from '../../bridge';
import { openMenu, showToast, StatusDot } from '../../parts';
import { sourceById } from '../../sources';
import './taskFoot.css';

export function FilingFoot({ shell, open, pickModel }: { shell: Shell; open(item: Item): void; pickModel(): void }) {
  const [stuck, setStuck] = useState<StuckFilings | null>(null);
  useEffect(() => {
    let turn = 0;
    const ask = () => {
      const mine = ++turn;
      void shell.filing.stuck().then((result) => mine === turn && result.ok && setStuck(result.value));
    };
    ask();
    const off = shell.subscribe((event) => {
      if (event.type === 'changed' || (event.type === 'agent' && event.online)) ask();
    });
    return () => {
      turn = -1;
      off();
    };
  }, [shell]);
  if (!stuck?.items.length) return null;

  const { items, problem } = stuck;
  const retry = () =>
    void shell.filing.retry().then((result) => {
      if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，未能重试' : result.message, { icon: 'alert' });
      setStuck(null);
      showToast('正在重新分类', { icon: 'retry' });
    });
  const menu = (button: HTMLElement) =>
    openMenu(button, [
      { kind: 'heading', label: problem },
      ...items.map((item) => {
        const source = sourceById(item.source);
        return { label: item.lead.split('\n')[0]?.trim() || '（无文字）', icon: source?.icon, detail: item.authorName || source?.name, onSelect: () => open(item) };
      }),
      { kind: 'separator' },
      { label: items.length > 1 ? `全部重试（${items.length} 条）` : '重试', icon: 'retry', onSelect: retry },
      { label: 'AI 功能设置', icon: 'gear', onSelect: pickModel },
    ]);
  return (
    <div className="sb-tasks" data-filing="">
      <button type="button" className="sb-task part-focus" aria-haspopup="menu" onClick={(event) => menu(event.currentTarget)}>
        <span className="sb-task-row">
          <StatusDot state="failed" />
          {`${items.length} 条自动分类失败`}
        </span>
      </button>
    </div>
  );
}
