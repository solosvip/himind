// 要自己配的参考图：作者给了的摆成几小张，指着、键盘走到就浮出大的；没给的写要几张。
import type { Prompt } from '../../bridge';

/** made：是一套的，前几步能做出几张来，那几张不用另配 */
export function References({ prompt: { media, references }, made = 0 }: { prompt: Pick<Prompt, 'media' | 'references'>; made?: number }) {
  const given = made ? [] : media.filter((one) => one.role === 'reference'), left = references > 0 ? Math.max(0, references - made) : made ? 0 : references;
  if (!given.length) return left ? <span className="prompt-need">{left > 0 ? `${made ? '另需' : '需要'} ${left} 张参考图` : '需要参考图'}</span> : null;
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
