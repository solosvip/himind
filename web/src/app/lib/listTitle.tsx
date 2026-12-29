// 列表那一栏工具栏上的标题（从 App.tsx 拆出来）：选着几条写「已选 N 条」，设置写在哪一页，知识库走进去的写一路怎么来的，
// 提示词写四类和滚到哪一组，作者页是头像加名字，别的就是这一页的名字（plain）。
import type { ReactNode } from 'react';
import type { WindowShell } from '../../bridge';
import type { Page } from '../../nav';
import { Avatar } from '../../parts';
import { KindTitle } from '../../prompt-page';
import { settingsTitle } from '../../settings';
import { crumbed, KnowledgeCrumbs } from './KnowledgeCrumbs';

export interface ListTitleInput {
  shell: WindowShell;
  page: Page;
  picked: number;
  settings: Parameters<typeof settingsTitle>[1] | null;
  kb: boolean;
  prompts: boolean;
  author: { avatar: string | null; name: string; handle: string } | undefined;
  plain: string;
}

export function listTitle({ shell, page, picked, settings, kb, prompts, author, plain }: ListTitleInput): ReactNode {
  if (picked) return `已选 ${picked} 条`;
  if (settings) return settingsTitle(page, settings);
  if (kb && crumbed(page.path)) return <KnowledgeCrumbs shell={shell} path={page.path} />;
  if (prompts) return <KindTitle shell={shell} />;
  if (!author) return plain;
  return (
    <>
      <Avatar src={author.avatar} name={author.name} seed={author.handle} size="sm" />
      <span className="tb-h-name" data-content="">
        {author.name}
      </span>
    </>
  );
}
