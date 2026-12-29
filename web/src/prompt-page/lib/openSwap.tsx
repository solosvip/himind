// 打开「更换图片」的小面板（提示词第 13 张）：点了就去要能换成哪几张。多半一眨眼就回来，回来再开，一打开就是最后那么大；慢的先开着等。
import type { Prompt } from '../../bridge';
import { layerOpen, openPanel } from '../../parts';
import type { PromptChanges } from '../../prompts';
import { SwapPanel } from './SwapPanel';
import { swapName } from './swapWords';

/** 等这么久还没回来，先开着 */
const SOON_MS = 200;

export interface SwapOptions {
  prompt: Prompt;
  /** 贴着谁：等回来以后再问，那时墙可能重画过 */
  at(): HTMLElement | null;
  align: 'start' | 'end';
  /** 在墙上点右键打开的：点在哪 */
  spot?: { x: number };
  changes: Pick<PromptChanges, 'pictures' | 'swap'>;
}

export async function openSwap({ prompt, at, align, spot, changes }: SwapOptions): Promise<void> {
  const title = swapName(prompt), asked = changes.pictures(prompt, title);
  const first = await Promise.race([asked, new Promise<undefined>((done) => setTimeout(done, SOON_MS))]);
  const place = at();
  // 没要到的已经说过了；等的这一会儿又打开了别的，就算了
  if (first === null || !place || layerOpen()) return;
  openPanel(place, (close) => (
    <SwapPanel {...{ title, first, asked, close }} name={prompt.title} kind={prompt.kind} onPick={(to) => changes.swap(prompt, to, title)} />
  ), { align, label: title, spot });
}
