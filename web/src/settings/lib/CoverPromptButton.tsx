// 设置「功能分配」里「重做封面」那一行的「编辑提示词」（GitHub这条线第 09 张）：画封面时对图片生成模型说的话，能改、能恢复默认。
// {项目名}、{项目介绍} 换成那个项目自己的，两处都得留着，少了后台不收、说缺哪个。
import { useState } from 'react';
import type { CoverPrompt, WindowShell } from '../../bridge';
import { Button, Sheet, showToast, TextArea } from '../../parts';
import { saveRefused, useSheetFor } from './sheetForm';

export function CoverPromptButton({ shell, disabled }: { shell: WindowShell; disabled: boolean }) {
  const [prompt, setPrompt] = useState<CoverPrompt | null>(null);
  const [asking, setAsking] = useState(false);
  const open = async () => {
    setAsking(true);
    const result = await shell.covers.prompt();
    setAsking(false);
    if (result.ok) setPrompt(result.value);
    else showToast(result.reason === 'offline' ? '无法连接后台，请稍后重试' : result.message, { icon: 'alert' });
  };
  const { shown, key } = useSheetFor(prompt);
  return (
    <>
      <Button busy={asking} disabled={disabled} onClick={() => void open()}>
        编辑提示词
      </Button>
      {shown && <PromptSheet key={key} open={prompt !== null} shell={shell} prompt={shown} onClose={() => setPrompt(null)} />}
    </>
  );
}

function PromptSheet({ open, shell, prompt, onClose }: { open: boolean; shell: WindowShell; prompt: CoverPrompt; onClose(): void }) {
  const [text, setText] = useState(prompt.text);
  /** 框里就是自带的那一份 */
  const [standard, setStandard] = useState(prompt.standard);
  const [problem, setProblem] = useState<string | null>(null);
  const [busy, setBusy] = useState<'save' | 'reset' | null>(null);
  const send = async (what: 'save' | 'reset') => {
    setBusy(what);
    setProblem(null);
    const result = await shell.covers.setPrompt(what === 'reset' ? null : text);
    setBusy(null);
    if (!result.ok) return setProblem(saveRefused(result).message);
    if (what === 'save') return onClose();
    setText(result.value.text);
    setStandard(true);
  };
  return (
    <Sheet
      open={open}
      onClose={onClose}
      width="wide"
      title="编辑封面提示词"
      foot={
        <>
          <Button busy={busy === 'reset'} disabled={standard || busy !== null} onClick={() => void send('reset')}>
            恢复默认
          </Button>
          <span className="sheet-gap" />
          <Button onClick={onClose}>取消</Button>
          <Button variant="primary" busy={busy === 'save'} disabled={!text.trim() || busy !== null} onClick={() => void send('save')}>
            保存
          </Button>
        </>
      }
    >
      <p className="set-sheet-lead">重做封面时发送给图片生成模型。{'{项目名}'} 和 {'{项目介绍}'} 会替换为各个项目的内容，需要保留。</p>
      <TextArea
        aria-label="封面提示词"
        rows={16}
        value={text}
        spellCheck={false}
        onChange={(event) => (setText(event.currentTarget.value), setStandard(false), setProblem(null))}
      />
      <p className="set-form-status" role="status" data-tone={problem ? 'error' : undefined}>
        {problem}
      </p>
    </Sheet>
  );
}
