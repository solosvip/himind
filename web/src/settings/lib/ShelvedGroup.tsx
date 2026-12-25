// 设置「GitHub」的「已停用的分类」（GitHub这条线第 17 张）：侧栏里停用的都在这里，能再启用；一个都没有时整组不出现。
import { useEffect, useState } from 'react';
import type { ShelvedCategory, WindowShell } from '../../bridge';
import { Button, showToast, useNow } from '../../parts';
import { Group, Row } from './Group';
import { dayText } from './scheduleText';
import { useRemote, valueOf } from './useRemote';

const MINUTE = 60_000;

export function ShelvedGroup({ shell, online }: { shell: WindowShell; online: boolean | null }) {
  const { remote, reload } = useRemote('停用的分类', () => shell.categories.shelf(), { online });
  const [busy, setBusy] = useState<number | null>(null);
  const now = useNow(MINUTE);
  // 名单变了（撤销了停用、从别处启用）
  useEffect(() => shell.subscribe((event) => void (event.type === 'categories' && reload())), [shell, reload]);
  const shelved = (valueOf(remote) ?? []).filter((one) => one.source === 'github');
  if (!shelved.length) return null;

  const start = async (one: ShelvedCategory) => {
    setBusy(one.id);
    const result = await shell.categories.unshelve(one.id);
    setBusy(null);
    if (result.ok) showToast(`已启用分类「${one.name}」`, { icon: 'check' });
    else showToast(`启用失败：${result.reason === 'offline' ? '无法连接后台' : result.message}`, { icon: 'alert' });
    void reload();
  };
  return (
    <Group title="已停用的分类" note="AI 不会将项目归入停用的分类。启用后回到侧栏原来的位置，停用时移走的项目不会移回。" data-group="已停用的分类">
      {shelved.map((one) => (
        <Row key={one.id} label={one.name} data-row={one.name}
          desc={[`${dayText(one.at, now)}停用`, one.children.length ? `含子分类 ${one.children.join('、')}` : ''].filter(Boolean).join(' · ')}>
          <Button size="sm" busy={busy === one.id} disabled={online === false || busy !== null} onClick={() => void start(one)}>
            启用
          </Button>
        </Row>
      ))}
    </Group>
  );
}
