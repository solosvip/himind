// 添加、编辑图片生成模型的窗口（GitHub这条线第 09 张）：名称、接口地址、模型名、密钥，多一格每张价格、一格最多同时画几张；填法和别的模型一样（ModelSheet）。
// 左下角「试画一张」是真画，要花一张的钱，所以按钮上写着大约多少；画一张要一两分钟，框里写着等了几秒，画好就放在里面，没画成写原因。
// 官方接口的价格替用户填上（drawing.ts），自己改过就照改的。
import { useEffect, useRef, useState } from 'react';
import { AI_MAX_PARALLEL, AI_MAX_PRICE, AI_PARALLEL, type AIDrawn, type AIModel, type AIModels, type WindowShell } from '../../bridge';
import { Button, Select, Sheet, StatusDot, useSeconds } from '../../parts';
import { priceTail } from '../../shared';
import { cropNote, officialPrice, PRICE_DAY, readPrice } from './drawing';
import './imageModel.css';
import { enterTo, FormField, saveRefused, useSheetFor } from './sheetForm';

export interface ImageSheetFor {
  /** null 是新加 */
  model: AIModel | null;
}

interface Events {
  shell: WindowShell;
  onClose(): void;
  /** 存好了：后台回的名单；新加的那一个（编辑的是 null） */
  onSaved(models: AIModels, added: AIModel | null): void;
}

/** 最多同时画几张能选哪几个 */
const PARALLELS = Array.from({ length: AI_MAX_PARALLEL }, (_, n) => ({ value: String(n + 1), label: `${n + 1} 张` }));

/** 试画的框里：还没画过、正在画（几点开始的）、画完了 */
type Trying = { state: 'none' } | { state: 'busy'; since: Date } | { state: 'done'; drawn: AIDrawn };

export function ImageModelSheet({ for: target, ...events }: Events & { for: ImageSheetFor | null }) {
  const { shown, key } = useSheetFor(target);
  return shown ? <SheetBody key={key} open={target !== null} {...shown} {...events} /> : null;
}

