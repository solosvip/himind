// 设置「资料库」页的「收藏原因」一组（快速决策和技能第 14 张）：详情里「为什么收」那一行从这张表里挑，AI 也只从这里挑。
// - AI 自动填写：选了「快速决策」才开得了；原因的名称要跟着发给那一家，没同意过的打开前先问（decision.ts 的 reasonAgreement）。
// - 原因：一个一颗胶囊，照详情里写的先后；点一颗开菜单（重命名、前移、后移、删除），最后一颗「＋ 添加」。
//   删除前写清有几条记着它；没有记着它的直接删，提示条能撤销。
import { useState } from 'react';
import type { Reason, WindowShell } from '../../bridge';
import { AddTag, askConfirm, openMenu, openPanel, showToast, Switch, Tag } from '../../parts';
import { reasonStore, shifted, useReasons } from '../../reasons';
import { recordUndo, undoFromToast } from '../../undo';
import { reasonAgreement } from './decision';
import { Group, Row } from './Group';
import { ReasonName } from './ReasonName';
import './reasons.css';

const FILL = 'AI 自动填写';

export function ReasonsGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const now = useReasons(shell, { fresh: true });
  const store = reasonStore(shell);
  const api = shell.filing.reasons;
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState<string | null>(null);
  const why = (result: { reason: string; message: string }) => (result.reason === 'offline' ? '无法连接后台' : result.message);
  const usable = now !== null && online !== false;

  const fill = async (on: boolean) => {
    setProblem(null);
    setBusy(true);
    const agree = on && now?.toAgree ? await askAgreement(now.toAgree) : undefined;
    if (agree !== false) {
      const result = await api.fill(on, agree);
      if (result.ok) store.set(result.value);
      else setProblem(result.reason === 'offline' ? '无法连接后台，未能保存' : result.message);
    }
    setBusy(false);
  };
  /** 发给谁要写得出名字：从「模型」那一份里找；读不到就不开 */
  const askAgreement = async (id: string): Promise<boolean> => {
    const models = await shell.ai.list();
    if (models.ok) return askConfirm(reasonAgreement(models.value, id, shell.later));
    setProblem(why(models));
    return false;
  };

  /** 存好了回 null，没存上回为什么（小面板里写着，不关） */
  const add = async (name: string): Promise<string | null> => {
    const made = await api.create(name);
    if (!made.ok) return why(made);
    store.setList((was) => [...was, made.value.value]);
    recordUndo({ label: `新建原因「${name}」`, items: [], steps: [made.value.undo] });
    return null;
  };
  const rename = async (one: Reason, name: string): Promise<string | null> => {
    const result = await api.rename(one.id, name);
    if (!result.ok) return why(result);
    store.setList((was) => was.map((each) => (each.id === one.id ? result.value : each)));
    return null;
  };
  const shift = async (one: Reason, by: -1 | 1) => {
    const next = shifted(store.now()?.reasons ?? [], one.id, by);
    store.setList(() => next);
    const result = await api.order(next.map((each) => each.id));
    if (result.ok) return store.set(result.value);
    showToast(`顺序保存失败：${why(result)}`, { icon: 'alert' });
    void store.load();
  };
  const remove = async (one: Reason) => {
    const sure = one.items === 0 || await askConfirm({
      title: `删除原因「${one.name}」？`,
      facts: [['已记上此原因', `${one.items} 条收藏`]],
      detail: '收藏会保留，仅不再显示此原因。',
      confirmLabel: '删除',
    });
    if (!sure) return;
    const result = await api.remove(one.id);
    if (!result.ok) return showToast(`删除失败：${why(result)}`, { icon: 'alert' });
    store.setList((was) => was.filter((each) => each.id !== one.id));
    const entry = recordUndo({ label: `删除原因「${one.name}」`, items: result.value.value, steps: [result.value.undo] });
    showToast(`已删除原因「${one.name}」`, { icon: 'trash', actions: entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [] });
  };

  const table = now?.reasons ?? [];
  const menu = (one: Reason, at: HTMLElement) => {
    const place = table.indexOf(one);
    openMenu(at, [
      { label: '重命名', onSelect: () => openName(at, one.name, (name) => rename(one, name)) },
      { label: '前移', disabled: place === 0, onSelect: () => void shift(one, -1) },
      { label: '后移', disabled: place === table.length - 1, onSelect: () => void shift(one, 1) },
      { kind: 'separator' },
      { label: '删除', danger: true, onSelect: () => void remove(one) },
    ], { align: 'start' });
  };

  const desc = problem
    ?? (now === null ? '正在读取当前设置'
      : now.filling ? '存入新收藏后自动填写，你修改过的不再更改'
        : now.toAgree ? '开启前需要你同意发送原因的名称' : '关闭时，可在详情中手动添加');
  return (
    <Group title="收藏原因" note="显示在详情的「为什么收」一行，AI 也从这里选择。" data-group="收藏原因">
      <Row label={FILL} desc={<span data-tone={problem ? 'error' : undefined}>{desc}</span>} data-row={FILL}>
        <Switch checked={now?.filling ?? false} label={FILL} disabled={!usable || busy} onChange={(on) => void fill(on)} />
      </Row>
      <div className="set-row set-reasons" data-row="原因" inert={!usable}>
        {table.map((one) => (
          <Tag key={one.id} onClick={(event) => menu(one, event.currentTarget)}>
            {one.name}
          </Tag>
        ))}
        <AddTag onClick={(event) => openName(event.currentTarget, '', add)}>添加</AddTag>
      </div>
    </Group>
  );
}

/** 写名字的小面板，贴着那一颗胶囊 */
function openName(anchor: HTMLElement, name: string, onSave: (name: string) => Promise<string | null>) {
  openPanel(anchor, (close) => <ReasonName name={name} onSave={onSave} close={close} />, { align: 'start', label: name ? '重命名' : '添加原因' });
}
