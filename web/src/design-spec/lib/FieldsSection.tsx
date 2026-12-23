// 输入框、开关和滑块：搜索框（白块上、玻璃上、带快捷键提示）、表单框（空的、写了的、写错的、不能改的）、大字输入行、开关、滑块（能拖的、不能拖的）
import { useState } from 'react';
import { BigInput, SearchField, Slider, Switch, TextArea, TextInput } from '../../parts';
import { Row, Section } from './Section';

export function FieldsSection() {
  const [query, setQuery] = useState('');
  const [glassQuery, setGlassQuery] = useState('');
  const [port, setPort] = useState('17861');
  const [name, setName] = useState('');
  const [big, setBig] = useState('');
  const [on, setOn] = useState(true);
  const [off, setOff] = useState(false);
  const [level, setLevel] = useState(80);
  const [kept, setKept] = useState(80);
  return (
    <Section id="fields" title="输入框、开关和滑块" note="聚焦时一律白底加一条细边，不要彩色光圈。搜索框有字时右边一个清除；按 Esc 也清空。">
      <Row name="搜索框">
        <SearchField label="搜索作者或内容" placeholder="搜索作者或内容" value={query} onChange={setQuery} shortcut="⌘F" data-part="search" />
      </Row>
      <div className="ds-glass">
        <Row name="玻璃上的搜索框">
          <SearchField label="搜索全部内容" placeholder="搜索全部内容" surface="glass" value={glassQuery} onChange={setGlassQuery} />
        </Row>
      </div>
      <Row name="表单框">
        <TextInput aria-label="名字" placeholder="写个名字" value={name} onChange={(e) => setName(e.target.value)} />
        <TextInput aria-label="端口" value={port} invalid={!/^\d{1,5}$/.test(port)} onChange={(e) => setPort(e.target.value)} />
        <TextInput aria-label="写错的" defaultValue="写错了" invalid />
        <TextInput aria-label="不能改的" defaultValue="不能改" disabled />
        <TextArea aria-label="能写几行的" rows={3} defaultValue={'能写几行的：\n高照写的行数，写多了在里面滚。'} />
      </Row>
      <Row name="大字输入行">
        <BigInput aria-label="搜索" placeholder="搜索、跳到某处、执行命令" value={big} onChange={(e) => setBig(e.target.value)} />
      </Row>
      <Row name="开关">
        <Switch label="开着的开关" checked={on} onChange={setOn} />
        <Switch label="关着的开关" checked={off} onChange={setOff} />
        <Switch label="不能拨（开着）" checked disabled onChange={() => {}} />
        <Switch label="不能拨（关着）" checked={false} disabled onChange={() => {}} />
      </Row>
      <Row name="滑块">
        <div className="ds-slider" data-part="slider">
          <Slider label="清晰度" value={level} min={70} max={95} startLabel="节省空间" endLabel={`高清 · 存的是 ${kept}`} onInput={setLevel} onCommit={setKept} />
        </div>
        <div className="ds-slider">
          <Slider label="不能拖的滑块" value={80} min={70} max={95} startLabel="节省空间" endLabel="高清" disabled onInput={() => {}} onCommit={() => {}} />
        </div>
      </Row>
    </Section>
  );
}
