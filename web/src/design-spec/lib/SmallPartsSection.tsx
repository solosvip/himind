// 行里的小按钮、标签胶囊（搜索条件里带头像的作者、正在挑的「＋」）、搜到的词标黄、数字胶囊、文件的类型角标、首字方块、状态小点、
// 勾选框、进度条、状态标记（设置里有状态的行左边，待定第 35 张）、分区标题条（评论区、说明书）、空状态
import { useState } from 'react';
import {
  AddTag, Avatar, Button, CheckBox, CheckRow, Count, EmptyState, FileBadge, LetterBadge, Marked, Progress, RowButton, SectionBar, StatusDot, StatusMark, Tag,
} from '../../parts';
import { Row, Section } from './Section';

export function SmallPartsSection() {
  const [tags, setTags] = useState(['工具', '写作', '一人公司']);
  const [liked, setLiked] = useState(true);
  const [kept, setKept] = useState(true);
  return (
    <Section id="small" title="小按钮、胶囊、小点">
      <Row name="行里的小按钮">
        <RowButton icon="more" label="更多" data-part="row-button" />
        <RowButton icon="star" label="标星" tone="star" pressed={liked} onClick={() => setLiked(!liked)} />
        <RowButton icon="copy" label="复制" size="sm" />
        <RowButton icon="trash" label="移到废纸篓" disabled />
        <RowButton icon="retry" label="重新抓取" busy data-part="row-button-busy" />
      </Row>
      <Row name="标签胶囊">
        <Tag>只是写着</Tag>
        <Tag icon="tag" onClick={() => {}}>
          整颗能点
        </Tag>
        <Tag icon="tag" pressed onClick={() => {}}>
          挑中的
        </Tag>
        {tags.map((tag) => (
          <Tag key={tag} icon="tag" onClick={() => {}} onRemove={() => setTags(tags.filter((t) => t !== tag))} removeLabel={`移除分类：${tag}`}>
            {tag}
          </Tag>
        ))}
        <Tag icon="tag" unsure nameTip="放进「AI 工具」" onClick={() => {}} onRemove={() => {}} removeLabel="不是「AI 工具」">
          可能是 AI 工具
        </Tag>
        <AddTag onClick={() => setTags([...tags, `新分类 ${tags.length + 1}`])}>分类</AddTag>
      </Row>
      <Row name="搜索条件">
        <Tag lead={<Avatar src={null} name="工具箱阿木" size="xs" />} onRemove={() => {}} removeLabel="移除作者：工具箱阿木">
          工具箱阿木
        </Tag>
        <Tag icon="clock" onRemove={() => {}} removeLabel="移除收藏时间：上个月">
          上个月
        </Tag>
        <AddTag pressed onClick={() => {}}>
          作者
        </AddTag>
        <span className="ds-caption" data-part="marked">
          <Marked text="讲讲提示词工程 Prompt" words={['提示词', 'prompt']} />
        </span>
      </Row>
      <Row name="数字胶囊">
        <Count value={3} />
        <Count value={28} />
        <Count value={1280} />
      </Row>
      <Row name="文件的类型角标">
        <FileBadge ext="PDF" />
        <FileBadge ext="MD" />
        <FileBadge ext="TXT" />
        <FileBadge ext="PDF" big />
        <FileBadge ext="MD" big />
      </Row>
      <Row name="首字方块">
        <LetterBadge name="冲煮计时小程序" />
        <LetterBadge name="brew timer" />
      </Row>
      <Row name="状态小点">
        <span className="ds-inline">
          <StatusDot state="waiting" label="排着队" /> 排着队
        </span>
        <span className="ds-inline">
          <StatusDot state="running" label="处理中" /> 处理中
        </span>
        <span className="ds-inline">
          <StatusDot state="failed" label="失败了" /> 失败了
        </span>
      </Row>
      <Row name="勾选框">
        <CheckRow className="ds-check" checked={kept} onChange={setKept} data-part="check-box">
          点这一行勾上、去掉
        </CheckRow>
        <CheckRow kind="inline" checked={kept} onChange={setKept}>
          并排的一个
        </CheckRow>
        <span className="ds-inline">
          <CheckBox checked={false} /> 没勾
        </span>
      </Row>
      <Row name="进度条">
        <Progress value={40} label="下载进度" />
        <span className="ds-wide" data-part="progress-lg">
          <Progress value={35} size="lg" label="已处理" />
        </span>
      </Row>
      <Row name="状态标记">
        <span className="ds-inline" data-part="status-mark">
          <StatusMark state="done" /> 已完成
        </span>
        <span className="ds-inline">
          <StatusMark state="progress" value={60} label="示例的进度" /> 正在下载
        </span>
        <span className="ds-inline">
          <StatusMark state="busy" /> 正在核对
        </span>
        <span className="ds-inline">
          <StatusMark state="attention" /> 已暂停
        </span>
        <span className="ds-inline">
          <StatusMark state="failed" /> 下载失败
        </span>
        <span className="ds-inline">
          <StatusMark state="idle" /> 未下载
        </span>
      </Row>
      <Row name="分区标题条">
        <div className="ds-section-bar" data-part="section-bar">
          <SectionBar>
            <h2>说明书</h2>
            <span className="section-bar-note">约 6 分钟读完</span>
            <Button variant="plain">翻译</Button>
          </SectionBar>
        </div>
      </Row>
      <Row name="空状态">
        <div data-part="empty-state">
          <EmptyState icon="trash" title="废纸篓为空" note="移到废纸篓的内容保留在此处，不会自动清空，可随时放回。" />
        </div>
      </Row>
    </Section>
  );
}
