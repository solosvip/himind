// 侧栏「主干」那一组：一层层展开。点三角展开、收起，点名字走进那一层，右键能改名；键盘上下挪，右展开、左收起。
// 待归类里的一页能拖到每一行上（放到它下面）；停在收着的一行上，过一会儿它自己展开。
import { useRef, type CSSProperties, type KeyboardEvent, type MouseEvent } from 'react';
import type { TreeNode } from '../../bridge';
import { kbPage, navGo } from '../../nav';
import { NavRow, RowButton } from '../../parts';

/** 开着、收着由侧栏记着 */
export interface Folds {
  has(id: string): boolean;
  toggle(id: string, on?: boolean): void;
}

interface TrunkTreeProps {
  trunks: readonly TreeNode[];
  /** 现在在哪一层（分支页是它自己，主题页是它挂着的那层） */
  here: string | undefined;
  folds: Folds;
  /** 在一行上点右键 */
  onMenu(node: TreeNode, event: MouseEvent<HTMLElement>): void;
}

/** 拖着一页在收着的一行上停多久它才展开 */
const STAY_MS = 260;
const dragging = () => document.documentElement.dataset.dragging !== undefined;

/** 看得见的行，从上到下 */
const shownRows = (tree: HTMLElement) =>
  [...tree.querySelectorAll<HTMLButtonElement>('[role=treeitem]')].filter((row) => !row.closest('[inert]'));

export function TrunkTree({ trunks, here, folds, onMenu }: TrunkTreeProps) {
  const tree = useRef<HTMLDivElement>(null);
  const stay = useRef(0);
  const linger = (id: string) => {
    if (dragging()) stay.current = window.setTimeout(() => dragging() && folds.toggle(id, true), STAY_MS);
  };
  const go = (id: string) => navGo(kbPage(['node', id]), { root: true });
  const move = (event: KeyboardEvent, node: TreeNode) => {
    const rows = shownRows(tree.current!);
    const at = rows.indexOf(event.target as HTMLButtonElement);
    const open = folds.has(node.id);
    const to =
      event.key === 'ArrowDown' ? rows[at + 1]
      : event.key === 'ArrowUp' ? rows[at - 1]
      : event.key === 'ArrowRight' && open ? rows[at + 1]
      : event.key === 'ArrowLeft' && !open ? rows.slice(0, at).reverse().find((row) => +row.ariaLevel! < +rows[at]!.ariaLevel!)
      : undefined;
    if (to) to.focus();
    else if (node.children.length && event.key === 'ArrowRight') folds.toggle(node.id, true);
    else if (node.children.length && event.key === 'ArrowLeft') folds.toggle(node.id, false);
    else return;
    event.preventDefault();
    event.stopPropagation();
  };

  const rows = (nodes: readonly TreeNode[], level: number, inert: boolean) =>
    nodes.map((node) => {
      const more = node.children.length > 0;
      const open = more && folds.has(node.id);
      return (
        <div key={node.id}>
          <div
            className="sb-cat sb-lv"
            style={{ '--lv': level - 1 } as CSSProperties}
            data-drop={`node:${node.id}`}
            data-drop-name={node.name}
            onPointerEnter={() => more && !open && linger(node.id)}
            onPointerLeave={() => clearTimeout(stay.current)}
            onContextMenu={(event) => onMenu(node, event)}
          >
            <NavRow
              lead={null}
              label={node.name}
              count={node.topics}
              role="treeitem"
              aria-level={level}
              expanded={more ? open : undefined}
              selected={here === node.id}
              tabIndex={inert ? -1 : undefined}
              data-node={node.id}
              onClick={() => go(node.id)}
              onKeyDown={(event) => move(event, node)}
            />
            {more && (
              <RowButton
                className="sb-fold"
                size="sm"
                icon="chevronR"
                label={open ? `收起「${node.name}」` : `展开「${node.name}」`}
                tabIndex={-1}
                aria-hidden
                onClick={() => folds.toggle(node.id)}
              />
            )}
          </div>
          {more && (
            <div className="sb-kids" data-open={open || undefined} role="group">
              <div inert={!open}>{rows(node.children, level + 1, inert || !open)}</div>
            </div>
          )}
        </div>
      );
    });

  return (
    <div className="sb-tree" role="tree" aria-label="主干" ref={tree}>
      {rows(trunks, 1, false)}
    </div>
  );
}
