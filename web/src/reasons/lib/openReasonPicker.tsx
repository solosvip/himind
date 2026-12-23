// 给一条收藏挑原因的小面板（parts 的 CheckPicker），贴着「添加」那颗：勾一下立刻生效，打个新名字就加进原因表
import type { Reason } from '../../bridge';
import { CheckPicker, openPanel } from '../../parts';

export function openReasonPicker(anchor: HTMLElement, { table, item, onToggle, onCreate }: {
  table: readonly Reason[];
  item: { id: number; reasons?: readonly number[] };
  onToggle(reason: Reason, add: boolean): Promise<boolean>;
  onCreate(name: string): Promise<Reason | null>;
}) {
  openPanel(
    anchor,
    () => (
      <CheckPicker
        all={table}
        targets={[{ id: item.id, chosen: item.reasons ?? [] }]}
        words={{
          search: '搜索或新建原因',
          list: '收藏原因',
          create: (name) => `新建原因「${name}」`,
          none: '尚无原因，输入名称即可新建',
          foot: '勾选立即生效，可选多个原因',
        }}
        onToggle={onToggle}
        onCreate={onCreate}
      />
    ),
    { align: 'start', label: '为什么收' },
  );
}
