// 设置「模型」里一组自己填地址和密钥的模型：接口模型（第 1 段第 22 张）、决策模型（快速决策和技能第 10 张）、图片生成模型（GitHub这条线第 09 张）、
// 向量模型（待定第 303 张）各一组，样子和做法一样。
// 一个一行，只写好认的——名字、「OpenRouter · 用于翻译」；悬停这一行出「测试」，点了原地转圈，通了写多快，不通在这一行下面说原因；
// 图片生成模型试一下要花一张图的钱，这一行不放「测试」，多写一张多少钱，要试在编辑窗口里画。
// 「管理」里编辑、创建副本、删除（由外面做）。最后一行是添加。模型代号、接口地址、密钥收在编辑窗口里。
import type { AIModel, AIModels, WindowShell } from '../../bridge';
import { Button } from '../../parts';
import { usedBy } from './aiFeatures';
import { Group } from './Group';
import { TestButton, useModelTest } from './ModelTest';
import { providerOf } from './provider';

export function ModelGroup({ title, note, addLabel, ai, models, waiting, shell, disabled, onAdd, onMore }: {
  title: string;
  note: string;
  /** 最后一行写什么：「添加接口模型」 */
  addLabel: string;
  /** 还没读到是 undefined，那时写 waiting */
  ai: AIModels | undefined;
  models: readonly AIModel[];
  waiting: string;
  shell: WindowShell;
  disabled: boolean;
  onAdd(): void;
  onMore(model: AIModel, models: AIModels, at: HTMLElement): void;
}) {
  return (
    <Group title={title} note={note} data-group={title}>
      {ai ? (
        models.map((model) => (
          // 改了地址、模型名，刚才测的结果就不算了：换一行新的
          <ModelRow
            key={`${model.id} ${model.url} ${model.model} ${model.format ?? ''}`}
            model={model}
            uses={usedBy(ai, model.id)}
            shell={shell}
            disabled={disabled}
            onMore={(at) => onMore(model, ai, at)}
          />
        ))
      ) : (
        <div className="set-row">
          <div className="set-text">
            <div className="set-desc">{waiting}</div>
          </div>
        </div>
      )}
      <button type="button" className="set-add part-focus" disabled={disabled} onClick={onAdd}>
        {addLabel}
      </button>
    </Group>
  );
}

function ModelRow({ model, uses, shell, disabled, onMore }: {
  model: AIModel;
  /** 用在哪几样功能 */
  uses: string[];
  shell: WindowShell;
  disabled: boolean;
  onMore(at: HTMLElement): void;
}) {
  const check = useModelTest(shell, { url: model.url, model: model.model, id: model.id, format: model.format, embedding: model.embedding });
  const price = model.image?.price === undefined ? [] : [`每张约 ${model.image.price} 元`];
  return (
    <div className="set-row" data-two="" data-model={model.id} data-tested={check.tested}>
      <div className="set-text">
        <div className="set-label">{model.name}</div>
        <div className="set-desc" data-tone={check.failed ? 'error' : undefined}>
          {check.failed ? `连接失败：${check.failed}` : [providerOf(model.url), ...price, uses.length ? `用于${uses.join('、')}` : '未分配功能'].join(' · ')}
        </div>
      </div>
      <div className="set-end">
        {!model.image && <TestButton check={check} disabled={disabled} />}
        <Button size="sm" disabled={disabled} aria-haspopup="menu" aria-label={`管理「${model.name}」`} onClick={(event) => onMore(event.currentTarget)}>
          管理
        </Button>
      </div>
    </div>
  );
}
