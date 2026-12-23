// 正在用输入法拼字：这时按的 Esc、↩ 是给输入法的（取消拼音、选字），不是给界面的。
// 只看 isComposing 不够：himind 窗口用的 WebKit 先说「拼完了」再送来这一下按键，isComposing 已经是 false，只有按键编号还写着 229。
// 网页里认按键的地方一律用它，不直接看 isComposing（composing.test.ts 守着；公众号原版的框单独打包，照这里另写了一份）。
export function isComposing(event: Pick<KeyboardEvent, 'isComposing' | 'keyCode'>): boolean {
  return event.isComposing || event.keyCode === 229;
}
