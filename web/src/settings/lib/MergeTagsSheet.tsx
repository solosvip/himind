// 合并 GitHub 标签的窗口（GitHub这条线第 15 张）：从点的那一个开始，再挑几个意思一样的，合成一个。
// 合并后的名称默认是用得最多的那个，也能另起一个；自己写过名称以后，再挑别的不替他改。用着这几个的项目都换过去，一个项目上重复的只留一个。
import { useState } from 'react';
import { MAX_TAG_NAME, type ProjectTag } from '../../bridge';
import { AddTag, Button, CheckPicker, openPanel, Sheet, Tag } from '../../parts';
import { countText } from '../../shared';
import { alsoChanged, mergedName, type Send } from './projectTags';
import { enterTo, FormField, FormStatusLine, saveRefused, useSheetFor, type FormStatus } from './sheetForm';
import './aiModels.css';
import './projectTags.css';

interface Target {
  first: string;
}
interface Props {
  all: readonly ProjectTag[];
  send: Send;
  onClose(): void;
}

export function MergeTagsSheet({ for: target, ...rest }: Props & { for: Target | null }) {
  const { shown, key } = useSheetFor(target);
  return shown ? <Body key={key} open={target !== null} first={shown.first} {...rest} /> : null;
}

function Body({ open, first, all, send, onClose }: Props & Target & { open: boolean }) {
  const [picked, setPicked] = useState<readonly string[]>([first]);
  /** 自己写的名称；没写过是 null */
  const [own, setOwn] = useState<string | null>(null);
  const [status, setStatus] = useState<FormStatus>({ kind: 'none' });
  const [busy, setBusy] = useState(false);
  const name = own ?? mergedName(picked, all), clean = name.trim();
  const tooLong = clean.length > MAX_TAG_NAME ? `名称最多 ${MAX_TAG_NAME} 个字` : null;
  const ready = picked.length > 1 && clean !== '' && !tooLong;

  const put = (tag: string, on: boolean) => {
    setPicked((now) => (on ? [...now, tag] : now.filter((one) => one !== tag)));
    setStatus({ kind: 'none' });
  };
  const pick = (at: HTMLElement) => {
    const rows = all.map((one, id) => ({ id, ...one }));
    openPanel(at, () => (
      <CheckPicker
        all={rows}
        targets={[{ id: 0, chosen: rows.filter((one) => picked.includes(one.name)).map((one) => one.id) }]}
        words={{ search: '搜索标签', list: '要合并的标签', create: String, none: '没有找到标签', foot: '选择意思相同的标签' }}
        look={{ count: (one) => one.count }}
        onToggle={async (one, on) => (put(one.name, on), true)}
      />
    ), { align: 'start', label: '要合并的标签' });
  };
  const merge = async () => {
    if (!ready || busy) return;
    setBusy(true);
    const failed = await send({ action: 'merge', names: picked, to: clean }, {
      label: `合并为标签「${clean}」`,
      toast: ({ projects }) => `已将 ${countText(picked.length, ' ')} 个标签合并为「${clean}」${alsoChanged(projects, '随之更改')}`,
    });
    setBusy(false);
    if (failed) setStatus(saveRefused(failed));
    else onClose();
  };
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="合并标签"
      foot={
        <>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={busy} disabled={!ready} onClick={() => void merge()}>
            合并
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">使用这些标签的项目都改用合并后的名称，其余标签随之删除。</p>
      <div className="set-form">
        <div className="set-form-row" data-field="picked">
          <span>标签</span>
          <div className="set-merge-tags">
            {picked.map((tag) => (
              <Tag key={tag} onRemove={() => put(tag, false)} removeLabel={`移除：${tag}`}>
                {tag}
              </Tag>
            ))}
            <AddTag onClick={(event) => pick(event.currentTarget)}>添加</AddTag>
          </div>
        </div>
        <FormField label="合并后" name="to" value={name} placeholder="合并后的名称" invalid={tooLong !== null}
          onChange={(value) => (setOwn(value), setStatus({ kind: 'none' }))} onEnter={enterTo(() => void merge())} />
      </div>
      <FormStatusLine status={tooLong ? { kind: 'refused', message: tooLong } : status} hint={picked.length < 2 ? '请再添加至少一个标签' : null} />
    </Sheet>
  );
}
