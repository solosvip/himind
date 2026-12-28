// 要自己配的参考图：作者给了的摆成几小张，指着、键盘走到就浮出大的；没给的写要几张。
import type { Prompt } from '../../bridge';

export function References({ prompt: { media, references } }: { prompt: Pick<Prompt, 'media' | 'references'> }) {
  const given = media.filter((one) => one.role === 'reference');
  if (!given.length) return references ? <span className="prompt-need">{references > 0 ? `需要 ${references} 张参考图` : '需要参考图'}</span> : null;
  return (
    <>
      <span className="prompt-need">参考图</span>
      <span className="prompt-refs">
        {given.map(({ small, src, url }, index) => {
          const whole = src ?? url;
          return whole && (
            <button key={whole} type="button" className="part-focus" aria-label={`参考图 ${index + 1}`}>
              <img src={small?.src ?? whole} alt="" draggable={false} />
              <img className="prompt-ref-big" src={whole} alt="" loading="lazy" draggable={false} />
            </button>
          );
        })}
      </span>
    </>
  );
}
