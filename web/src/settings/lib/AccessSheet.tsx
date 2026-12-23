// 一个程序的接入信息（本地模型共享第 03 张起）：添好程序时（ProgramSheet，标题「已添加「…」」）、程序那一行「···」里「查看接入信息」
// （标题只写「接入信息」：标题拿「」开头时括号前半格是空的，看着比下一行缩进去半个字；是哪个程序下一行写着）都是这一屏。
// 列出那个程序要填的几样（接口地址、密钥、每个能用的模型，模型前面写它是干什么的），每样右边能复制，给只有单个输入框的软件逐项填；
// 底下「全部复制」照 accessText 一次复制这几样，贴给 AI 或别人一次就够；「完成」关上。密钥只在这一屏露出来，网页不存。
import type { Sharing } from '../../bridge';
import { Button, RowButton, Sheet } from '../../parts';
import { accessText, modelLabel, NO_MODEL } from './sharing';
import './sharing.css';

/** 一个程序要填的：它叫什么、它的密钥，地址和能用的模型照后台这会儿的样子 */
export interface Access {
  name: string;
  key: string;
  sharing: Pick<Sharing, 'address' | 'models'>;
}

export function AccessSheet({ open, title, access, onClose, onCopy }: {
  open: boolean;
  title: string;
  access: Access;
  onClose(): void;
  /** 复制一样：text 是什么、what 是提示条上说复制了什么 */
  onCopy(text: string, what: string): void;
}) {
  const { name, key, sharing } = access;
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={title}
      foot={
        <>
          <Button onClick={() => onCopy(accessText(sharing, key), `「${name}」的接入信息`)}>全部复制</Button>
          <Button variant="primary" onClick={onClose}>
            完成
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">在「{name}」的设置中填写以下几项，用法与 OpenAI 接口相同。</p>
      <dl className="share-fill">
        <FillRow label="接口地址" value={sharing.address} onCopy={() => onCopy(sharing.address, '接口地址')} />
        <FillRow label="密钥" value={key} onCopy={() => onCopy(key, `「${name}」的密钥`)} />
        {sharing.models.length ? (
          sharing.models.map((model) => (
            <FillRow key={model.name} label={modelLabel(model.kind)} value={model.name} onCopy={() => onCopy(model.name, modelLabel(model.kind))} />
          ))
        ) : (
          <FillRow label="模型名" value={null} />
        )}
      </dl>
    </Sheet>
  );
}

/** 要填的一样：左边写是什么，中间等宽字，右边复制；还没有能用的模型时只写一句 */
function FillRow({ label, value, onCopy }: { label: string; value: string | null; onCopy?(): void }) {
  return (
    <div className="share-fill-row" data-fill={label}>
      <dt>{label}</dt>
      {value === null ? (
        <dd className="share-fill-none">{NO_MODEL}</dd>
      ) : (
        <dd>
          <code>{value}</code>
          <RowButton icon="copy" label={`复制${label}`} size="sm" onClick={onCopy} />
        </dd>
      )}
    </div>
  );
}
