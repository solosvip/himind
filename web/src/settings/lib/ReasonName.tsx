// 写一个收藏原因的名字（快速决策和技能第 14 张）：添加、重命名共用，贴着那颗胶囊弹出来。↩、「完成」存，Esc、点别处不要这回写的。
// 没存上（重名、后台没开）留在原处写为什么，写的字不丢。
import { useState, type FormEvent } from 'react';
import { MAX_REASON } from '../../bridge';
import { Button, TextInput } from '../../parts';

export function ReasonName({ name: was, onSave, close }: {
  name: string;
  onSave(name: string): Promise<string | null>;
  close(): void;
}) {
  const [name, setName] = useState(was);
  const [busy, setBusy] = useState(false);
  const [problem, setProblem] = useState<string | null>(null);
  const clean = name.trim();
  const save = async (event: FormEvent) => {
    event.preventDefault();
    if (!clean || busy) return;
    if (clean === was) return close();
    setBusy(true);
    const wrong = await onSave(clean);
    setBusy(false);
    if (wrong === null) close();
    else setProblem(wrong);
  };
  return (
    <form className="reason-name" onSubmit={(event) => void save(event)}>
      <TextInput
        value={name}
        maxLength={MAX_REASON}
        aria-label="原因名称"
        placeholder={`原因名称，最多 ${MAX_REASON} 个字`}
        invalid={problem !== null}
        onFocus={(event) => event.currentTarget.select()}
        onChange={(event) => {
          setName(event.currentTarget.value);
          setProblem(null);
        }}
      />
      <Button type="submit" variant="primary" size="sm" disabled={!clean || busy}>
        完成
      </Button>
      {problem && <p role="alert">{problem}</p>}
    </form>
  );
}
