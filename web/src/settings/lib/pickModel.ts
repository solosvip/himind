// 不进设置，当场给一样功能选模型（GitHub这条线第 19 张）：GitHub 首页的「选择模型」按钮点开是一个菜单，列的和设置「功能分配」那个下拉框一样，
// 选完还在原来那一页（选给自动归类、还没同意过发给它的，和设置里一样先问一句）。一个能用的都没有时到设置「模型」去登录或添加；
// 要选用它的哪个模型、思考深度，菜单最下面能去设置「AI 功能」。
import type { AIFeature, WindowShell } from '../../bridge';
import { openMenu, showToast, type MenuEntry } from '../../parts';
import { askToUse } from './askToUse';
import { chatgptOption } from './chatgpt';
import { featureOptions } from './localTools';

export interface PickModel {
  shell: Pick<WindowShell, 'ai' | 'chatgpt'>;
  feature: AIFeature;
  /** 菜单挨着哪颗按钮 */
  at: HTMLElement;
  openTab(tab: string): void;
  /** 菜单最上面写给谁选：按钮自己写着「选择模型」的不用 */
  title?: string;
  /** 选好了 */
  onPicked?(): void;
}

export async function pickFeatureModel({ shell, feature, at, openTab, title, onPicked }: PickModel): Promise<void> {
  const [ai, account] = await Promise.all([shell.ai.list(), shell.chatgpt.state()]);
  if (!ai.ok) return void showToast(ai.reason === 'offline' ? '无法连接后台，无法选择模型' : `无法读取模型：${ai.message}`, { icon: 'alert' });
  const chosen = ai.value.uses[feature] ?? '';
  const options = featureOptions(ai.value, feature, chosen, chatgptOption(account.ok ? account.value : undefined, chosen));
  const use = async (id: string, name: string) => {
    const allowed = await askToUse(ai.value, feature, id);
    if (!allowed) return;
    const result = await shell.ai.use(feature, id, allowed);
    if (!result.ok) return void showToast(result.reason === 'offline' ? '无法连接后台，未能选择模型' : `未能选择模型：${result.message}`, { icon: 'alert' });
    showToast(`已选择 ${name}`, { icon: 'check' });
    onPicked?.();
  };
  const entries = options.flatMap((one): MenuEntry[] => {
    if ('heading' in one) return [{ kind: 'heading', label: one.heading }];
    return one.value ? [{ label: one.label, radio: true, checked: one.value === chosen, onSelect: () => void use(one.value, one.label) }] : [];
  });
  if (!entries.some((one) => 'onSelect' in one)) return openTab('模型');
  const head: MenuEntry[] = title ? [{ kind: 'heading', label: title }, { kind: 'separator' }] : [];
  openMenu(at, [...head, ...entries, { kind: 'separator' }, { label: '更多选项', onSelect: () => openTab('AI 功能') }], { align: 'end' });
}
