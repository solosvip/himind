// 「要不要找一找」那一块的外壳（DESIGN.md「「要不要找一找」卡片」；2026-12-15 改：原来只有一行字，不显眼）：
// 一张光晕卡片（白底，左上一团淡蓝、右下一团淡紫），左边蓝到紫的圆里一颗小星（找完是绿底对勾、停下是灰底暂停），
// 右边从上往下：一句粗一点的标题、要找的分类胶囊、进度条（右边写查到第几条）、接口暂时不通正等着时一句「稍后自动继续」（前面一个小钟）、
// 出错时为什么；按钮靠右。不写别的灰字（要查多少条、发给谁）：2026-12-15 用户定全部去掉；等着的那一句是用户同一天要的。
// where：list 是列表最上面（尚未归类、有内容的分类那一页：左右边和列表行的灰块对齐，圆和头像一样大、在头像那一列，字和推文的字对齐），
// page 是一个分类空着时空状态那段话下面（窄一些、居中）。
import type { ReactNode } from 'react';
import type { Category } from '../../bridge';
import { categoryIcon } from '../../categories';
import { Icon } from '../../icons';
import { Progress, Tag } from '../../parts';
import './findCard.css';

export type FindState = 'offered' | 'finding' | 'done' | 'stopped';

export interface FindCardProps {
  where: 'list' | 'page';
  state: FindState;
  title: ReactNode;
  /** 要找的分类（尚未归类最上面、等着点的那一块列出来）；more：再往后还有几个没列 */
  chips?: { category: Category; path: string }[];
  more?: number;
  /** 在找、停下时查到第几条（进度条，右边写「8 / 128」） */
  progress?: { asked: number; total: number };
  progressLabel?: string;
  /** 接口暂时不通、正等着自己接着问：那一句（findWaiting） */
  note?: string;
  /** 没问通：为什么（最多两行，悬停看全文） */
  problem?: string;
  actions: ReactNode;
}

const ICONS = { offered: 'spark', finding: 'spark', done: 'check', stopped: 'pause' } as const;

export function FindCard({ where, state, title, chips = [], more = 0, progress, progressLabel = '', note, problem, actions }: FindCardProps) {
  return (
    <section className="find-card" data-where={where} data-find={state} aria-live="polite">
      <span className="find-card-badge" aria-hidden="true">
        <Icon name={ICONS[state]} size="lg" />
      </span>
      <div className="find-card-main">
        <p className="find-card-title">
          <span>{title}</span>
        </p>
        {chips.length > 0 && (
          <div className="find-card-chips">
            {chips.map(({ category, path }) => (
              <Tag key={category.id} icon={categoryIcon(category)}>
                {path}
              </Tag>
            ))}
            {more > 0 && <span className="find-card-more">{`等 ${chips.length + more} 个分类`}</span>}
          </div>
        )}
        {progress && (
          <div className="find-card-progress">
            <Progress value={progress.total ? (progress.asked / progress.total) * 100 : 0} size="lg" label={progressLabel} />
            <span className="find-card-count">{`${progress.asked} / ${progress.total}`}</span>
          </div>
        )}
        {note && (
          <p className="find-card-note">
            <Icon name="clock" size="sm" />
            <span>{note}</span>
          </p>
        )}
        {problem && (
          <p className="find-card-problem" data-tip={problem}>
            {problem}
          </p>
        )}
      </div>
      <div className="find-card-acts">{actions}</div>
    </section>
  );
}

/** 标题里的分类名：整个不折开（「提示词 › 测试」不断成两行） */
export const Name = ({ children }: { children: string }) => <span className="find-card-name">「{children}」</span>;
