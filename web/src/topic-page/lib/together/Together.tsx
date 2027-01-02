// 整理时的选择：这一页是用户和助手一起整理出来的，每一回从哪条收藏开始、它是什么内容、为什么收、以后做什么事用它、写成了哪一种、
// 自己写了什么、哪几条没放进来、给了没点的。
// 收在这一页最下面，更新记录的上面；以后定整理的规矩照它看。指着一回能把这一回的选择删掉，页上写好的不动。
import type { Topic } from '../../../bridge';
import { showToast } from '../../../parts';
import { dateText, fullTimeText } from '../../../shared';
import type { Run } from '../useChange';
import { packed } from './packed';
import './together.css';

type Turn = Topic['together'][number];

interface TogetherProps {
  turns: Topic['together'];
  now: Date;
  run: Run;
  /** 去开头的那条收藏 */
  onOpen(key: string): void;
}

/** 一回里的一样：左边叫什么，右边一行一个。advised 是没点、照推荐写的 */
function Chose({ name, texts, quiet = false, advised = false }: { name: string; texts: readonly string[]; quiet?: boolean; advised?: boolean }) {
  return texts.length === 0 ? null : (
    <div data-quiet={quiet || undefined}>
      <dt>{name}{advised && <small>按推荐</small>}</dt>
      <dd>{packed(texts).map((text, i) => <span key={i}>{text}</span>)}</dd>
    </div>
  );
}

const leftOf = ({ left }: Turn) => left.map(({ title, why }) => (why ? `${title}：${why}` : title));

export function Together({ turns, now, run, onOpen }: TogetherProps) {
  const drop = async (one: Turn) => {
    const reply = await run({ op: 'forget', turn: one.turn });
    if (!reply.ok) return;
    const { turn } = reply.value;
    showToast('已删除这次整理时的选择', { actions: [{ label: '撤回', onClick: () => void run({ op: 'undo', turn }) }] });
  };
  return (
    <ol className="tp-chose">
      {turns.map((one) => (
        <li key={one.turn}>
          <header>
            <time title={fullTimeText(new Date(one.at))}>{dateText(new Date(one.at), now)}</time>
            <button type="button" className="part-focus" onClick={() => onOpen(one.item)}>{`从「${one.title}」开始`}</button>
            <button type="button" className="tp-undo part-focus" onClick={() => void drop(one)}>删除</button>
          </header>
          <dl>
            <Chose name="是什么" texts={one.what ? [one.what] : []} />
            {one.picked.map(({ title, texts, advised }) => <Chose key={title} name={title} {...{ texts, advised }} />)}
            <Chose name="写成" texts={one.makes ? [one.makes] : []} />
            <Chose name="你写的" texts={one.said ? [one.said] : []} />
            <Chose name="没有选" texts={one.passed} quiet />
            <Chose name="没写进来" texts={leftOf(one)} quiet />
          </dl>
        </li>
      ))}
    </ol>
  );
}
