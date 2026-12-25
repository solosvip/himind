// 一个项目的介绍新旧两份并排（GitHub这条线第 13 张）：只列不一样的几样，左边现有、右边新的。重新生成的先看再换、全部重新整理的样本（设置「GitHub」）都用它。
import type { ProjectIntro } from '../../bridge';
import { introDiff } from './introDiff';
import './introCompare.css';

export function IntroCompare({ intro, fresh }: { intro: ProjectIntro; fresh: ProjectIntro }) {
  return introDiff(intro, fresh).map((one) => (
    <div key={one.name} className="intro-compare-row">
      <h3>{one.name}</h3>
      <div>
        <Side side="old" said={one.old} />
        <Side side="new" said={one.fresh} />
      </div>
    </div>
  ));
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
