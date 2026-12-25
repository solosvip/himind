// 设置「GitHub」的「待确认」（GitHub这条线第 15 张）：AI 写介绍时想用表里没有的标签、想开新分类，一行一个等用户定。没有就整组不出现。
// 添加：标签进表、贴到提过它的项目上；分类新建好、把项目放进去。改用已有的：挑一个现成的替它。忽略：以后不再提。都能撤销。
import { useState } from 'react';
import type { ProjectTag, TagChange, TagProposal, TagsChanged, WindowShell } from '../../bridge';
import { Button, openPanel, PickOne, showToast } from '../../parts';
import { countText } from '../../shared';
import { Group, Row } from './Group';
import { alsoChanged, askedBy, sayFailed, type Send } from './projectTags';
import './projectTags.css';

/** 先列这么多，再多点一下才全列 */
const FIRST = 5;

export function ProposalsGroup({ shell, proposals, usage, off, send }: {
  shell: WindowShell;
  proposals: readonly TagProposal[];
  usage: readonly ProjectTag[];
  off: boolean;
  send: Send;
}) {
  const [all, setAll] = useState(false);
  /** 正在等哪一条的回话 */
  const [busy, setBusy] = useState<number | null>(null);
  if (!proposals.length) return null;

  const settle = async (one: TagProposal, change: TagChange, label: string, toast: (done: TagsChanged) => string) => {
    setBusy(one.id);
    sayFailed('操作未完成', await send(change, { label, toast }));
    setBusy(null);
  };
  const landed = (kind: TagProposal['kind'], { projects, full }: TagsChanged) =>
    `${alsoChanged(projects, kind === 'tag' ? '已加上' : '已归入')}${full ? `；${countText(full, ' ')} 个项目的标签已满，未加上` : ''}`;
  const accept = (one: TagProposal) => {
    const done = one.kind === 'tag' ? `添加标签「${one.name}」` : `新建分类「${one.name}」`;
    void settle(one, { action: 'accept', proposal: one.id }, done, (result) => `已${done}${landed(one.kind, result)}`);
  };
  const ignore = (one: TagProposal) =>
    void settle(one, { action: 'ignore', proposal: one.id }, `忽略「${one.name}」`, () => `已忽略「${one.name}」，不再列出`);
  const fold = async (one: TagProposal, at: HTMLElement) => {
    const choices = one.kind === 'tag' ? usage.map(({ name }) => ({ id: name, name })) : await categories(shell);
    if (!choices) return;
    const what = one.kind === 'tag' ? '标签' : '分类';
    openPanel(at, (close) => (
      <PickOne
        all={choices}
        words={{ search: `搜索${what}`, list: `改用哪个${what}`, none: `没有找到${what}` }}
        onPick={({ id, name }) => {
          close();
          const change: TagChange = { action: 'fold', proposal: one.id, ...(one.kind === 'tag' ? { to: id } : { category: Number(id) }) };
          void settle(one, change, `改用${what}「${name}」`, (result) => `已改用${what}「${name}」${landed(one.kind, result)}`);
        }}
      />
    ), { align: 'end', label: `改用已有${what}` });
  };

  const shown = all ? proposals : proposals.slice(0, FIRST);
  return (
    <Group title="待确认" note="AI 写中文介绍时想使用、但现在没有的标签和分类。添加后才会用到项目上。" data-group="待确认">
      {shown.map((one) => (
        <Row key={one.id} label={one.name} desc={<span className="set-proposal-by">{askedBy(one)}</span>} data-row={one.name} className="set-proposal">
          <Button size="sm" variant="plain" disabled={off || busy === one.id} onClick={() => ignore(one)}>
            忽略
          </Button>
          <Button size="sm" disabled={off || busy === one.id} onClick={(event) => void fold(one, event.currentTarget)}>
            改用已有
          </Button>
          <Button size="sm" disabled={off} busy={busy === one.id} onClick={() => accept(one)}>
            添加
          </Button>
        </Row>
      ))}
      {!all && proposals.length > FIRST && (
        <div className="set-row set-proposals-more">
          <Button size="sm" variant="plain" onClick={() => setAll(true)}>
            {`显示全部 ${countText(proposals.length, ' ')} 条`}
          </Button>
        </div>
      )}
    </Group>
  );
}

/** GitHub 自己那一套分类；子分类后面写着上一层 */
async function categories(shell: WindowShell) {
  const found = await shell.categories.list();
  if (!found.ok) {
    showToast(found.reason === 'offline' ? '无法连接后台，无法读取分类' : found.message, { icon: 'alert' });
    return null;
  }
  const mine = found.value.filter((one) => one.source === 'github');
  return mine.map((one) => {
    const above = mine.find((each) => each.id === one.parent)?.name;
    return { id: String(one.id), name: one.name, ...(above ? { note: above } : {}) };
  });
}
