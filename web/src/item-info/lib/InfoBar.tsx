// 详情最底下那一条（界面整理第 03 张，2026-12-22 用户看小样定「我记的放一处」）：左边是在哪几个分类、为什么收，右边是查证、知识库、复制路径、在访达中显示。
// 一直钉在这一栏最底下，内容怎么滚都在，窗口再窄也是一行；放不下的标签在自己那一格里左右滑，「＋」一直看得见。所有来源都是这一条。
// 「分类」（第 13 张工单）：一个分类一颗胶囊，前面是它自己的图标，子分类连着上一层写（「生图提示词 › 人像」），点名字去看那个分类，
//   指到了右边出 ×，从这个分类移出。AI 放进去的（快速决策和技能第 12 张）名字后面多一颗小标记，点了确认，从此和自己放的一样；
//   AI 拿不准的（第 13 张）是虚线胶囊「可能是 …」，点名字放进去，× 是「不是」。
// 「为什么收」（快速决策和技能第 14 张）：记着的几个原因，一个一颗。
// 「查证」（知识库第 13 张）：查证过的写着总评，点了看它的原文哪句能信；没查证过的没有。
// 「知识库」（知识库第 23 张）：没拆过的点了叫助手一起整理；拆过的点开小面板，看拆出的每一句去了哪。
// 分类是什么、点了去哪、放进移出怎么做都由用的地方给（这里只画）。
import type { MouseEvent, ReactNode } from 'react';
import type { Reason } from '../../bridge';
import { categoryIcon, type ShownCategory } from '../../categories';
import { Button, RowButton, Tag } from '../../parts';
import { useKeyText } from '../../shortcuts';
import './infoBar.css';

export interface InfoBarProps {
  /** 最左头先写的（图片放大看时：名字、尺寸、日期） */
  lead?: ReactNode;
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
  /** 查证以后的总评，点了看它的原文哪句能信；没查证过是 null */
  verdict: { text: string; open(): void } | null;
  /** 知识库：这一条存进去多少（「17 句说法、3 条其他内容」；没存过是空的），点了做什么；button 是点的那颗 */
  kb: { got: string; open(button: HTMLElement): void };
}

export function InfoBar(props: InfoBarProps) {
  const { categories, byAI, confirm, maybe, accept, refuse, openCategory, removeFrom, addTo } = props;
  const { reasons, addReason, removeReason, copy, reveal, verdict, kb, lead } = props;
  const key = useKeyText(), checked = `查证：${verdict?.text ?? ''}`;
  return (
    // 分类、原因不是收藏的字，从搜索结果点开时不标黄（待定第 44 张）
    <footer className="info-bar" aria-label="我记的" data-no-hits="">
      {lead}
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
      {verdict && (
        <div className="info-bar-verdict part-fade-x">
          <Button variant="plain" icon="ginkgo" data-tip={checked} onClick={verdict.open}>
            {verdict.text}
          </Button>
        </div>
      )}
      <div className="info-bar-acts" data-row="ai">
        {/* 地方不够写出来的，只留一片叶子（infoBar.css 两样里挑一样画） */}
        {verdict && <RowButton icon="ginkgo" iconSize="md" label={checked} data-act="verdict" onClick={verdict.open} />}
        <RowButton
          icon={kb.got ? 'bookFill' : 'book'}
          iconSize="md"
          pressed={!!kb.got}
          label={kb.got ? `已存到知识库：${kb.got}` : '存到知识库'}
          shortcut={kb.got ? undefined : key('kb')}
          data-act="kb"
          onClick={from(kb.open)}
        />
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
      {some && <div className="info-bar-tags part-fade-x">{children}</div>}
      {add}
    </div>
  );
}

const from = (open: (button: HTMLElement) => void) => (event: MouseEvent<HTMLButtonElement>) => open(event.currentTarget);
