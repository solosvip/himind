// 列表的行：悬停、选中（焦点在这一栏 / 在别的栏）、按下都是同一种灰块；行之间一条细线，灰块上下的线藏掉。行里带小按钮，按它整行不算按下。
// 通栏的行（推文列表）：直角、灰底铺到两边、线一直在。
// 侧栏的行：同一种灰块，导航的图标是强调色
import { useState } from 'react';
import { ListRow, NavRow, openMenu, RowButton, RowList } from '../../parts';
import { Row, Section } from './Section';

const rows = ['把会议录音直接拖进去，3 分钟出纪要', '黄昏街拍的提示词', '一人公司第一年的复盘', '免费抠图的网站', '普通人用 AI 做旅行规划', '读书笔记怎么整理'];

const navRows = [
  { key: 'x', icon: 'x', label: 'X', count: 12, tone: 'accent' },
  { key: 'all', icon: 'stack', label: '全部推文', count: 5242 },
  { key: 'closed', icon: 'folder', label: '收着的分类', count: 16, expanded: false },
  { key: 'open', icon: 'folder', label: '展开的分类', count: 9, expanded: true },
  { key: 'trash', icon: 'trash', label: '废纸篓' },
] as const;

export function RowsSection() {
  const [selected, setSelected] = useState(1);
  const [flush, setFlush] = useState(1);
  const [nav, setNav] = useState<string>('all');
  return (
    <>
    <Section id="nav-rows" title="侧栏的行" note="30 高，灰块上下各缩 1，挨着的两行中间留一道缝；导航（知识库、各来源）的图标是强调色，选中也不变；下面那一栏有一行选着时，来源那一行退成浅一档。有子分类的名字后面一个淡淡的小箭头，收着朝右、展开朝下。">
      <Row name="侧栏的行">
        <div className="ds-nav-rows" data-part="nav-rows">
          {navRows.map((row) => (
            <NavRow key={row.key} icon={row.icon} label={row.label} count={'count' in row ? row.count : undefined} tone={'tone' in row ? row.tone : 'plain'}
              expanded={'expanded' in row ? row.expanded : undefined}
              selected={row.key === nav ? true : row.key === 'x' ? 'quiet' : false} onClick={() => setNav(row.key)} />
          ))}
        </div>
      </Row>
    </Section>
    <Section id="rows" title="列表的行" note="按下的那一刻就是选中的灰，不等松手；第 5 行是「选中，但焦点在别的栏」的淡一档。右键没选中的那条：选中不变，那一条画一圈强调色的框。">
      <RowList className="ds-row-list" aria-label="列表的行">
        {rows.map((text, i) => (
          <ListRow key={text} selected={i === selected ? true : i === 4 ? 'quiet' : false} onClick={() => setSelected(i)}
            onContextMenu={(event) => {
              event.preventDefault();
              openMenu({ x: event.clientX, y: event.clientY }, [{ label: '打开', shortcut: '空格' }, { kind: 'separator' }, { label: '移到废纸篓', danger: true }], { target: event.currentTarget });
            }}
            data-part="list-row"
          >
            <div className="ds-list-row">
              <span>{text}</span>
              <RowButton icon="more" label="更多" />
            </div>
          </ListRow>
        ))}
      </RowList>
    </Section>
    <Section id="rows-flush" title="通栏的行" note="推文列表用：一条细线分开，灰底直角、铺到这一栏两边，比圆角块浅一档；线一直在，灰底正好从一条线铺到下一条线。第 3 行是「选中，但焦点在别的栏」。">
      <RowList className="ds-row-list ds-row-flush" aria-label="通栏的行">
        {rows.slice(0, 4).map((text, i) => (
          <ListRow key={text} flush selected={i === flush ? true : i === 2 ? 'quiet' : false} onClick={() => setFlush(i)} data-part="list-row-flush">
            <div className="ds-list-row">
              <span>{text}</span>
              <RowButton icon="more" label="更多" />
            </div>
          </ListRow>
        ))}
      </RowList>
    </Section>
    </>
  );
}
