// 选了几条时的样子（第 1 段第 16 张工单，照新原型 行为.js 的 selectionToolbar、stackView 和 样式-列表.css 的 stack）：
// - PickedTools：列表工具栏右边换成批量操作——标星、放进分类、复制路径给 AI（第 17 张）、重做封面（只有 GitHub 项目）、移到废纸篓、「更多」，后面一颗「取消」；
//   在废纸篓里是放回、彻底删除、「更多」，归档的放回写「恢复」。都对选着的那几条。
// - PickedStack：详情开着时里面换成叠起来的卡片（最多三张，第一条在最上面）、「已选 N 条」、一句能做什么、几个按钮（最后一颗蓝的是复制路径给 AI，和新原型一样），
//   底下一行小字说怎么加减、怎么退出。
import type { CSSProperties } from 'react';
import type { Item } from '../../bridge';
import { backLabel } from '../../item-list';
import { Avatar, Button, Capsule, CapButton } from '../../parts';
import { agoText } from '../../shared';
import { useKeyText } from '../../shortcuts';
import './picked.css';

export interface PickedRun {
  star(items: readonly Item[]): void;
  /** 开选分类的小面板，贴着这个按钮 */
  file(items: readonly Item[], button: HTMLElement): void;
  /** 复制 内容.md 的路径给 AI */
  copy(items: readonly Item[]): void;
  /** 重做封面（都是 GitHub 项目时才有） */
  redraw(items: readonly Item[]): void;
  /** 移到废纸篓；back 是放回 */
  trash(items: readonly Item[], back: boolean): void;
  /** 彻底删除（先确认） */
  purge(items: readonly Item[]): void;
  more(items: readonly Item[], button: HTMLElement): void;
  /** 存到知识库（几条一起） */
  kb(items: readonly Item[]): void;
  /** 退出多选 */
  cancel(): void;
}

const starredAll = (items: readonly Item[]) => items.every((item) => item.starred);
const projects = (items: readonly Item[]) => items.every((item) => item.source === 'github');
const binnedAll = (items: readonly Item[]) => items.every((item) => item.trashed);

export function PickedTools({ items, run }: { items: readonly Item[]; run: PickedRun }) {
  const key = useKeyText();
  const starred = starredAll(items);
  return (
    <>
      <Capsule label={`对选中的 ${items.length} 条`}>
        {binnedAll(items) ? (
          <>
            <CapButton icon="undo" label={backLabel(...items)} data-act="restore" onClick={() => run.trash(items, true)} />
            <CapButton icon="trash" label="彻底删除" shortcut={key('trash')} data-act="purge" onClick={() => run.purge(items)} />
          </>
        ) : (
          <>
            <CapButton
              icon={starred ? 'starFill' : 'star'}
              tone="star"
              pressed={starred}
              label={starred ? '取消标星' : '标星'}
              shortcut={key('star')}
              data-act="star"
              onClick={() => run.star(items)}
            />
            <CapButton icon="tag" label="放进分类" shortcut={key('file')} data-act="cat" onClick={(event) => run.file(items, event.currentTarget)} />
            <CapButton icon="book" label="存到知识库" shortcut={key('kb')} data-act="kb" onClick={() => run.kb(items)} />
            <CapButton icon="copy" label="复制路径给 AI" shortcut={key('copy')} data-act="copy" onClick={() => run.copy(items)} />
            {projects(items) && <CapButton icon="paintbrush" label="重做封面" data-act="redraw" onClick={() => run.redraw(items)} />}
            <CapButton icon="trash" label="移到废纸篓" shortcut={key('trash')} data-act="trash" onClick={() => run.trash(items, false)} />
          </>
        )}
        <CapButton icon="more" label="更多" onClick={(event) => run.more(items, event.currentTarget)} />
      </Capsule>
      <Capsule>
        <CapButton label="退出多选" shortcut="Esc" data-act="cancel" onClick={run.cancel}>
          取消
        </CapButton>
      </Capsule>
    </>
  );
}

export function PickedStack({ items, run }: { items: readonly Item[]; run: PickedRun }) {
  const now = new Date();
  const binned = binnedAll(items);
  const starred = starredAll(items);
  // 倒着画：第一条最后画、压在最上面
  const top = items.slice(0, 3);
  return (
    <div className="picked-stack">
      <div className="picked-cards" aria-hidden="true">
        {[...top].reverse().map((item, k) => (
          <PickedCard key={item.id} item={item} depth={top.length - 1 - k} now={now} />
        ))}
      </div>
      <h2 className="picked-title">已选 {items.length} 条</h2>
      <p className="picked-note">{binned ? `可一并${backLabel(...items)}或彻底删除` : '可一并标星、放进分类、存到知识库或复制路径给 AI'}</p>
      <div className="picked-actions">
        {binned ? (
          <>
            <Button icon="undo" data-act="restore" onClick={() => run.trash(items, true)}>
              {backLabel(...items)}
            </Button>
            <Button icon="trash" variant="danger" data-act="purge" onClick={() => run.purge(items)}>
              彻底删除
            </Button>
          </>
        ) : (
          <>
            <Button icon={starred ? 'starFill' : 'star'} data-act="star" onClick={() => run.star(items)}>
              {starred ? '取消标星' : '标星'}
            </Button>
            <Button icon="tag" data-act="cat" onClick={(event) => run.file(items, event.currentTarget)}>
              放进分类
            </Button>
            <Button icon="book" data-act="kb" onClick={() => run.kb(items)}>
              存到知识库
            </Button>
            <Button icon="trash" data-act="trash" onClick={() => run.trash(items, false)}>
              移到废纸篓
            </Button>
            <Button icon="copy" variant="primary" data-act="copy" onClick={() => run.copy(items)}>
              复制路径给 AI
            </Button>
          </>
        )}
      </div>
      <p className="picked-hint">按住 ⌘ 点按可增减选择，按 Esc 退出多选</p>
    </div>
  );
}

function PickedCard({ item, depth, now }: { item: Item; depth: number; now: Date }) {
  return (
    <div className="picked-card" style={{ '--i': depth } as CSSProperties}>
      <div className="picked-card-head">
        <Avatar src={item.avatar} name={item.authorName} seed={item.authorHandle} size="xs" />
        <b className="picked-card-name">{item.authorName}</b>
        <span className="picked-card-time">{agoText(item.savedAt, now)}</span>
      </div>
      <p className="picked-card-text">{item.lead.replace(/\s+/g, ' ').slice(0, 90)}</p>
    </div>
  );
}
