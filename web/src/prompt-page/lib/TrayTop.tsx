// 摊开着的合集头上那一行：名字、几条、作者（点了打开原收藏）、日期，右边「更多」「收起」。
// 往下看的时候它停在工具栏下面，和工具栏接成一条：一百条看到一半，也知道在哪个合集里、随手就能收起。
import type { Prompt } from '../../bridge';
import { RowButton, useStuck } from '../../parts';
import type { Bundle } from '../../prompts';
import { countText } from '../../shared';
import { PromptOrigin } from './SideParts';
import './trayTop.css';

export interface TrayTopProps {
  bundle: Bundle;
  onItem(prompt: Prompt): void;
  onMore(bundle: Bundle, at: HTMLElement): void;
  onClose(): void;
}

export function TrayTop({ bundle, onItem, onMore, onClose }: TrayTopProps) {
  const { mark, stuck } = useStuck(), { key, name, prompts } = bundle;
  return (
    <>
      <div ref={mark} className="prompt-tray-mark" aria-hidden="true" />
      <header className="prompt-tray-top" data-tray-top="" data-bundle={key} data-stuck={stuck ? '' : undefined}>
        <h3>{name}</h3>
        <p className="prompt-meta">
          <span>{`${countText(prompts.length, ' ')} 条`}</span>
          <PromptOrigin prompt={prompts[0]!} onItem={onItem} />
        </p>
        <RowButton icon="more" label="更多" data-prompt-more="" onClick={(event) => onMore(bundle, event.currentTarget)} />
        <RowButton icon="close" label="收起" shortcut="Esc" onClick={onClose} />
      </header>
    </>
  );
}