function SheetBody({ open, model, shell, onClose, onSaved }: Events & ImageSheetFor & { open: boolean }) {
  const [form, setForm] = useState({ name: model?.name ?? '', url: model?.url ?? '', model: model?.model ?? '', key: '' });
  /** 自己填的价格；null 是没动过，照官方的 */
  const [typed, setTyped] = useState(model?.image?.price === undefined ? null : String(model.image.price));
  const [parallel, setParallel] = useState(String(model?.image?.parallel ?? AI_PARALLEL));
  const [trying, setTrying] = useState<Trying>({ state: 'none' });
  const [problem, setProblem] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  const official = officialPrice(form.url, form.model);
  const priceText = typed ?? (official ? String(official.price) : '');
  const price = readPrice(priceText);
  const ready = form.url.trim() !== '' && form.model.trim() !== '' && price !== null;
  const key = form.key.trim() ? form.key : undefined;

  const edit = (name: keyof typeof form, value: string) => {
    setForm((before) => ({ ...before, [name]: value }));
    setProblem(null);
    // 换了接口、模型、密钥：刚才画的那张、那句原因都不是它的了
    if (name !== 'name') setTrying((now) => (now.state === 'done' ? { state: 'none' } : now));
  };
  const draw = async () => {
    setProblem(null);
    setTrying({ state: 'busy', since: new Date() });
    const result = await shell.ai.draw({ url: form.url, model: form.model, key, id: model?.id });
    const failed = (message: string): AIDrawn => ({ ok: false, seconds: 0, message, picture: null });
    const drawn = result.ok ? result.value : failed(result.reason === 'offline' ? '无法连接后台，未能生成' : result.message);
    setTrying({ state: 'done', drawn });
  };
  const save = async () => {
    if (!ready || saving) return;
    setSaving(true);
    const draft = { name: form.name, url: form.url, model: form.model, key, image: { ...(price !== undefined && { price }), parallel: Number(parallel) } };
    const result = model ? await shell.ai.edit({ ...draft, id: model.id }) : await shell.ai.add(draft);
    setSaving(false);
    if (!result.ok) return setProblem(saveRefused(result).message);
    onSaved(result.value, model ? null : (result.value.models.at(-1) ?? null));
  };

  const enter = enterTo(() => void save());
  const field = (label: string, name: keyof typeof form, placeholder: string, password = false) => (
    <FormField label={label} name={name} value={form[name]} placeholder={placeholder} password={password}
      onEnter={enter} onChange={(value) => edit(name, value)} />
  );
  const keyHint = !model ? '储存在本机钥匙串中' : model.hasKey ? '已储存在钥匙串中，留空则不更改' : '未设置';
  const wrong = problem ?? (price === null ? `每张价格应为 0 到 ${AI_MAX_PRICE} 之间的数字` : null);
  const hint = typed === null && official ? `按 ${official.maker} ${PRICE_DAY} 公布的定价折算，费用以实际账单为准` : '';
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={model ? `编辑「${model.name}」` : '添加图片生成模型'}
      foot={
        <>
          <Button busy={trying.state === 'busy'} disabled={!ready} onClick={() => void draw()} data-act="draw">
            {`试画一张${priceTail(price ?? undefined)}`}
          </Button>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={saving} disabled={!ready} onClick={() => void save()}>
            {model ? '保存' : '添加'}
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">支持 OpenAI 兼容的图片生成接口，包括 OpenAI 官方接口和各类中转服务。</p>
      <div className="set-form">
        {field('名称', 'name', '留空则使用模型名')}
        {field('接口地址', 'url', 'https://api.example.com/v1')}
        {field('模型名', 'model', '例如 gpt-image-2.6-flare')}
        {field('密钥', 'key', keyHint, true)}
        <FormField
          label="每张价格"
          name="price"
          value={priceText}
          placeholder="选填，单位为元，仅用于提示费用"
          invalid={price === null}
          onChange={(value) => (setTyped(value), setProblem(null))}
          onEnter={enter}
        />
        <div className="set-form-row" data-field="parallel">
          <span>同时生成</span>
          <Select label="同时生成" value={parallel} options={PARALLELS} onChange={setParallel} />
        </div>
      </div>
      <p className="set-form-status" role="status" data-tone={wrong ? 'error' : undefined}>
        {wrong ?? hint}
      </p>
      {trying.state !== 'none' && <Trial trying={trying} />}
    </Sheet>
  );
}

function Trial({ trying }: { trying: Exclude<Trying, { state: 'none' }> }) {
  const drawn = trying.state === 'done' ? trying.drawn : null;
  const row = useRef<HTMLDivElement>(null);
  // 窗口矮的时候这一格在下面：点了就滚到看得见，不然像没反应。（带 void：新的浏览器里滚动回一个 Promise，交出去会被 React 当成收尾的函数，一收起就出错）
  useEffect(() => void row.current?.scrollIntoView({ block: 'nearest', behavior: 'smooth' }), []);
  const note = drawn?.picture && [`用时 ${Math.round(drawn.seconds)} 秒`, cropNote(drawn.picture)].filter(Boolean).join('，');
  return (
    <div ref={row} className="set-form-row set-draw" data-state={drawn ? (drawn.picture ? 'drawn' : 'failed') : 'busy'}>
      <span>试画结果</span>
      <div>
        <div className="set-draw-box">
          {trying.state === 'busy' && <Waiting since={trying.since} />}
          {drawn && !drawn.picture && <span data-tone="error">{drawn.message}</span>}
          {drawn?.picture && <img src={drawn.picture.src} alt="试画的封面" />}
        </div>
        <p className="set-draw-note">{note}</p>
      </div>
    </div>
  );
}

function Waiting({ since }: { since: Date }) {
  const seconds = useSeconds(since);
  return (
    <span className="set-draw-wait" role="status">
      <StatusDot state="running" />
      {`正在生成，通常需要 1 至 2 分钟 · ${seconds} 秒`}
    </span>
  );
}
