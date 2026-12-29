// 文字那一类的右边，正停在一个合集上（提示词第 07 张）：大字是合集的名字，下面出处、按钮，再下面是它的目录，一条写题目和它做什么。
// 指着目录里的一条，右头出「复制」，点了就复制它，不用点进去；点这一条别处，左边把合集摊开、停到它上，右边就读它。
import type { Prompt } from '../../bridge';
import { Button, RowButton } from '../../parts';
import type { Bundle } from '../../prompts';
import { countText } from '../../shared';
import { Copied } from './Copied';
import { Lead } from './Lead';
import { PromptOrigin, type BoxAt } from './SideParts';
import { sweep } from './sweep';
import { fadeEdges } from './wordColumns';
import './promptWords.css';
import './bundlePane.css';

export interface BundlePaneProps {
  bundle: Bundle;
  /** 摊开着 */
  spread: boolean;
  /** 左右两边一共多宽 */
  width: number;
  at: BoxAt;
  /** 刚复制过目录里的哪条 */
  said: number | null;
  onCopy(prompt: Prompt): void;
  onItem(prompt: Prompt): void;
  onMore(bundle: Bundle, at: HTMLElement): void;
  onTurn(bundle: string, on: boolean): void;
  /** 点了目录里的一条 */
  onPick(prompt: Prompt): void;
  /** 目录滚到哪了 */
  onRead(top: number): void;
}

export function BundlePane({ bundle, spread, width, at, said, onCopy, onItem, onMore, onTurn, onPick, onRead }: BundlePaneProps) {
  const { key, name, prompts } = bundle;
  return (
    <section className="prompt-read" data-bundle={key} aria-label={`合集「${name}」`}>
      <Lead id={key} text={name} terms={[]} width={width} />
      <p className="prompt-meta">
        <span>{`${countText(prompts.length, ' ')} 条`}</span>
        <PromptOrigin prompt={prompts[0]!} onItem={onItem} />
      </p>
      <div className="prompt-acts">
        <Button data-main="" onClick={() => onTurn(key, !spread)}>{spread ? '收起合集' : '展开合集'}</Button>
        <span className="prompt-marks">
          <RowButton icon="more" label="更多" data-prompt-more="" onClick={(event) => onMore(bundle, event.currentTarget)} />
        </span>
      </div>
      <div key={`list${key}`} ref={at.box} className="prompt-box"
        onScroll={(event) => {
          fadeEdges(event.currentTarget);
          onRead(event.currentTarget.scrollTop);
        }}>
        <ol className="prompt-list">
          {prompts.map((one, n) => (
            <li key={one.id} data-surface="group" data-said={one.id === said || undefined}>
              <button type="button" data-pick={one.id} onClick={() => onPick(one)}>
                <i aria-hidden="true">{n + 1}</i>
                <b><span className="prompt-run">{one.title}</span></b>
                {one.line && <span><span className="prompt-run">{one.line}</span></span>}
              </button>
              <Button size="sm" className="prompt-list-copy" aria-label={`复制「${one.title}」`}
                onClick={(event) => {
                  onCopy(one);
                  sweep(event.currentTarget.parentElement!.querySelectorAll<HTMLElement>('.prompt-run'));
                }}>
                <Copied said={one.id === said} quiet />
                <span>{one.id === said ? '已复制' : '复制'}</span>
              </Button>
            </li>
          ))}
        </ol>
      </div>
    </section>
  );
}
