// 大字和墙之间的一行：整理不动了的当场说清楚、能做什么——没选模型的去选，整队停住的、有几条没成的重试。
// 不想管的收起来：同样这件事不再提，又有新的才出来。
import { useState } from 'react';
import type { WindowShell } from '../../bridge';
import { Icon } from '../../icons';
import { Button, RowButton } from '../../parts';
import type { PromptsState } from '../../prompts';
import { pickFeatureModel } from '../../settings';
import { countText } from '../../shared';
import './pageNotice.css';

const HIDDEN = 'himind.prompts.notice';

export interface Notice {
  /** 收起来时记的：同一件事的写法一样 */
  mark: string;
  text: string;
  act: 'pick' | 'retry';
}

/** 眼下该说哪一件，先说要用户动手的 */
export function noticeOf({ unset, stopped, coming }: Pick<PromptsState, 'unset' | 'stopped' | 'coming'>): Notice | null {
  if (unset) return { mark: 'unset', text: '未选择整理提示词的模型，暂时无法整理收藏中的提示词', act: 'pick' };
  if (stopped) return { mark: `stopped:${stopped}`, text: `提示词整理已暂停：${stopped}`, act: 'retry' };
  const failed = coming.filter((one) => one.phase === 'failed');
  if (!failed.length) return null;
  // 都是同一个原因才写出来
  const whys = new Set(failed.map((one) => one.problem)), why = whys.size === 1 ? failed[0]!.problem : undefined;
  return {
    mark: `failed:${failed.map((one) => one.item).sort((a, b) => a - b).join()}`,
    text: `${countText(failed.length, ' ')} 条收藏的提示词整理失败${why ? `：${why}` : ''}`, act: 'retry',
  };
}

export interface PageNoticeProps {
  shell: WindowShell;
  state: PromptsState;
  onRetry(): Promise<void>;
  openTab(tab: string): void;
}

export function PageNotice({ shell, state, onRetry, openTab }: PageNoticeProps) {
  const [hidden, setHidden] = useState(() => localStorage.getItem(HIDDEN)), [busy, setBusy] = useState(false);
  const found = state.status === 'ready' ? noticeOf(state) : null;
  if (!found || found.mark === hidden) return null;
  const retry = async () => {
    setBusy(true);
    await onRetry();
    setBusy(false);
  };
  return (
    <div className="prompt-notice" role="status" data-act={found.act}>
      <Icon name={found.act === 'pick' ? 'spark' : 'alert'} size="md" />
      <span title={found.text}>{found.text}</span>
      {found.act === 'pick' ? (
        <Button size="sm" onClick={(event) => void pickFeatureModel({ shell, feature: 'promptGather', at: event.currentTarget, openTab })}>
          选择模型
        </Button>
      ) : (
        <Button size="sm" busy={busy} onClick={() => void retry()}>
          重试
        </Button>
      )}
      <RowButton icon="close" label="不再提示" onClick={() => {
        localStorage.setItem(HIDDEN, found.mark);
        setHidden(found.mark);
      }} />
    </div>
  );
}
