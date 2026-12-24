// 拆解方向的试跑：挑一条最近的收藏，照窗口里现在写着的说明拆一遍（没保存的改动也算），结果只给看、什么都不存。
import { useEffect, useRef, useState } from 'react';
import type { ExtractTried, ExtractTryEntry, Item, WindowShell } from '../../bridge';
import { Button, Select } from '../../parts';
import { keyOf } from '../../save-to-library';
import { sourceById } from '../../sources';

/** 下拉里列最近的几条 */
const RECENT = 30;
/** 名字最多写几个字 */
const NAME = 36;
/** 后台会等到有结果才回；万一当场回了「还在拆」，隔这么久（毫秒）再问 */
const AGAIN = 300;

type State = { kind: 'idle' } | { kind: 'running' } | { kind: 'done'; tried: ExtractTried } | { kind: 'failed'; message: string };

const nameOf = (item: Item) => {
  const line = (item.lead.split('\n')[0] ?? '').trim() || '（无文字）';
  return line.length > NAME ? `${line.slice(0, NAME)}…` : line; // 省略号例外：截断的长文
};

export function DirectionTrial({ shell, body, direction, settles }: {
  shell: WindowShell;
  body: string;
  /** 改的是哪个方向（「要你填的」照它填）；新建还没存的是 null */
  direction: string | null;
  /** 沉淀改了还没保存时带上 */
  settles?: boolean;
}) {
  const [items, setItems] = useState<readonly Item[]>([]);
  const [key, setKey] = useState('');
  const [state, setState] = useState<State>({ kind: 'idle' });
  // 第几回：关了窗口、又点了一回，之前那一回的回话不要了
  const round = useRef(0);
  useEffect(() => () => void (round.current += 1), []);

  useEffect(() => {
    void shell.page({ limit: RECENT }).then((reply) => {
      if (!reply.ok) return;
      const found = reply.value.items.filter((item) => keyOf(item));
      setItems(found);
      setKey((now) => now || (found[0] ? keyOf(found[0])! : ''));
    });
  }, [shell]);

  const run = async () => {
    round.current += 1;
    const mine = round.current;
    const stale = () => mine !== round.current;
    const fail = (message: string) => setState({ kind: 'failed', message });
    setState({ kind: 'running' });
    const made = await shell.extract.attempt({ key, body, ...(direction ? { direction } : {}), ...(settles === undefined ? {} : { settles }) });
    if (stale()) return;
    if (!made.ok) return fail(made.reason === 'offline' ? '无法连接后台' : made.message);
    for (;;) {
      const got = await shell.extract.attempted(made.value);
      if (stale()) return;
      if (!got.ok) return fail(got.reason === 'offline' ? '无法连接后台' : got.message);
      if (got.value.state !== 'running') return setState({ kind: 'done', tried: got.value });
      await new Promise((resolve) => setTimeout(resolve, AGAIN));
    }
  };

  return (
    <section className="set-trial" aria-label="试跑">
      <h3>试跑</h3>
      <p>按上述说明拆解一条收藏，结果仅供查看，不会保存。</p>
      <div className="set-trial-pick">
        <Select
          value={key}
          options={items.map((item) => ({ value: keyOf(item)!, label: nameOf(item), note: sourceById(item.source)?.name }))}
          label="试跑的收藏"
          placeholder="还没有收藏"
          disabled={!items.length}
          onChange={(next) => {
            setKey(next);
            round.current += 1;
            setState({ kind: 'idle' });
          }}
        />
        <Button busy={state.kind === 'running'} disabled={!key || !body.trim()} onClick={() => void run()} data-act="trial">
          试跑
        </Button>
      </div>
      <Result state={state} />
    </section>
  );
}

function Result({ state }: { state: State }) {
  if (state.kind === 'idle') return null;
  if (state.kind === 'running') return <p role="status">正在拆解，通常需要几十秒</p>;
  if (state.kind === 'failed') return <p role="status" data-tone="error">{state.message}</p>;
  const { tried } = state;
  if (tried.state === 'failed') return <p role="status" data-tone="error">拆解失败：{tried.why ?? '原因不明'}</p>;
  return (
    <div role="status" className="set-trial-result">
      {tried.entries.length > 0 ? <p>拆出 {tried.entries.length} 条</p> : <p>没有可拆解的内容{tried.none ? `：${tried.none}` : ''}</p>}
      {tried.entries.map((entry, i) => (
        <Entry key={i} entry={entry} />
      ))}
      {tried.dropped.length > 0 && <p>另有 {tried.dropped.length} 处在原文中找不到，已略去</p>}
    </div>
  );
}

function Entry({ entry }: { entry: ExtractTryEntry }) {
  return (
    <article className="set-trial-entry">
      <h4>{entry.title}</h4>
      {entry.summary && <p>{entry.summary}</p>}
      {entry.fields.length > 0 && (
        <dl>
          {entry.fields.map((field) => (
            <div key={field.name}>
              <dt>{field.name}</dt>
              <dd>{field.text}</dd>
            </div>
          ))}
        </dl>
      )}
      {entry.body && <p className="set-trial-body">{entry.body}</p>}
      {entry.claims.length > 0 && (
        <ul>
          {entry.claims.map((claim, i) => (
            <li key={i}>{claim.text}</li>
          ))}
        </ul>
      )}
      {entry.quotes.map((quote, i) => (
        <blockquote key={i}>{quote}</blockquote>
      ))}
    </article>
  );
}
