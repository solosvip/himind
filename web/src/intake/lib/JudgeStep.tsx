// 进知识库第 1 步「判断」（新原型 入库.js 的 judge）：AI 照知识库的规则定好的几项，你改完了再编译——
// 原文（标题）；条目类型（一排几选一）；放进分类（下拉）；标签（点 × 去掉，在后面打字回车加一个，焦点留在框里接着打）；
// 查重（有相近的条目：说是哪条，选更新已有条目 / 合并 / 新建条目；没有就是「✓ 没有重复条目」）；相关条目（勾上的才加，两边都写进「相关」）。
// 每一项下面一句为什么这样定。改了什么都是原地重画，不整块滑进来，焦点不跳。
import { useState } from 'react';
import { DUP_CHOICES, type Kb, type KbPlan } from '../../bridge';
import { Icon } from '../../icons';
import { CheckRow, isComposing, Segmented, Select, Tag } from '../../parts';

export interface JudgeStepProps {
  kb: Kb;
  plan: KbPlan;
  onChange(plan: KbPlan): void;
}

export function JudgeStep({ kb, plan, onChange }: JudgeStepProps) {
  const [typing, setTyping] = useState('');
  const change = (part: Partial<KbPlan>) => onChange({ ...plan, ...part });
  const addTag = () => {
    const tag = typing.trim().replace(/^#/, '');
    setTyping('');
    if (tag && !plan.tags.includes(tag)) change({ tags: [...plan.tags, tag] });
  };
  return (
    <div className="ing-judge">
      <div className="ing-src">
        <Icon name="link" size="md" />
        原文：<b>{plan.title}</b>
      </div>
      <Field label="条目类型" why={plan.why.type}>
        <Segmented options={kb.types.map((type) => ({ value: type, label: type }))} value={plan.type} surface="block" label="条目类型" onChange={(type) => change({ type })} />
      </Field>
      <Field label="放进分类" why={plan.why.dir}>
        <Select value={plan.dir} options={kb.dirs.map((dir) => ({ value: dir, label: dir }))} label="放进分类" onChange={(dir) => change({ dir })} />
      </Field>
      <Field label="标签" why="AI 选出的关键词；点 × 移除，在末尾输入文字并按回车可添加">
        <div className="ing-tags">
          {plan.tags.map((tag) => (
            <Tag key={tag} removeLabel={`移除「${tag}」`} onRemove={() => change({ tags: plan.tags.filter((one) => one !== tag) })}>
              {`#${tag}`}
            </Tag>
          ))}
          <input
            className="ing-tag-input part-focus"
            placeholder="＋ 标签"
            aria-label="添加标签"
            value={typing}
            onChange={(event) => setTyping(event.target.value)}
            onKeyDown={(event) => {
              if (event.key !== 'Enter' || isComposing(event.nativeEvent)) return;
              // 回车是加标签，不是窗口的「确认」
              event.preventDefault();
              event.stopPropagation();
              addTag();
            }}
          />
        </div>
      </Field>
      <Field label="查重">
        {plan.dup ? (
          <div>
            <div className="ing-dup">
              发现相近条目：<b>{plan.dup.title}</b>
            </div>
            <Segmented
              options={DUP_CHOICES.map((choice) => ({ value: choice, label: choice }))}
              value={plan.dupChoice}
              surface="block"
              label="发现相近条目时的处理方式"
              onChange={(dupChoice) => change({ dupChoice })}
            />
          </div>
        ) : (
          <span className="ing-ok">
            <Icon name="check" size="md" />
            没有重复条目
          </span>
        )}
      </Field>
      <Field label="相关条目" why="由 AI 建议；仅添加所勾选的条目，并写入双方的「相关」">
        {plan.related.length ? (
          <div className="ing-rels">
            {plan.related.map((one) => (
              <CheckRow
                key={one.id}
                className="ing-rel-row"
                checked={one.keep}
                onChange={(keep) => change({ related: plan.related.map((r) => (r.id === one.id ? { ...r, keep } : r)) })}
              >
                <span className="ing-rel-title">{one.title}</span>
                <Tag>{one.rel}</Tag>
              </CheckRow>
            ))}
          </div>
        ) : (
          <span className="ing-muted">知识库中尚无可关联的条目</span>
        )}
      </Field>
    </div>
  );
}

function Field({ label, why, children }: { label: string; why?: string; children: React.ReactNode }) {
  return (
    <div className="ing-field">
      <div className="ing-label">{label}</div>
      <div>
        {children}
        {why && <div className="ing-why">{why}</div>}
      </div>
    </div>
  );
}
