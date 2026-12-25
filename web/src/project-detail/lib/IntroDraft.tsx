// AI 重新生成的介绍，先看再换（GitHub这条线第 13 张）：只列和现有的不一样的几样，左边现有、右边新的。
// 自己改过的几样不换，写在下面一句里。换、不换都等后台办好了，这一块自己收走。
import { useState } from 'react';
import type { ProjectIntro, ProjectIntrosApi } from '../../bridge';
import { Button, showToast } from '../../parts';
import { introDiff } from './introDiff';
import { PART_NAMES } from './introForm';
import './introEditor.css';

export function IntroDraft({ id, intro, draft, intros }: { id: number; intro: ProjectIntro; draft: ProjectIntro; intros: ProjectIntrosApi }) {
  const [busy, setBusy] = useState<'accept' | 'discard' | null>(null);
  const changes = introDiff(intro, draft);
  const decide = async (action: 'accept' | 'discard') => {
    if (busy) return;
    setBusy(action);
    const result = await intros.decide(id, action);
    if (result.ok) return;
    setBusy(null);
    showToast(result.reason === 'offline' ? '无法连接后台，操作未完成' : result.message, { icon: 'alert' });
  };
  const kept = intro.edited.map((part) => PART_NAMES[part]).join('、');
  return (
    <section className="intro-draft" aria-label="重新生成的介绍">
      <header>
        <h2>重新生成的介绍</h2>
        <div className="intro-draft-acts">
          {changes.length > 0 && (
            <Button variant="primary" size="sm" busy={busy === 'accept'} onClick={() => void decide('accept')}>
              使用新介绍
            </Button>
          )}
          <Button size="sm" busy={busy === 'discard'} onClick={() => void decide('discard')}>
            {changes.length > 0 ? '保留现有介绍' : '关闭'}
          </Button>
        </div>
      </header>
      {changes.length === 0 && <p className="intro-draft-note">与现有介绍相同</p>}
      {kept && <p className="intro-draft-note">已自行修改的内容保持不变：{kept}</p>}
      {changes.map(({ name, old, fresh }) => (
        <div key={name} className="intro-draft-row">
          <h3>{name}</h3>
          <div>
            <Side side="old" said={old} />
            <Side side="new" said={fresh} />
          </div>
        </div>
      ))}
    </section>
  );
}

function Side({ side, said }: { side: 'old' | 'new'; said: string | string[] }) {
  return (
    <section data-side={side} data-content="">
      <small>{side === 'old' ? '现有' : '新'}</small>
      {said.length === 0 ? (
        <p>无</p>
      ) : typeof said === 'string' ? (
        <p>{said}</p>
      ) : (
        <ul>
          {said.map((line) => (
            <li key={line}>{line}</li>
          ))}
        </ul>
      )}
    </section>
  );
}
