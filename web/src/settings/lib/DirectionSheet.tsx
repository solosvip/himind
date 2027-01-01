// 「管理」一个拆解方向（也是「新建方向」的窗口）：名称、适用内容、不适用、使用方式、默认选中、沉淀、说明、分组和词表、要用户填的几格；
// 最下面能拿一条收藏试跑（DirectionTrial）。「保存」只发改过的几样；自带的能把说明恢复原样，自己建的能删。
// 打开时照存着的填好，开着时别处改了也不盖掉正在改的。
// 拆出来的都长在知识树上的那一样（自带的「知识点」）不列名称、使用方式、沉淀：它没有自己的一页，关了沉淀拆出来的就没处看。
import { useState } from 'react';
import type { Direction, Directions, WindowShell } from '../../bridge';
import { labelOf } from '../../knowledge';
import { askConfirm, Button, Select, Sheet, Switch, TextArea } from '../../parts';
import { changesOf, formOf, missing, USE_OPTIONS, wordsOf, type DirectionForm } from './directionForm';
import { DirectionTrial } from './DirectionTrial';
import { enterTo, FormField, FormStatusLine, saveRefused, type FormStatus } from './sheetForm';

const NO_GROUP = '';

export function DirectionSheet({ open, direction, directions, shell, onClose, onChanged }: {
  open: boolean;
  /** null 是新建 */
  direction: Direction | null;
  directions: Directions;
  shell: WindowShell;
  onClose(): void;
  /** 改了、删了以后把名单重新要一次 */
  onChanged(): Promise<void>;
}) {
  // 存着的那一份：新建的那一个建出来以后记下它的号，再点「保存」不会建第二个
  const [kept, setKept] = useState(() => ({ id: direction?.id ?? null, form: formOf(direction, directions.words) }));
  const [form, setForm] = useState(kept.form);
  const [status, setStatus] = useState<FormStatus>({ kind: 'none' });
  const [saving, setSaving] = useState(false);
  const edit = (over: Partial<DirectionForm>) => {
    setForm((before) => ({ ...before, ...over }));
    setStatus({ kind: 'none' });
  };
  // 照现在存着的那一份看（恢复以后它马上变回没改过）
  const rewritten = !!directions.directions.find((one) => one.id === kept.id)?.edited;
  const grows = !!direction?.onTree;
  const sharing = directions.directions.filter((one) => one.group === form.group && one.id !== kept.id).map((one) => `「${one.name}」`);

  const save = async () => {
    const lack = missing(form);
    if (lack) return setStatus({ kind: 'refused', message: lack });
    if (saving) return;
    setSaving(true);
    let { id, form: from } = kept;
    if (!id) {
      const request = { name: form.name.trim(), text: form.body.trim(), when: form.when.trim(), use: form.use };
      const made = await shell.knowledge.change({ op: 'create', kind: 'direction', ...request });
      if (!made.ok || !made.value.id) {
        setSaving(false);
        return setStatus(made.ok ? { kind: 'refused', message: '保存失败' } : saveRefused(made));
      }
      id = made.value.id;
      from = { ...from, name: request.name, body: request.text, when: request.when, use: request.use };
      setKept({ id, form: from });
    }
    for (const change of changesOf(id, from, form, directions.words)) {
      const done = await shell.knowledge.change(change);
      if (!done.ok) {
        setSaving(false);
        setStatus(saveRefused(done));
        return onChanged();
      }
    }
    await onChanged();
    setSaving(false);
    onClose();
  };

  const reset = async () => {
    if (!kept.id) return;
    const yes = await askConfirm({ title: '恢复内置说明？', detail: '修改过的说明将替换为内置版本。', confirmLabel: '恢复' });
    if (!yes) return;
    const done = await shell.knowledge.change({ op: 'reset', id: kept.id, field: 'body' });
    if (!done.ok) return setStatus(saveRefused(done));
    const fresh = await shell.knowledge.directions();
    const body = fresh.ok ? fresh.value.directions.find((one) => one.id === kept.id)?.body : undefined;
    if (body !== undefined) {
      edit({ body });
      setKept((before) => ({ ...before, form: { ...before.form, body } }));
    }
    await onChanged();
  };
  const remove = async () => {
    if (!direction) return;
    const detail = direction.entries ? `该方向拆出的 ${direction.entries} 个条目将一并删除。` : '该方向暂无拆出的内容。';
    if (!(await askConfirm({ title: `删除「${direction.name}」？`, detail, confirmLabel: '删除' }))) return;
    const done = await shell.knowledge.change({ op: 'remove', id: direction.id });
    if (!done.ok) return setStatus(saveRefused(done));
    await onChanged();
    onClose();
  };

  const area = (label: string, name: 'when' | 'whenNot' | 'body' | 'words', rows: number, placeholder: string) => (
    <label className="set-form-row" data-tall="" data-field={name}>
      <span>{label}</span>
      <TextArea rows={rows} value={form[name]} placeholder={placeholder} spellCheck={false} onChange={(event) => edit({ [name]: event.currentTarget.value })} />
    </label>
  );
  const flag = (label: string, name: 'preset' | 'settles', note: string) => (
    <div className="set-form-row" data-field={name}>
      <span>{label}</span>
      <div className="set-dir-flag">
        <Switch checked={form[name]} label={label} onChange={(value) => edit({ [name]: value })} />
        <small>{note}</small>
      </div>
    </div>
  );

  return (
    <Sheet
      open={open}
      onClose={onClose}
      width="wide"
      title={direction ? `管理「${labelOf(direction)}」` : '新建方向'}
      foot={
        <>
          {direction && !direction.builtin && (
            <Button variant="danger" onClick={() => void remove()} data-act="remove">
              删除
            </Button>
          )}
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={saving} onClick={() => void save()}>
            保存
          </Button>
        </>
      }
    >
      <div className="set-form">
        {!grows && (
          <FormField
            label="名称"
            name="name"
            value={form.name}
            placeholder="例如 读书笔记"
            onChange={(name) => edit({ name })}
            onEnter={enterTo(() => void save())}
          />
        )}
        {area('适用内容', 'when', 2, '适合按此方向拆解的收藏')}
        {area('不适用', 'whenNot', 2, '不适合此方向的收藏')}
        {!grows && (
          <div className="set-form-row" data-field="use">
            <span>使用方式</span>
            <Select value={form.use} options={USE_OPTIONS} label="使用方式" onChange={(use) => edit({ use })} />
          </div>
        )}
        {flag('默认选中', 'preset', '其他 AI 拆解收藏、没有指定方向时使用')}
        {!grows && flag('沉淀', 'settles', '将拆出的说法写入知识树')}
        {area('说明', 'body', 10, '供 AI 参照的拆解要求和产出内容')}
        {rewritten && (
          <div className="set-dir-under">
            <Button size="sm" variant="plain" onClick={() => void reset()} data-act="reset">
              恢复内置说明
            </Button>
          </div>
        )}
        {directions.words.length > 0 && (
          <div className="set-form-row" data-field="group">
            <span>分组</span>
            <Select
              value={form.group}
              options={[{ value: NO_GROUP, label: '不分组' }, ...directions.words.map((list) => ({ value: list.name, label: list.name }))]}
              label="分组"
              onChange={(group) => edit({ group, words: wordsOf(directions.words, group) })}
            />
          </div>
        )}
        {form.group && area('词表', 'words', 2, '用顿号隔开')}
        {form.group && sharing.length > 0 && <p className="set-dir-under">{sharing.join('')}共用此词表</p>}
        {Object.keys(form.blanks).map((name) => (
          <FormField
            key={name}
            label={name}
            name={name}
            value={form.blanks[name]!}
            placeholder="未填写"
            onChange={(value) => edit({ blanks: { ...form.blanks, [name]: value } })}
            onEnter={enterTo(() => void save())}
          />
        ))}
      </div>
      <FormStatusLine status={status} />
      <DirectionTrial shell={shell} body={form.body} direction={kept.id} settles={form.settles !== kept.form.settles ? form.settles : undefined} />
    </Sheet>
  );
}
