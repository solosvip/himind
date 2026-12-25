// 重做封面到哪了（GitHub这条线第 09 张），一直写在封面上，不用指着：正在画的在右下角、「重做封面」原来那里，写着过了几秒；
// 没画成的底下一条，写后台说的原因，能重试（还要花一张的钱，写着多少）、能收起来；
// 等太久、网断了没拿到的，那边多半已经画好，按钮是「继续获取」，不重新下单，也就不写钱。原来的封面都不动。
import type { Redraw } from '../../bridge';
import { Icon } from '../../icons';
import { StatusDot, useSeconds } from '../../parts';
import { priceTail } from '../../shared';

export function RedrawProgress({ redraw: { phase, since } }: { redraw: Redraw }) {
  if (phase !== 'waiting' && phase !== 'drawing') return null;
  return (
    <div className="cover-state" role="status">
      <StatusDot state={phase === 'waiting' ? 'waiting' : 'running'} />
      {phase === 'waiting' ? '等待重做封面' : since ? <Drawing since={since} /> : '正在重做封面'}
    </div>
  );
}

/** 秒数一直在跳，不让读屏软件一秒念一回 */
const Drawing = ({ since }: { since: Date }) => (
  <span>
    正在重做封面<span aria-hidden="true">{` · ${useSeconds(since)} 秒`}</span>
  </span>
);

export function RedrawTrouble({ redraw: { problem, price, kept }, busy, onRetry, onClose }: {
  redraw: Redraw;
  busy: boolean;
  onRetry(): void;
  onClose(): void;
}) {
  const said = `未能重做封面：${problem ?? '原因未知'}`;
  return (
    <div className="cover-trouble" role="status">
      <Icon name="alert" size="sm" />
      <p data-tip={said}>{said}</p>
      <button type="button" className="cover-trouble-act" aria-disabled={busy || undefined} data-busy={busy || undefined} onClick={onRetry}>
        {kept ? '继续获取' : `重试${priceTail(price)}`}
      </button>
      <button type="button" className="cover-trouble-act" aria-label="关闭" onClick={onClose}>
        <Icon name="close" size="sm" />
      </button>
    </div>
  );
}
