// 时间轴和墙之间的一行（GitHub这条线第 11 张）：有项目还没有中文介绍时当场说清楚、能做什么——没选模型的去选；选了的，补写以前收的；没写成的重试。
// AI 提了新标签、新分类等着确认的，也在这里说一声，点了到设置「GitHub」。
// 不想管的可以收起来：同样这几个不再提，又有新的才出来。收起时别的几种一起收，不收一条又冒一条。
import { useEffect, useState } from 'react';
import type { HomeFacts, TagProposal, WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Button, RowButton, showToast } from '../../parts';
import { countText } from '../../shared';
import type { PickModelFor } from './HomeStart';

const HIDDEN = 'github-intro-notice';

export interface HomeNoticeProps {
  shell: WindowShell;
  facts: ReadonlyMap<number, HomeFacts>;
  /** 到设置的哪一页 */
  onSettings(tab: string): void;
  onPickModel: PickModelFor;
  /** 上面正摆着引导（HomeStart）：缺不缺模型、早收的没介绍，那边在说，这里不重复 */
  guided: boolean;
}

const KINDS = ['unset', 'failed', 'proposed', 'idle'] as const;
type Kind = (typeof KINDS)[number];

/** 眼下有哪几种，先说要用户动手的：没选模型、没写成的、有新标签等确认、以前收的没有 */
export function noticesOf(facts: ReadonlyMap<number, HomeFacts>, proposals: readonly { id: number }[]): { kind: Kind; ids: number[] }[] {
  return KINDS.flatMap((kind) => {
    const ids = (kind === 'proposed' ? [...proposals] : [...facts.values()].filter((one) => one.state?.phase === kind)).map((one) => one.id);
    return ids.length ? [{ kind, ids }] : [];
  });
}

/** 收起来时记的：这一种收到第几个 */
export const mark = ({ kind, ids }: { kind: Kind; ids: readonly number[] }) => `${kind}:${Math.max(...ids)}`;

export function HomeNotice({ shell, facts, onSettings, onPickModel, guided }: HomeNoticeProps) {
  const [hidden, setHidden] = useState(() => localStorage.getItem(HIDDEN)?.split(' ') ?? []);
  const [proposals, setProposals] = useState<readonly TagProposal[]>([]);
  const [busy, setBusy] = useState(false);
  // 写好一个介绍就可能多一条建议：介绍有变化时再看一眼
  useEffect(() => {
    let here = true;
    void shell.projectTags.list().then((tags) => here && tags.ok && setProposals(tags.value.proposals));
    return () => void (here = false);
  }, [shell, facts]);
  const all = noticesOf(facts, proposals).filter(({ kind }) => !guided || (kind !== 'unset' && kind !== 'idle'));
  const found = all.find((one) => !hidden.includes(mark(one)));
  if (!found) return null;
  const { kind, ids } = found;
  const n = countText(ids.length, ' ');
  const act = async (action: 'fill' | 'retry') => {
    setBusy(true);
    const result = await shell.intros.act(action);
    setBusy(false);
    if (result.ok) showToast('正在生成中文介绍，完成后自动显示');
    else if (result.reason === 'unset') onSettings('AI 功能');
    else showToast(result.reason === 'offline' ? '无法连接后台，未能生成中文介绍' : result.message, { icon: 'alert' });
  };
  const say = {
    unset: { text: `${n} 个项目没有中文介绍：尚未选择生成介绍的模型`, button: '选择模型', run: (at: HTMLElement) => onPickModel('projectIntro', at) },
    failed: { text: `${n} 个项目未能生成中文介绍`, button: '重试', run: () => void act('retry') },
    proposed: { text: `AI 提出了 ${n} 个新标签或分类，等待确认`, button: '查看', run: () => onSettings('GitHub') },
    idle: { text: `${n} 个项目没有中文介绍`, button: '生成介绍', run: () => void act('fill') },
  }[kind];
  return (
    <div className="home-notice" data-kind={kind}>
      <Icon name={kind === 'failed' ? 'alert' : 'spark'} size="md" />
      <span>{say.text}</span>
      <Button size="sm" busy={busy} onClick={(event) => say.run(event.currentTarget)}>
        {say.button}
      </Button>
      <RowButton
        icon="close"
        label="不再提示"
        onClick={() => {
          const next = all.map(mark);
          localStorage.setItem(HIDDEN, next.join(' '));
          setHidden(next);
        }}
      />
    </div>
  );
}
