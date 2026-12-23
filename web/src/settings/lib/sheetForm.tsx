// 设置里弹出窗口的表单（添加、编辑模型 ModelSheet，填语音识别服务 TranscribeSheet，视频转文字第 01 张时从 ModelSheet 抽出来）：
// - useSheetFor：关上的那一下里面还是它（Sheet 收上去时不变成空的）；每打开一回换一个 key，框里照存着的从头填。
// - FormField：一行「名字　框」，填错的那一项（invalid）名字和框都标红；在框里按 ↩ 交给 onEnter。
// - 框下面那一行（FormStatus）：正在试、能用多快、没连上和原因、存不上的原话。
import { useState, type KeyboardEvent } from 'react';
import type { Result } from '../../bridge';
import { isComposing, TextInput } from '../../parts';

export function useSheetFor<T>(target: T | null): { shown: T | null; key: number } {
  const [last, setLast] = useState(target);
  const [round, setRound] = useState({ open: target !== null, key: 0 });
  if (target !== null && target !== last) setLast(target);
  if ((target !== null) !== round.open) setRound({ open: target !== null, key: round.key + (target !== null ? 1 : 0) });
  return { shown: target ?? last, key: round.key };
}

/** 试一下回的：通没通、多快、不通的原因 */
interface Tried {
  ok: boolean;
  seconds: number;
  message: string;
}

/** 没问成、存不上：框下面写的原话 */
type Refused = { kind: 'refused'; message: string };
export type FormStatus<T extends Tried = Tried> = { kind: 'none' } | { kind: 'testing' } | { kind: 'tested'; tested: T } | Refused;

/** 试一下没问成（后台没开、不收）、存不上：框下面写什么 */
export const testRefused = (result: Extract<Result<unknown>, { ok: false }>): Refused => ({
  kind: 'refused',
  message: result.reason === 'offline' ? '无法连接后台，未能测试' : result.message,
});
export const saveRefused = (result: Extract<Result<unknown>, { ok: false }>): Refused => ({
  kind: 'refused',
  message: result.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${result.message}`,
});

/** hint：还没试、也没存时写的提醒（地址里还有一段没换掉） */
export function FormStatusLine({ status, hint = null }: { status: FormStatus; hint?: string | null }) {
  const tone = status.kind === 'tested' ? (status.tested.ok ? 'success' : 'error') : status.kind === 'refused' ? 'error' : undefined;
  const text =
    status.kind === 'testing'
      ? '正在测试'
      : status.kind === 'tested'
        ? status.tested.ok
          ? `连接正常 · ${status.tested.seconds.toFixed(1)} 秒`
          : `连接失败：${status.tested.message}`
        : status.kind === 'refused'
          ? status.message
          : (hint ?? '');
  return (
    <p className="set-form-status" role="status" data-tone={tone}>
      {text}
    </p>
  );
}

/** 在框里按 ↩（打字法还在选字时不算）等于点「存」 */
export const enterTo = (act: () => void) => (event: KeyboardEvent) => {
  if (event.key !== 'Enter' || isComposing(event.nativeEvent)) return;
  event.preventDefault();
  act();
};

export function FormField({ label, name, value, placeholder, password = false, invalid = false, onChange, onEnter }: {
  label: string;
  /** data-field，检查照它找 */
  name: string;
  value: string;
  placeholder: string;
  password?: boolean;
  invalid?: boolean;
  onChange(value: string): void;
  onEnter(event: KeyboardEvent): void;
}) {
  return (
    <label className="set-form-row" data-field={name} data-invalid={invalid || undefined}>
      <span>{label}</span>
      <TextInput
        type={password ? 'password' : 'text'}
        value={value}
        placeholder={placeholder}
        autoComplete={password ? 'new-password' : 'off'}
        spellCheck={false}
        invalid={invalid}
        onChange={(event) => onChange(event.currentTarget.value)}
        onKeyDown={onEnter}
      />
    </label>
  );
}
