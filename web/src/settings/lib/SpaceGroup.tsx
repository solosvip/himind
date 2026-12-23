// 设置「统计」的「占用空间」（统计页第 04 张，照用户看过的小样）：资料库各部分多大、所在的那块盘还剩多少，一根分段条（像「系统设置 → 储存空间」）。
// 照「已用空间」那一回数的（和资料库页共用一份，useStorage）：大的资料库数一遍要几分钟，后台先给上回的、在后台重数，
// 这时写着几分钟前的结果、正在重新计算，数完自己换上。「重新计算」不管上回多久前数的都重数。分哪几段见 spaceSlices.ts。
import { useState } from 'react';
import type { Storage, WindowShell } from '../../bridge';
import { Button, showToast } from '../../parts';
import { agoText, sizeText } from '../../shared';
import { Group } from './Group';
import { sliceSize, spaceSlices } from './spaceSlices';
import { valueOf, type RemoteHandle } from './useRemote';

const NOTE = '图片含动图和头像，正文含视频文字和原始数据，数据库和其他含缓存。和「资料库」中的已用空间是同一次计算。';

export function SpaceGroup({ shell, online, storage }: { shell: WindowShell; online: boolean | null; storage: RemoteHandle<Storage> }) {
  const [asking, setAsking] = useState(false);
  const { remote } = storage;
  const answer = valueOf(remote) ?? null;
  /** 一回都没数过、还没数完时后台给的是空的：照「正在计算」说 */
  const used = answer?.measuredAt ? answer : null;
  const slices = answer ? spaceSlices(answer) : null;
  const problem = online === false ? '无法连接后台' : remote.state === 'error' ? remote.message : null;
  const missing = problem ? (online === false ? problem : `无法计算：${problem}`) : '正在计算';

  const recount = async () => {
    setAsking(true);
    const result = await shell.settings.recountStorage();
    setAsking(false);
    if (result.ok) storage.set(result.value);
    else showToast(`无法重新计算：${result.message}`, { icon: 'alert' });
  };

  return (
    <Group title="占用空间" note={NOTE} data-group="占用空间">
      <div className="set-store" data-row="占用空间">
        <div className="set-store-top">
          <span className="set-label">资料库</span>
          <span className="set-val">{used ? totalText(used) : missing}</span>
        </div>
        <div
          className="set-store-bar"
          role="img"
          aria-label={slices ? slices.map((one) => `${one.name} ${sliceSize(one)}`).join('，') : used ? '正在重新计算' : missing}
        >
          {slices
            ?.filter((one) => one.bytes > 0)
            .map((one) => (
              <i key={one.key} data-part={one.key} style={{ flexGrow: Math.max(one.bytes, used!.total * 0.01) }} />
            ))}
        </div>
        {slices && (
          <ul className="set-store-legend stat-legend">
            {slices.map((one) => (
              <li key={one.key} data-slice={one.key}>
                <i data-part={one.key} />
                {one.name}
                <b>{sliceSize(one)}</b>
              </li>
            ))}
          </ul>
        )}
        <div className="stat-again">
          <span className="set-desc">{used && whenText(used, problem)}</span>
          <Button size="sm" busy={asking || answer?.measuring === true} disabled={online === false} onClick={() => void recount()}>
            重新计算
          </Button>
        </div>
      </div>
    </Group>
  );
}

/** 一共多大，盘还剩多少（读不出来就只写一共） */
function totalText({ total, free }: Storage): string {
  return free === null ? sizeText(total) : `${sizeText(total)}，磁盘剩余 ${sizeText(free)}`;
}

/** 下面那行小字：什么时候算的；正在重数、要不到新的时照「资料库」页那样说 */
function whenText(used: Storage, problem: string | null): string {
  const ago = agoText(used.measuredAt!, new Date());
  if (problem) return `${problem}，显示的是${ago}的结果`;
  return used.measuring ? `${ago}的结果，正在重新计算` : `${ago}计算`;
}
