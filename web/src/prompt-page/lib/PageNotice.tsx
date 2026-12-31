// 墙上面的一行：整理不动了的当场说清楚、能做什么——没选模型的去选，整队停住的、有几条没成的重试；都好好的，
// 没给「自动归类」选模型的也说一声（新收藏里的不会自己认出来）。不想管的收起来：同样这件事不再提，又有新的才出来。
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
  /** 收起来时记的：冒号前面是哪一种，同一件事的写法一样 */
  mark: string;
  text: string;
  /** 要给哪样功能选模型；null 是点「重试」 */
  pick: 'promptGather' | 'quickDecide' | null;
}

/** 眼下该说哪一件，先说要用户动手的；收起来的跳过。没选整理的模型、整队停住的时候，别的都先不提 */
export function noticeOf(state: Pick<PromptsState, 'unset' | 'stopped' | 'coming' | 'manual' | 'off'>, hidden: readonly string[] = []): Notice | null {
  return noticesOf(state).find((one) => !hidden.includes(one.mark)) ?? null;
}

function noticesOf({ unset, stopped, coming, manual, off }: Parameters<typeof noticeOf>[0]): Notice[] {
  if (unset) return [{ mark: 'unset', text: '未选择整理提示词的模型，暂时无法整理收藏中的提示词', pick: 'promptGather' }];
  if (stopped) return [{ mark: `stopped:${stopped}`, text: `提示词整理已暂停：${stopped}（稍后自动重试）`, pick: null }];
  const failed = coming.filter((one) => one.phase === 'failed'), some: Notice[] = [];
  if (failed.length) {
    // 都是同一个原因才写出来
    const whys = new Set(failed.map((one) => one.problem)), why = whys.size === 1 ? failed[0]!.problem : undefined;
    const mark = `failed:${failed.map((one) => one.item).sort((a, b) => a - b).join()}`;
    some.push({ mark, text: `${countText(failed.length, ' ')} 条收藏的提示词整理失败${why ? `：${why}` : ''}`, pick: null });
  }
  // 他自己关掉的不再说
  if (manual && !off) some.push({ mark: 'manual', text: '未选择自动归类的模型，新收藏中的提示词不会自动识别', pick: 'quickDecide' });
  return some;
}

const sortOf = (mark: string) => mark.split(':')[0];
/** 又收起一件：一种只记最近那一件，别的种照旧记着 */
export const hide = (hidden: readonly string[], mark: string) => [...hidden.filter((one) => sortOf(one) !== sortOf(mark)), mark];

function readHidden(): string[] {
  try {
    const kept: unknown = JSON.parse(localStorage.getItem(HIDDEN) ?? '[]');
    return Array.isArray(kept) ? kept.map(String) : [];
  } catch {
    return [];
  }
}

export interface PageNoticeProps {
  shell: WindowShell;
  state: PromptsState;
  onRetry(): Promise<void>;
  openTab(tab: string): void;
}

export function PageNotice({ shell, state, onRetry, openTab }: PageNoticeProps) {
  const [hidden, setHidden] = useState(readHidden), [busy, setBusy] = useState(false);
  const found = state.status === 'ready' ? noticeOf(state, hidden) : null;
  if (!found) return null;
  const { mark, text, pick } = found;
  const retry = async () => {
    setBusy(true);
    await onRetry();
    setBusy(false);
  };
  return (
    <div className="prompt-notice" role="status" data-pick={pick ?? undefined}>
      <Icon name={pick ? 'spark' : 'alert'} size="md" />
      <span title={text}>{text}</span>
      {pick ? (
        <Button size="sm" onClick={(event) => void pickFeatureModel({ shell, feature: pick, at: event.currentTarget, openTab })}>
          选择模型
        </Button>
      ) : (
        <Button size="sm" busy={busy} onClick={() => void retry()}>
          重试
        </Button>
      )}
      <RowButton icon="close" label="不再提示" onClick={() => {
        const next = hide(hidden, mark);
        localStorage.setItem(HIDDEN, JSON.stringify(next));
        setHidden(next);
      }} />
    </div>
  );
}
