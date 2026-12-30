// 待归类里没上树的一页，按住拖到左栏的主干、分支上：放到它下面。一摞只有一页的，拖的就是整摞。
import { useRef, type ReactNode } from 'react';
import type { LoosePage, WaitingStack } from '../../bridge';
import { useItemDrag } from '../../drag';

export interface Lifted {
  page: LoosePage;
  stack: WaitingStack;
}

interface LooseDragOptions {
  /** 现在能拖的几摞 */
  stacks: readonly WaitingStack[];
  onDrop(lifted: Lifted, to: { id: string; name: string }): void;
  /** 侧栏收着时浮出来、放完收回去 */
  onPeek(on: boolean): void;
}

/** 左栏一行写的落点：node: 后面是它的号 */
const NODE = 'node:';

/** gripOf：一页那一行写哪个号（拖动认的是数）。从 -1 往下数，和收藏的编号撞不上 */
export function useLooseDrag({ stacks, onDrop, onPeek }: LooseDragOptions): { layer: ReactNode; gripOf(page: LoosePage): number | undefined } {
  const all: Lifted[] = stacks.flatMap((stack) => stack.pages.map((page) => ({ page, stack })));
  const lifted = useRef<Lifted | undefined>(undefined);
  const { layer } = useItemDrag({
    list: () => document.querySelector<HTMLElement>('.kb-wts'),
    // 拖到一半名单可能换了：拿起来那一刻就记住是哪一页
    idsFor: (grip) => {
      lifted.current = all[-grip - 1];
      return [grip];
    },
    card: () => (lifted.current ? { name: lifted.current.page.name, text: lifted.current.page.line ?? '' } : null),
    describe: (drop, target) => (drop.startsWith(NODE) ? { icon: 'ginkgo', text: `放到「${target.dataset.dropName ?? ''}」下面` } : null),
    onDrop: (drop, _, target) => {
      if (lifted.current && drop.startsWith(NODE)) onDrop(lifted.current, { id: drop.slice(NODE.length), name: target.dataset.dropName ?? '' });
    },
    onPeek,
  });
  return {
    layer,
    gripOf: (page) => {
      const at = all.findIndex((one) => one.page.id === page.id);
      return at < 0 ? undefined : -(at + 1);
    },
  };
}
