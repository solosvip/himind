import { nativeTransport } from './native';
import { createShell, type WindowShell } from './shell';

/** 在 himind 里接真外框；不在（后台浏览器里的检查、开发时）接假外框。假外框打包成单独一块，在 himind 里不加载 */
export async function connectShell(): Promise<WindowShell> {
  const native = nativeTransport();
  if (native) return createShell(native);
  const [{ fakeTransport }, { fakeFirstRun }] = await Promise.all([import('./fake/fakeShell'), import('./fake/fakeSetup')]);
  // 地址带 ?first 时假装第一次打开 himind（第 1 段第 36 张）：先问资料库放哪
  return createShell(fakeFirstRun(fakeTransport()));
}
