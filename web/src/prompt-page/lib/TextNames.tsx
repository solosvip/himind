// 文字那一类左边那一列的一行：一条提示词的题目（Name），点了就是复制它；一个合集（SetName，提示词第 07 张），点了在它下面摊开，再点收起。
// Tab 只停在正读着的那一行上，在这一列里用 ↑ ↓ 换；鼠标点了不留焦点，不然空格就按到它了。
import { memo, type MouseEvent, type ReactNode } from 'react';
import type { Prompt } from '../../bridge';
import { Icon } from '../../icons';
import { useStuck, Words } from '../../parts';
import { hitsIn, type Bundle } from '../../prompts';
import { countText } from '../../shared';
import { Copied } from './Copied';
import { Hits } from './PromptWords';
import './textNames.css';

interface RowProps {
  row: string;
  /** 正读着它 */
  on: boolean;
}

const rowProps = ({ row, on }: RowProps) => ({
  type: 'button' as const, className: 'prompt-name', 'data-row': row, 'data-on': on || undefined, 'aria-current': on || undefined, tabIndex: on ? 0 : -1,
  onMouseDown: (event: MouseEvent) => event.preventDefault(),
});

export interface NameProps extends RowProps {
  prompt: Prompt;
  terms: readonly string[];
  said: boolean;
  onCopy(prompt: Prompt): void;
}

export const Name = memo(function Name({ prompt, terms, said, onCopy, ...at }: NameProps) {
  return (
    <button {...rowProps(at)} data-prompt={prompt.id} data-said={said || undefined} onClick={() => onCopy(prompt)}>
      <span>
        {hitsIn(prompt.title, terms).length ? <Hits text={prompt.title} terms={terms} /> : <Words text={prompt.title} />}
        {at.on && (
          <span className="prompt-name-copy">
            <Copied said={said} />
          </span>
        )}
      </span>
    </button>
  );
});

export interface SetNameProps extends RowProps {
  bundle: Bundle;
  /** 摊开着 */
  spread: boolean;
  onTurn(bundle: string, on: boolean): void;
  /** 里面的几行 */
  children?: ReactNode;
}

export function SetName({ bundle: { key, name, prompts }, spread, onTurn, children, ...at }: SetNameProps) {
  const { mark, stuck } = useStuck(), count = countText(prompts.length, ' ');
  return (
    <div className="prompt-name-set" data-set={at.row} data-spread={spread || undefined} data-stuck={(spread && stuck) || undefined}>
      <div ref={mark} aria-hidden="true" />
      <button {...rowProps(at)} data-bundle={key} aria-expanded={spread} aria-label={`合集「${name}」，${count} 条`}
        // 连着点两下的第二下不算：摊开了又马上收起来
        onClick={(event) => event.detail < 2 && onTurn(key, !spread)}>
        <span>
          <Words text={name} />
          <span className="prompt-name-count">
            <span>{count}</span>
            <Icon name={spread ? 'up' : 'down'} size="md" />
          </span>
        </span>
      </button>
      {spread && (
        <div className="prompt-names-in">
          <div>{children}</div>
        </div>
      )}
    </div>
  );
}
