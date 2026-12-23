// 焦点在原版的框里时按的键交给窗口（frame.ts 用，公众号、普通网页的原版都一样）。和 frame.ts 一起打包，窗口那边不引用这里。
import { forwards, frameCombo, PRESSABLE, TYPING } from './frameKeys';
import { frameKey, parseFrameKeys } from './frameProtocol';

/** 焦点在框里时按的键：外面说归窗口的交出去（框里不再按它本来的意思做），别的照框里的 */
export function passKeys(say: (message: object) => void): void {
  let wanted: ReadonlySet<string> = new Set();
  window.addEventListener('message', (event) => {
    if (event.source !== window.parent) return;
    const combos = parseFrameKeys(event.data);
    if (combos) wanted = new Set(combos);
  });
  document.addEventListener('keydown', (event) => {
    if (event.defaultPrevented) return;
    const target = event.target instanceof Element ? event.target : null;
    const facts = {
      combo: frameCombo(event),
      // 照 parts 的 isComposing（这个框单独打包，不引用窗口那边）：WebKit 拼完那一下 isComposing 已经是 false，按键编号还是 229
      composing: event.isComposing || event.keyCode === 229 || event.key === 'Process',
      typing: !!target?.closest(TYPING),
      pressable: !!target?.closest(PRESSABLE),
      textSelected: (getSelection()?.toString().trim() ?? '') !== '',
    };
    if (!forwards(facts, wanted)) return;
    event.preventDefault();
    say(frameKey(event));
  });
}
