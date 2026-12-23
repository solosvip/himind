// 进知识库第 2 步「编译」（新原型 入库.js 的 compile）：一句「编译不是摘要」，下面七类内容一行一行打勾——
// 正在编的那一行是呼吸的点、字加粗，编完换成对勾（对勾和点放在同一个宽的格子里，字不往右跳），打勾那一下跳一下（celebrate）。
// 打勾只是让你看到在做什么：七行都勾完、后台也编好了，才进第 3 步。
import { useEffect, useRef, useState } from 'react';
import { Icon } from '../../icons';
import { celebrate, StatusDot } from '../../parts';

export const DIMS = ['操作', '理念', '洞察', '证据', '方法论', '行业趋势', '金句'] as const;
/** 一行勾一下隔多久 */
export const TICK_MS = 280;

export function CompileStep({ onTicked }: { onTicked(): void }) {
  const [at, setAt] = useState(0);
  const rows = useRef<(HTMLSpanElement | null)[]>([]);
  const ticked = useRef(onTicked);
  ticked.current = onTicked;
  useEffect(() => {
    if (at > DIMS.length) return;
    if (at > 0) celebrate(rows.current[at - 1]);
    const timer = window.setTimeout(() => (at === DIMS.length ? ticked.current() : setAt(at + 1)), TICK_MS);
    return () => clearTimeout(timer);
  }, [at]);
  return (
    <div className="ing-compile">
      <p>编译并非摘要：七类内容完整保留，读完此条目即无需查看原文。</p>
      {DIMS.map((dim, i) => (
        <div key={dim} className="ing-dim" data-state={i < at ? 'done' : i === at ? 'doing' : 'waiting'}>
          <span className="ing-dim-ic" ref={(el) => void (rows.current[i] = el)}>
            {i < at ? <Icon name="check" size="md" /> : <StatusDot state={i === at ? 'running' : 'waiting'} />}
          </span>
          {dim}
        </div>
      ))}
    </div>
  );
}
