// 详情「为什么收」那一行的动作（快速决策和技能第 14 张）：记上一个、去掉一个、打个新名字加进原因表再记上（两件事算一步撤销）。
// 先改列表里装着的这一份，后台说没成就改回去、提示条说为什么；结果就在眼前，成了不出提示条，⌘Z 能撤。
// 动过的这一条 AI 不再改，由后台记着。
import type { Item, Reason, Shell } from '../../bridge';
import { findItem, type ItemsFeed } from '../../item-list';
import { celebrate, showToast } from '../../parts';
import { openReasonPicker, reasonStore, withReason } from '../../reasons';
import { recordUndo } from '../../undo';

const why = (reason: string, message: string) => (reason === 'offline' ? '无法连接后台' : message);

export interface WhyActions {
  /** 挑原因的小面板，贴着 anchor */
  pick(item: Item, anchor: HTMLElement): void;
  remove(item: Item, reason: Reason): Promise<boolean>;
}

export function whyActions({ shell, feed }: { shell: Shell; feed: ItemsFeed }): WhyActions {
  const store = reasonStore(shell);
  const table = () => store.now()?.reasons ?? [];

  /** 没成回 false；成了回后台的撤销编号（本来就是那样的是 null） */
  async function mark(given: Item, reason: Reason, add: boolean): Promise<number | null | false> {
    // 面板开着时这一条可能又变了：照列表里现在的样子改
    const item = findItem(feed.snapshot(), given.id) ?? given;
    feed.patch([item.id], { reasons: withReason(item, reason.id, add, table()) });
    const result = await shell.filing.reasons.mark(item.id, reason.id, add);
    if (result.ok) return result.value.undo;
    feed.patch([item.id], { reasons: item.reasons });
    showToast(`操作失败：${why(result.reason, result.message)}`, { icon: 'alert' });
    return false;
  }

  async function toggle(item: Item, reason: Reason, add: boolean): Promise<boolean> {
    const undo = await mark(item, reason, add);
    if (undo === false) return false;
    recordUndo({ label: `${add ? '添加' : '移除'}原因「${reason.name}」`, items: [item.id], steps: [undo] });
    return true;
  }

  async function create(item: Item, name: string): Promise<Reason | null> {
    const made = await shell.filing.reasons.create(name);
    if (!made.ok) {
      showToast(`新建失败：${why(made.reason, made.message)}`, { icon: 'alert' });
      return null;
    }
    const reason = made.value.value;
    store.setList((was) => [...was, reason]);
    const marked = await mark(item, reason, true);
    recordUndo({ label: `新建原因「${reason.name}」`, items: [item.id], steps: [made.value.undo, marked === false ? null : marked] });
    return marked === false ? null : reason;
  }

  return {
    pick(item, anchor) {
      const pop = (done: boolean) => {
        if (done) celebrate(anchor.querySelector('.icon') ?? anchor);
      };
      openReasonPicker(anchor, {
        table: table(),
        item,
        onToggle: async (reason, add) => {
          const done = await toggle(item, reason, add);
          pop(done);
          return done;
        },
        onCreate: async (name) => {
          const made = await create(item, name);
          pop(made !== null);
          return made;
        },
      });
    },
    remove: (item, reason) => toggle(item, reason, false),
  };
}
