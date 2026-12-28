// 更新记录：每一回做了什么，停上去能撤这一回。
import type { Topic } from '../../bridge';
import { showToast } from '../../parts';
import { dateText, fullTimeText } from '../../shared';
import { HEADS } from './outline';
import type { Run } from './useChange';

export function History({ turns, now, run }: { turns: Topic['history']; now: Date; run: Run }) {
  const undo = async (turn: string) => {
    const done = await run({ op: 'undo', turn });
    if (!done.ok) return;
    const kept = done.value.kept ?? [];
    showToast(kept.length ? `已撤回；后来又改过的没有退：${kept.join('、')}` : '已撤回', { icon: null });
  };
  return (
    <>
      <h2 data-head="history">{HEADS.history}</h2>
      <ol className="tp-history">
        {turns.map((turn) => (
          <li key={turn.turn}>
            <time title={fullTimeText(new Date(turn.at))}>{dateText(new Date(turn.at), now)}</time>
            <div>{turn.text}</div>
            <button type="button" className="tp-undo part-focus" onClick={() => void undo(turn.turn)}>
              撤回
            </button>
          </li>
        ))}
      </ol>
    </>
  );
}
