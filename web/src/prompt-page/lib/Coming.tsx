// 正在来的一条占的那一格：封面往上抬一截，露出走到哪了。好了原处换成真的那几条，没有的悄悄拿走。
import { Picture } from '../../parts';
import type { ComingItem } from '../../prompts';

const PHASE = { waiting: '等待整理', downloading: '正在下载图片', finding: '正在找出提示词', failed: '整理失败' } as const;

export function Coming({ one: { phase, problem, cover } }: { one: ComingItem }) {
  const said = problem ?? PHASE[phase];
  return (
    <div className="prompt-pic" data-up="name" data-coming="">
      <span className="prompt-back">
        <span className="prompt-foot">
          <b title={problem ?? undefined}>{said}</b>
        </span>
      </span>
      <span className="prompt-face">{cover && <Picture src={cover.src} data-on="" />}</span>
    </div>
  );
}
