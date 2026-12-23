// 本地模型的「了解更多」窗口（待定第 35 张第三块，方向二「靠左的宽框」、不放图标）：点「了解更多」和点「下载」弹的是它。
// 从上往下：一句话说能做什么；四格要点（短标题＋一句说明）；三个数字（要下多大、多久、本机运行，下好了换成占多大、占多少内存）；
// 收起来的「详细信息」（要下哪几样各多大、放在哪、从哪下、内存、关掉和删除）。
// 底下按钮：还没下是「以后再说」「下载并开启」；下好了能删除模型，停在半路的能删掉下到一半的。
import { useState } from 'react';
import type { LocalModel } from '../../bridge';
import { Button, Disclosure, Facts, Sheet } from '../../parts';
import { MODEL_COPY, modelDetails, modelStats } from './localModels';
import './aboutModel.css';

export function AboutModelSheet({ model, onClose, onDownload, onDelete }: { model: LocalModel | null; onClose(): void; onDownload(): void; onDelete(): void }) {
  // 关上的那一下里面还是它（Sheet 淡出时不变成空的）
  const [last, setLast] = useState(model);
  if (model && model !== last) setLast(model);
  const one = model ?? last;
  if (!one) return null;
  const copy = MODEL_COPY[one.key];
  const fresh = one.state === 'none';
  const done = one.state === 'ready';
  /** 停在半路的（暂停、没下成）也能删 */
  const halfway = one.state === 'paused' || one.state === 'failed';
  return (
    <Sheet
      open={model !== null}
      onClose={onClose}
      title={copy.title}
      width="narrow"
      foot={
        <>
          {(done || halfway) && (
            <Button variant="danger" onClick={onDelete}>
              {done ? '删除模型' : '删除未下载完的部分'}
            </Button>
          )}
          <span className="sheet-gap" />
          <Button onClick={onClose}>{fresh ? '以后再说' : '完成'}</Button>
          {fresh && (
            <Button variant="primary" onClick={onDownload}>
              下载并开启
            </Button>
          )}
        </>
      }
    >
      <p className="about-lead">{copy.lead}</p>
      <ul className="about-feats">
        {copy.feats.map(([name, note]) => (
          <li key={name} className="about-feat">
            <b>{name}</b>
            <span>{note}</span>
          </li>
        ))}
      </ul>
      <dl className="about-stats">
        {modelStats(one).map(([value, label]) => (
          <div key={label} className="about-stat">
            <dt>{label}</dt>
            <dd>{value}</dd>
          </div>
        ))}
      </dl>
      <Disclosure label="详细信息" className="about-more">
        <Facts rows={copy.parts} />
        <dl className="about-details">
          {modelDetails(one).map(([key, value]) => (
            <div key={key}>
              <dt>{key}</dt>
              <dd>{value}</dd>
            </div>
          ))}
        </dl>
      </Disclosure>
    </Sheet>
  );
}
