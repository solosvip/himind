// 设置「知识库」（知识库重做第 04 张工单）：最上面是「自动读取」那一组（StudyGroup）；下面拆解方向一行一个，能开关、按住拖动排先后；「管理」改这个方向的写法，最后一行新建。
// 开着的方向里，用户改过、新建的，点「存到知识库」时助手照着写；别的 AI 把收藏拆进知识库、重新拆解时也列开着的。后台连不上时开关、按钮点不了，列表照上次读到的画。
import { useRef, useState } from 'react';
import type { Direction, Directions, KnowledgeChange, WindowShell } from '../../bridge';
import { directionIcon, Icon } from '../../icons';
import { GROWS, labelOf } from '../../knowledge';
import { Button, showToast, Switch, useSortable } from '../../parts';
import { DirectionSheet } from './DirectionSheet';
import { Group } from './Group';
import { useSheetFor } from './sheetForm';
import { StudyGroup } from './StudyGroup';
import { useRemote, valueOf } from './useRemote';
import './aiModels.css';
import './knowledge.css';

/** 打开「管理」的是哪一个：direction 是 null 是新建 */
export interface Managing {
  direction: Direction | null;
}

/** 把第 from 个挪到第 to 个 */
const moved = <T,>(list: readonly T[], from: number, to: number) => {
  const next = [...list];
  next.splice(to, 0, ...next.splice(from, 1));
  return next;
};

export function KnowledgeTab({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, reload, set } = useRemote('directions', () => shell.knowledge.directions(), { online });
  const data = valueOf(remote);
  const list = useRef<HTMLDivElement>(null);
  const [managing, setManaging] = useState<Managing | null>(null);
  const { shown, key } = useSheetFor(managing);
  const off = online === false || !data;

  /** 先照改完的样子画上去，再发；没改成说一句，照后台的重画 */
  const change = async (next: Directions, request: KnowledgeChange) => {
    set(next);
    const done = await shell.knowledge.change(request);
    if (!done.ok) showToast(done.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${done.message}`, { icon: null });
    await reload();
  };
  useSortable(list, {
    disabled: off,
    onMove: (from, to) => {
      if (!data) return;
      const directions = moved(data.directions, from, to);
      void change({ ...data, directions }, { op: 'order', ids: directions.map((one) => one.id) });
    },
  });
  const turn = (id: string, on: boolean) => {
    if (!data) return;
    void change({ ...data, directions: data.directions.map((one) => (one.id === id ? { ...one, on } : one)) }, { op: 'edit', id, field: 'on', on });
  };

  return (
    <>
      <StudyGroup shell={shell} online={online} />
      <div ref={list} className="set-dirs">
        <Group title="拆解方向" note="点「存到知识库」时，助手会参考你修改或新建的方向。按住拖动可调整顺序。" data-group="directions">
          {remote.state === 'error' && !data && <p className="set-dir-note">{remote.offline ? '无法连接后台' : remote.message}</p>}
          {data?.directions.map((d) => (
            <div key={d.id} className="set-row set-dir" data-two="" data-sort={d.id} data-row={labelOf(d)}>
              <Icon name={directionIcon(d.icon)} />
              <div className="set-text">
                <div className="set-label">{labelOf(d)}</div>
                <div className="set-desc">{d.onTree ? GROWS : d.when || '未填写适用内容'}</div>
              </div>
              <div className="set-end" data-no-sort="">
                <Button size="sm" disabled={off} onClick={() => setManaging({ direction: d })}>
                  管理
                </Button>
                <Switch checked={d.on} disabled={off} label={`启用「${labelOf(d)}」`} onChange={(on) => turn(d.id, on)} />
              </div>
            </div>
          ))}
          <button type="button" className="set-add part-focus" disabled={off} onClick={() => setManaging({ direction: null })}>
            新建方向
          </button>
        </Group>
        {shown && data && (
          <DirectionSheet
            key={key}
            open={managing !== null}
            direction={shown.direction}
            directions={data}
            shell={shell}
            onClose={() => setManaging(null)}
            onChanged={reload}
          />
        )}
      </div>
    </>
  );
}
