// 添加、编辑模型的窗口（第 1 段第 22 张工单，照新原型 设置.js 的 editModel）：名称、接口地址、模型名、密钥四行；
// 左下角「测试」照框里现在填的试（还没存也能试），结果写在框下面；右下角「取消」「添加 / 保存」。接口地址和模型名都填了才能存。
// 密钥框是密码框：新加的写「存在这台 Mac 的钥匙串里」；编辑时留空就是不改（钥匙串里那把照旧），网页这边从不知道原来那把是什么。
// 决策模型（快速决策和技能第 10 张）也用它，多一格「服务商」：选一家，地址和模型名自动填好，只补密钥；列表里没有的服务选「其他服务」里照哪一家的格式。
// 阿里云百炼的地址里有一段要换成自己的，没换好以前框下面写怎么换、存不了。它的「测试」是真问两道题，答得对才算通。
// 向量模型（待定第 303 张）也用它，四行和接口模型一样，「测试」拿一句话算一回。
// 在框里按 ↩ 等于点「添加 / 保存」；存不上（后台不认、没开）不关窗口，原话写在框下面。
import { useState } from 'react';
import type { AIModel, AIModels, AITested, WindowShell } from '../../bridge';
import { Button, Select, Sheet } from '../../parts';
import { fillFor, formatOf, SERVICE_OPTIONS, serviceOf, urlHint } from './decision';
import { enterTo, FormField, FormStatusLine, saveRefused, testRefused, useSheetFor, type FormStatus } from './sheetForm';

/** 填地址和密钥接入的三种：接口模型、决策模型、向量模型 */
export type ModelKind = 'chat' | 'decision' | 'vector';

export const kindOf = (model: AIModel): ModelKind => (model.format ? 'decision' : model.embedding ? 'vector' : 'chat');

/** 开着窗口是为了哪一个：model 是 null 是新加；kind 是哪一种 */
export interface SheetFor {
  model: AIModel | null;
  kind: ModelKind;
}

const COPY: Record<ModelKind, { name: string; lead: string; example: string }> = {
  chat: {
    name: '接口模型',
    lead: '支持 OpenAI 兼容接口，包括 OpenRouter、各家官方接口和本机运行的模型服务。',
    example: '例如 claude-opus-5-5',
  },
  decision: { name: '决策模型', lead: '决策模型只回答是或否，并给出把握程度，速度更快、费用更低。', example: '例如 decision-model' },
  vector: {
    name: '向量模型',
    lead: '用于语义搜索，按含义匹配内容。支持 OpenAI 兼容的向量接口，包括阿里云百炼、硅基流动、OpenAI 和本机运行的模型服务。',
    example: '例如 text-embedding-v4',
  },
};

interface Form {
  name: string;
  url: string;
  model: string;
  key: string;
}

export function ModelSheet({ for: target, shell, onClose, onSaved }: {
  for: SheetFor | null;
  shell: WindowShell;
  onClose(): void;
  /** 存好了：后台回的名单；新加的那一个（编辑的是 null） */
  onSaved(models: AIModels, added: AIModel | null): void;
}) {
  const { shown, key } = useSheetFor(target);
  return shown ? <SheetBody key={key} open={target !== null} {...shown} shell={shell} onClose={onClose} onSaved={onSaved} /> : null;
}

function SheetBody({ open, model, kind, shell, onClose, onSaved }: SheetFor & {
  open: boolean;
  shell: WindowShell;
  onClose(): void;
  onSaved(models: AIModels, added: AIModel | null): void;
}) {
  const [form, setForm] = useState<Form>({ name: model?.name ?? '', url: model?.url ?? '', model: model?.model ?? '', key: '' });
  const [service, setService] = useState(model ? serviceOf(model) : '');
  const [status, setStatus] = useState<FormStatus<AITested>>({ kind: 'none' });
  const [saving, setSaving] = useState(false);
  const decision = kind === 'decision', copy = COPY[kind];
  const embedding = kind === 'vector' || undefined;
  const format = decision ? formatOf(service) : undefined;
  const hint = decision ? urlHint(form.url) : null;
  const ready = form.url.trim() !== '' && form.model.trim() !== '' && hint === null && (!decision || format !== undefined);
  const edit = (over: Partial<Form>) => {
    setForm((before) => ({ ...before, ...over }));
    // 改了填的，刚才测的结果就不算了
    setStatus({ kind: 'none' });
  };
  const pick = (next: string) => {
    setService(next);
    edit(fillFor(next) ?? {});
  };
  const key = form.key.trim() ? form.key : undefined;

  const test = async () => {
    setStatus({ kind: 'testing' });
    const result = await shell.ai.test({ url: form.url, model: form.model, key, id: model?.id, format, embedding });
    setStatus(result.ok ? { kind: 'tested', tested: result.value } : testRefused(result));
  };
  const save = async () => {
    if (!ready || saving) return;
    setSaving(true);
    const draft = { name: form.name, url: form.url, model: form.model, key, format, embedding };
    const result = model ? await shell.ai.edit({ ...draft, id: model.id }) : await shell.ai.add(draft);
    setSaving(false);
    if (!result.ok) return setStatus(saveRefused(result));
    onSaved(result.value, model ? null : (result.value.models.at(-1) ?? null));
  };
  const enter = enterTo(() => void save());
  const keyHint = !model ? '储存在本机钥匙串中' : model.hasKey ? '已储存在钥匙串中，留空则不更改' : '未设置；本机模型通常无需填写';
  const field = (label: string, name: keyof Form, placeholder: string, password = false) => (
    <FormField
      label={label}
      name={name}
      value={form[name]}
      placeholder={placeholder}
      password={password}
      onChange={(value) => edit({ [name]: value })}
      onEnter={enter}
    />
  );
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={model ? `编辑「${model.name}」` : `添加${copy.name}`}
      foot={
        <>
          <Button busy={status.kind === 'testing'} disabled={!ready} onClick={() => void test()} data-act="test">
            测试
          </Button>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={saving} disabled={!ready} onClick={() => void save()}>
            {model ? '保存' : '添加'}
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">{copy.lead}</p>
      <div className="set-form">
        {decision && (
          <div className="set-form-row" data-field="service">
            <span>服务商</span>
            <Select value={service} options={SERVICE_OPTIONS} label="服务商" placeholder="选择服务商" onChange={pick} />
          </div>
        )}
        {field('名称', 'name', '留空则使用模型名')}
        {field('接口地址', 'url', 'https://api.example.com/v1')}
        {field('模型名', 'model', copy.example)}
        {field('密钥', 'key', keyHint, true)}
      </div>
      <FormStatusLine status={status} hint={hint} />
    </Sheet>
  );
}
