// 详情最底下那一条（界面整理第 03 张，2026-12-22 用户看小样定「我记的放一处」）：左边是在哪几个分类、为什么收，右边是知识库、复制路径、在访达中显示。
// 一直钉在这一栏最底下，内容怎么滚都在，窗口再窄也是一行；放不下的标签在自己那一格里左右滑，「＋」一直看得见。所有来源都是这一条。
// 「分类」（第 13 张工单）：一个分类一颗胶囊，前面是它自己的图标，子分类连着上一层写（「生图提示词 › 人像」），点名字去看那个分类，
//   指到了右边出 ×，从这个分类移出。AI 放进去的（快速决策和技能第 12 张）名字后面多一颗小标记，点了确认，从此和自己放的一样；
//   AI 拿不准的（第 13 张）是虚线胶囊「可能是 …」，点名字放进去，× 是「不是」。
// 「为什么收」（快速决策和技能第 14 张）：记着的几个原因，一个一颗。
// 分类是什么、点了去哪、放进移出怎么做都由用的地方给（这里只画）。
import type { MouseEvent, ReactNode } from 'react';
import type { Reason } from '../../bridge';
import { categoryIcon, type ShownCategory } from '../../categories';
import { RowButton, Tag } from '../../parts';
import { useKeyText } from '../../shortcuts';
import './infoBar.css';

export interface InfoBarProps {
  categories: readonly ShownCategory[];
  /** AI 自动放进去、还没点确认的是哪几个（分类编号），点标记确认 */
  byAI: readonly number[];
  confirm(id: number): void;
  /** 一个都没进、AI 拿不准的：可能是哪几个，把握大的在前（快速决策和技能第 13 张） */
  maybe: readonly ShownCategory[];
  accept(id: number): void;
  refuse(category: ShownCategory): void;
  openCategory(id: number): void;
  removeFrom(id: number): void;
  /** 开选分类的小面板，贴着这颗按钮 */
  addTo(button: HTMLElement): void;
  /** 为什么收（第 14 张）：记着的几个原因，照原因表的顺序 */
  reasons: readonly Reason[];
  addReason(button: HTMLElement): void;
  removeReason(reason: Reason): void;
  /** 复制 内容.md 的路径给 AI */
  copy(): void;
  /** 在访达中显示、选中 内容.md */
  reveal(): void;
  /** 知识库：进过的条目标题（没进过是 null），点了进知识库或去看条目；知识库藏着时不给 */
  kb?: { title: string | null; open(): void };
}

export function InfoBar(props: InfoBarProps) {
  const { categories, byAI, confirm, maybe, accept, refuse, openCategory, removeFrom, addTo } = props;
  const { reasons, addReason, removeReason, copy, reveal, kb } = props;
  const key = useKeyText();
  return (
    // 分类、原因不是收藏的字，从搜索结果点开时不标黄（待定第 44 张）
    <footer className="info-bar" aria-label="我记的" data-no-hits="">
      <Group
        row="categories"
        name="分类"
        add={<RowButton icon="plus" label="放进分类" shortcut={key('file')} data-act="cat" onClick={from(addTo)} />}
      >
        {categories.map((one) => (
          <Tag
            key={one.id}
            icon={categoryIcon(one)}
            onClick={() => openCategory(one.id)}
            onRemove={() => removeFrom(one.id)}
            removeLabel={`移出「${one.path}」`}
            mark={byAI.includes(one.id) ? { icon: 'spark', label: 'AI 放的，点一下确认', onClick: () => confirm(one.id) } : undefined}
          >
            {one.path}
          </Tag>
        ))}
        {maybe.map((one) => (
          <Tag
            key={one.id}
            icon={categoryIcon(one)}
            unsure
            nameTip={`放进「${one.path}」`}
            onClick={() => accept(one.id)}
            onRemove={() => refuse(one)}
            removeLabel={`不是「${one.path}」`}
          >
            可能是 {one.path}
          </Tag>
        ))}
      </Group>
      <Group row="reasons" name="为什么收" add={<RowButton icon="plus" label="添加原因" data-act="why" onClick={from(addReason)} />}>
        {reasons.map((one) => (
          <Tag key={one.id} onRemove={() => removeReason(one)} removeLabel={`移除「${one.name}」`}>
            {one.name}
          </Tag>
        ))}
      </Group>
      <div className="info-bar-acts" data-row="ai">
        {kb && (
          <RowButton
            icon={kb.title === null ? 'book' : 'bookFill'}
            iconSize="md"
            pressed={kb.title !== null}
            label={kb.title === null ? '进知识库' : `已入库 · 查看「${kb.title}」`}
            shortcut={kb.title === null ? key('kb') : undefined}
            data-act="kb"
            onClick={kb.open}
          />
        )}
        <RowButton icon="copy" iconSize="md" label="复制路径给 AI" shortcut={key('copy')} data-act="copy" onClick={copy} />
        <RowButton icon="folder" iconSize="md" label="在访达中显示" data-act="reveal" onClick={reveal} />
      </div>
    </footer>
  );
}

/** 一格：名字、几颗胶囊（一颗都没有就不占地方）、「＋」 */
function Group({ row, name, add, children }: { row: string; name: string; add: ReactNode; children: readonly ReactNode[] }) {
  const some = children.flat().length > 0;
  return (
    <div className="info-bar-group" role="group" aria-label={name} data-row={row}>
      <span className="info-bar-k">{name}</span>
      {some && <div className="info-bar-tags">{children}</div>}
      {add}
    </div>
  );
}

const from = (open: (button: HTMLElement) => void) => (event: MouseEvent<HTMLButtonElement>) => open(event.currentTarget);
