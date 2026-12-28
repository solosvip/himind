// 菜单、下拉选择、悬停说明：「更多」菜单（图标、快捷键、打勾、下一级、灰掉的、危险的、小标题）、右键菜单、下拉选择；
// 只有图标的按钮停一会儿出悬停说明。选了哪一项写在旁边，检查靠它看菜单真的执行了。
// 小面板（第 13 张工单）：贴着按钮展开的一块浅玻璃，拿「放进分类」和起名、改名的做样子（勾了、改了只在这一页，不碰数据）
// 搜索面板、⌘K 的框（第 18、19 张工单）：弹在窗口上方正中，顶上一行大字、下面一列（组名，↑↓ 挑着的垫灰；右边写是哪一种，或者下面一行灰字、右边一颗键帽）、底下按键说明
import { useState, type MouseEvent } from 'react';
import { openCategoryPicker } from '../../categories';
import { Icon } from '../../icons';
import {
  BigInput, CapButton, Capsule, Keycap, openMenu, openNamePanel, Palette, PaletteFoot, PaletteHeading, PaletteList, PaletteRow, PaletteTop, Select,
  type MenuEntry,
} from '../../parts';
import { Row, Section } from './Section';

const schedules = [
  { value: 'idle', label: '电脑空闲时' },
  { value: 'six', label: '每 6 小时' },
  { value: 'night', label: '每天凌晨 3 点' },
  { value: 'manual', label: '只手动' },
] as const;
type Schedule = (typeof schedules)[number]['value'];

export function FloatSection() {
  const [picked, setPicked] = useState('还没选');
  const [sort, setSort] = useState('按添加时间');
  const [schedule, setSchedule] = useState<Schedule>('idle');
  const [palette, setPalette] = useState(false);
  const [hi, setHi] = useState(0);
  const pick = (label: string) => () => setPicked(label);
  const sorts = ['按添加时间', '按发布时间', '按作者'];
  const more: MenuEntry[] = [
    { kind: 'heading', label: '这一条' },
    { label: '标为已读', icon: 'unread', shortcut: 'U', onSelect: pick('标为已读') },
    { label: '标星', icon: 'star', shortcut: 'S', onSelect: pick('标星') },
    { label: '放进分类', icon: 'tag', shortcut: 'T', disabled: true },
    { kind: 'separator' },
    { label: '排序方式', icon: 'sort', value: sort, submenu: sorts.map((s) => ({ label: s, checked: s === sort, radio: true, onSelect: () => setSort(s) })) },
    { label: '复制路径给 AI', icon: 'copy', shortcut: '⌘C', onSelect: pick('复制路径给 AI') },
    { kind: 'separator' },
    { label: '移到废纸篓', icon: 'trash', shortcut: '⌘⌫', danger: true, onSelect: pick('移到废纸篓') },
  ];
  const context = (event: MouseEvent) => {
    event.preventDefault();
    openMenu({ x: event.clientX, y: event.clientY }, more);
  };
  return (
    <Section id="float" title="菜单和悬停说明" note="菜单是自己画的浅色玻璃，键盘能走；靠窗口边时往里弹。只有图标的按钮停一会儿出悬停说明，挪到旁边的按钮马上换过去。">
      <div className="ds-glass">
        <Row name="「更多」菜单">
          <Capsule>
            <CapButton icon="more" label="更多" onClick={(event) => openMenu(event.currentTarget, more)} data-part="menu-button" />
          </Capsule>
          <span className="ds-caption" data-part="menu-result">
            选了：{picked}
          </span>
        </Row>
        <Row name="悬停说明">
          <Capsule label="悬停说明">
            <CapButton icon="star" label="标星" shortcut="S" data-part="tip-a" />
            <CapButton icon="tag" label="放进分类" shortcut="T" data-part="tip-b" />
            <CapButton icon="book" label="存到知识库" />
          </Capsule>
        </Row>
      </div>
      <Row name="右键菜单">
        <div className="ds-context" onContextMenu={context} data-part="context-area">
          在这里点右键
        </div>
      </Row>
      <Row name="下拉选择">
        <Select label="什么时候整理" options={schedules} value={schedule} onChange={setSchedule} />
        <Select label="用不上的" options={schedules} value="manual" onChange={() => {}} disabled />
      </Row>
      <div className="ds-glass">
        <Row name="小面板">
          <Capsule>
            <CapButton icon="tag" label="放进分类" onClick={(event) => openCategoryPicker(event.currentTarget, SAMPLE_PICK)} data-part="panel-button" />
            <CapButton icon="pencil" label="重命名" onClick={(event) => openNamePanel(event.currentTarget, SAMPLE_NAME)} />
          </Capsule>
        </Row>
        <Row name="搜索面板、⌘K 的框">
          <Capsule>
            <CapButton icon="search" label="打开面板" onClick={() => setPalette(true)} data-part="palette-button" />
          </Capsule>
        </Row>
      </div>
      <Palette open={palette} onClose={() => setPalette(false)} label="面板的样子">
        <PaletteTop>
          <Icon name="search" size="lg" />
          <BigInput placeholder="在 X 中搜索" aria-label="面板里的字" autoFocus onKeyDown={(event) => event.key === 'Escape' && setPalette(false)} />
        </PaletteTop>
        <PaletteList>
          <PaletteHeading>搜索面板：右边写是哪一种</PaletteHeading>
          {['生图提示词', '上个月', '今年'].map((name, n) => (
            <PaletteRow key={name} lead={<Icon name={n ? 'clock' : 'tag'} size="md" />} title={name} sub={n ? '收藏时间' : '分类'} hi={n === hi} onPick={() => setPalette(false)} onHover={() => setHi(n)} />
          ))}
          <PaletteHeading>⌘K：下面一行灰字、右边平时按什么</PaletteHeading>
          <PaletteRow lead={<Icon name="star" size="md" />} title="标星" shortcut="S" hi={hi === 3} onPick={() => setPalette(false)} onHover={() => setHi(3)} />
          <PaletteRow lead={<Icon name="tag" size="md" />} title="生图提示词" note="分类 · 132 条推文" hi={hi === 4} onPick={() => setPalette(false)} onHover={() => setHi(4)} />
        </PaletteList>
        <PaletteFoot>
          <span>
            <Keycap>↩</Keycap>选
          </span>
          <span className="grow" />
          <span>
            <Keycap>esc</Keycap>关闭
          </span>
        </PaletteFoot>
      </Palette>
    </Section>
  );
}

/** 改名的小面板里的样子 */
const SAMPLE_NAME = { title: '重命名', name: '生图提示词', label: '「生图提示词」的新名称', longest: 30, onSave: async () => true };

/** 小面板里的样子：三个分类，这一条在第二个里 */
const SAMPLE_PICK = {
  categories: [
    { id: 1, name: '生图提示词', initials: 'sttsc', icon: null, parent: null },
    { id: 2, name: 'AI 工具', initials: 'agj', icon: null, parent: null },
    { id: 3, name: '写作方法', initials: 'xzff', icon: null, parent: null },
  ],
  counts: new Map([
    [1, 132],
    [2, 99],
    [3, 94],
  ]),
  targets: [{ id: 1, categories: [2] }],
  onToggle: async () => true,
  onCreate: async (name: string) => ({ id: 4, name, initials: '', icon: null, parent: null }),
};
