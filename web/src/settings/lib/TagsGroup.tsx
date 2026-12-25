// 设置「GitHub」的「标签」（GitHub这条线第 15 张）：表里的标签一颗一颗胶囊，用得多的在前，后面淡淡写几个项目用着。
// 多了能搜；点一颗开菜单：编辑（名称、写给 AI 的说明）、合并、在首页看这些项目、删除。改了的都能撤销，用着它的项目一起换。
import { useState } from 'react';
import type { ProjectTag, WindowShell } from '../../bridge';
import { navGo } from '../../nav';
import { AddTag, askConfirm, openMenu, SearchField, Tag } from '../../parts';
import { findInHome } from '../../project-home';
import { countText } from '../../shared';
import { Group } from './Group';
import { MergeTagsSheet } from './MergeTagsSheet';
import { alsoChanged, sayFailed, type Send } from './projectTags';
import { TagSheet } from './TagSheet';
import './projectTags.css';

/** 不到这么多一眼看得完，不放搜索框 */
const MANY = 20;

export function TagsGroup({ shell, usage, trouble, off, send }: {
  shell: WindowShell;
  /** 没读到以前是 undefined */
  usage: readonly ProjectTag[] | undefined;
  trouble: string | null;
  off: boolean;
  send: Send;
}) {
  const [query, setQuery] = useState('');
  const [editing, setEditing] = useState<{ tag: ProjectTag | null } | null>(null);
  const [merging, setMerging] = useState<{ first: string } | null>(null);
  const all = usage ?? [], typed = query.trim().toLowerCase();
  const shown = typed ? all.filter((one) => `${one.name}\n${one.note ?? ''}`.toLowerCase().includes(typed)) : all;

  const remove = async (tag: ProjectTag) => {
    const sure = tag.count === 0 || await askConfirm({
      title: `删除标签「${tag.name}」？`,
      facts: [['使用此标签', `${countText(tag.count, ' ')} 个项目`]],
      detail: '项目会保留，仅移除此标签；AI 以后写介绍时也不再使用它。',
      confirmLabel: '删除',
    });
    if (!sure) return;
    const said = { label: `删除标签「${tag.name}」`, toast: ({ projects }: { projects: number }) => `已删除标签「${tag.name}」${alsoChanged(projects, '随之移除')}` };
    sayFailed('未能删除', await send({ action: 'delete', name: tag.name }, said));
  };
  const look = (tag: ProjectTag) => {
    findInHome(shell, tag.name);
    navGo({ source: 'github', path: [] });
  };
  const menu = (tag: ProjectTag, at: HTMLElement) =>
    openMenu(at, [
      { label: '编辑', onSelect: () => setEditing({ tag }) },
      { label: '合并', disabled: all.length < 2, onSelect: () => setMerging({ first: tag.name }) },
      { label: '查看项目', disabled: tag.count === 0, onSelect: () => look(tag) },
      { kind: 'separator' },
      { label: '删除', danger: true, onSelect: () => void remove(tag) },
    ], { align: 'start' });

  return (
    <Group title="标签" note="AI 写中文介绍时只从这里选用，写了说明的会照说明判断。Python、React 这类技术标签由 AI 直接填写，不列在这里。" data-group="标签">
      {trouble && !usage && <p className="set-tags-note">{trouble}</p>}
      {all.length >= MANY && (
        <div className="set-row set-tags-find">
          <SearchField value={query} onChange={setQuery} label="搜索标签" placeholder={`搜索 ${countText(all.length, ' ')} 个标签`} />
        </div>
      )}
      <div className="set-row set-tags" data-row="标签" inert={off}>
        {shown.map((tag) => (
          <Tag key={tag.name} className={tag.count ? undefined : 'set-tag-idle'} onClick={(event) => menu(tag, event.currentTarget)}>
            {tag.name}
            {tag.count > 0 && <span className="set-tag-n">{countText(tag.count)}</span>}
          </Tag>
        ))}
        {typed && !shown.length ? <span className="set-tags-none">没有找到标签</span> : <AddTag onClick={() => setEditing({ tag: null })}>添加</AddTag>}
      </div>
      <TagSheet for={editing} send={send} onClose={() => setEditing(null)} />
      <MergeTagsSheet for={merging} all={all} send={send} onClose={() => setMerging(null)} />
    </Group>
  );
}
