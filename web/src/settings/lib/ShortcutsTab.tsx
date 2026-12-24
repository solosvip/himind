// 设置「快捷键」（待定第 40 张）：按用途分组列出全部快捷键。白底的键点了能改（ShortcutRow），只描边的是固定的（视频、图片、鼠标和触控板）。
import { Button, showToast } from '../../parts';
import { ACTIONS, GROUPS, isChanged, resetKeys, restoreKeys, useKeymap, useKeysLoaded, type ActionId, type Group as GroupName } from '../../shortcuts';
import { Group, Row } from './Group';
import { How } from './Keys';
import { ShortcutRow } from './ShortcutRow';
import './shortcuts.css';

type Fixed = { name: string; how: readonly (string | readonly string[])[] };

/** 能改的那几组后面，跟着同一用途里改不了的 */
const FIXED: Partial<Record<GroupName, readonly Fixed[]>> = {
  浏览: [
    { name: '关闭详情、退出多选', how: [['Esc']] },
  ],
  窗口: [
    { name: '添加文件', how: [['⌘', 'O']] },
    { name: '切换到侧栏中的第 1 至 9 项', how: [['⌘', '1'], '至', ['⌘', '9']] },
  ],
};

/** 能改的那组键前面，同样管用、改不了的 */
const ALSO: Partial<Record<ActionId, readonly string[]>> = { prev: ['↑'], next: ['↓'] };

const MORE: readonly { title: string; rows: readonly Fixed[] }[] = [
  {
    title: '鼠标和触控板',
    rows: [
      { name: '选择多条', how: ['按住', ['⌘'], '点按'] },
      { name: '连续选择', how: ['按住', ['⇧'], '点按'] },
      { name: '框选', how: ['在空白处拖移'] },
      { name: '追加框选', how: ['按住', ['⌘'], '在空白处拖移'] },
      { name: '选择多条评论', how: ['按住', ['⌘'], '点按评论'] },
      { name: '放进分类', how: ['拖到侧栏的分类'] },
      { name: '移到废纸篓', how: ['拖到侧栏的废纸篓'] },
      { name: '返回、前进', how: ['双指左右轻扫'] },
      { name: '更多操作', how: ['右键点按'] },
    ],
  },
  {
    title: '视频',
    rows: [
      { name: '播放或暂停', how: [['空格']] },
      { name: '后退、前进 5 秒', how: [['←'], ['→']] },
      { name: '调高、调低音量', how: [['↑'], ['↓']] },
      { name: '静音', how: [['M']] },
      { name: '全屏', how: [['F'], '或双击画面'] },
    ],
  },
  {
    title: '图片',
    rows: [
      { name: '上一张、下一张', how: [['←'], ['→']] },
      { name: '关闭', how: [['Esc'], '或', ['空格']] },
      { name: '调大、调小', how: [['⌘', '+'], ['⌘', '-'], '或双指开合'] },
      { name: '恢复默认大小', how: [['⌘', '0']] },
    ],
  },
];

/** 改过的键存进后台，在没读到后台记着的以前点不了（和外观一样） */
export function ShortcutsTab() {
  const keymap = useKeymap();
  const loaded = useKeysLoaded();
  const changed = ACTIONS.filter((one) => isChanged(keymap, one.id)).length;
  const all = () => {
    const old = resetKeys();
    showToast(`已恢复 ${changed} 个快捷键`, { actions: [{ label: '撤销', onClick: () => restoreKeys(old) }] });
  };
  return (
    <>
      {GROUPS.map((group) => (
        <Group key={group} title={group} note={NOTES[group]} data-group={group}>
          {ACTIONS.filter((one) => one.group === group).map((one) => (
            <ShortcutRow key={one.id} id={one.id} keymap={keymap} disabled={!loaded} also={ALSO[one.id]} />
          ))}
          {(FIXED[group] ?? []).map((one) => (
            <FixedRow key={one.name} {...one} />
          ))}
        </Group>
      ))}
      {MORE.map(({ title, rows }) => (
        <Group key={title} title={title} data-group={title}>
          {rows.map((one) => (
            <FixedRow key={one.name} {...one} />
          ))}
        </Group>
      ))}
      <Group title="恢复默认" data-group="恢复默认">
        <Row label="恢复所有快捷键" desc={changed > 0 ? `已更改 ${changed} 个` : '当前均为默认设置'} data-row="恢复所有快捷键">
          <Button size="sm" disabled={!loaded || changed === 0} onClick={all}>
            全部恢复默认
          </Button>
        </Row>
      </Group>
    </>
  );
}

const NOTES: Partial<Record<GroupName, string>> = { 浏览: '白底的键可点按更改。' };

function FixedRow({ name, how }: Fixed) {
  return (
    <div className="set-row key-row" data-row={name} data-fixed="">
      <div className="set-text">
        <div className="set-label">{name}</div>
      </div>
      <div className="set-end">
        <How parts={how} />
      </div>
    </div>
  );
}
