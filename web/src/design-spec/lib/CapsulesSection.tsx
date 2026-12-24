// 玻璃上的白按钮和分段切换：单个圆按钮、图标胶囊组（中间竖分隔）、标星（按下去是星标金）、写字的格子、不能点的
import { useState } from 'react';
import { CapButton, CapSeparator, Capsule, Segmented } from '../../parts';
import { Row, Section } from './Section';

const scopes = [
  { value: 'all', label: '全部' },
  { value: 'unread', label: '未读', count: 3 },
  { value: 'star', label: '星标' },
] as const;
type Scope = (typeof scopes)[number]['value'];
/** 只有一格用不上（搜索面板的「图片」「视频」还没做时那样） */
const partly = scopes.map((one) => ({ ...one, disabled: one.value === 'unread' }));

export function CapsulesSection() {
  const [starred, setStarred] = useState(false);
  const [scope, setScope] = useState<Scope>('all');
  const [part, setPart] = useState<Scope>('all');
  const [view, setView] = useState<'list' | 'grid'>('list');
  const [byName, setByName] = useState(false);
  return (
    <Section id="capsules" title="玻璃上的按钮" note="白胶囊、很轻的贴身阴影；里面每一格悬停出浅灰圆，按住再深一点。放在工具栏和浮动按钮上。">
      <div className="ds-glass">
        <Row name="圆按钮">
          <Capsule>
            <CapButton icon="sidebar" label="显示侧栏" shortcut="⌥⌘S" data-part="cap-button" />
          </Capsule>
          <Capsule>
            <CapButton icon="more" label="更多" disabled />
          </Capsule>
          <Capsule>
            <CapButton icon="book" label="存到知识库" busy data-part="cap-button-busy" />
          </Capsule>
          <Capsule>
            <CapButton icon="sort" trail={byName ? 'az' : 'clock'} label={byName ? '按文件名排序 · 点按改为按添加时间排序' : '按添加时间排序 · 点按改为按文件名排序'} onClick={() => setByName(!byName)} data-part="cap-trail" />
          </Capsule>
        </Row>
        <Row name="图标胶囊组">
          <Capsule label="这一条">
            <CapButton icon={starred ? 'starFill' : 'star'} label={starred ? '取消标星' : '标星'} shortcut="S" tone="star" pressed={starred} onClick={() => setStarred(!starred)} data-part="cap-star" />
            <CapButton icon="tag" label="放进分类" shortcut="T" />
            <CapButton icon="book" label="存到知识库" />
            <CapSeparator />
            <CapButton icon="copy" label="复制给 AI" shortcut="⌘C" />
          </Capsule>
        </Row>
        <Row name="写字的格子">
          <Capsule>
            <CapButton icon="person">作者</CapButton>
          </Capsule>
          <Capsule>
            <CapButton variant="primary">入库</CapButton>
          </Capsule>
          <Capsule>
            <CapButton disabled>不能点</CapButton>
          </Capsule>
        </Row>
        <Row name="分段切换">
          <Segmented label="看哪些" options={scopes} value={scope} onChange={setScope} />
          <Segmented label="不能换" options={scopes} value="all" onChange={() => {}} disabled />
          <Segmented label="有一格不能选" options={partly} value={part} onChange={setPart} />
        </Row>
      </div>
      <Row name="白块里的分段切换">
        <Segmented
          label="怎么排"
          surface="block"
          options={[
            { value: 'list', label: '列表' },
            { value: 'grid', label: '卡片' },
          ]}
          value={view}
          onChange={setView}
        />
      </Row>
    </Section>
  );
}
