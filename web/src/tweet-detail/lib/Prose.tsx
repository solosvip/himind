// 详情里的正文（主推文、推文串、评论都用它）：照 proseLines.ts 分好的一段一段、一行一行画，带记号的行字和字对齐。
// 段和段、行和行之间照原文留着换行符：看不见，抄走的时候空行还在。
// 主推文最要紧的那句（列表里露的同一句）半粗：lead 是那句，到哪为止由 proseLead.ts 照原文对。
import { Fragment } from 'react';
import { RichText } from '../../tweet';
import { leadLengths } from './proseLead';
import { prose } from './proseLines';
import './prose.css';

interface ProseProps {
  text: string;
  className: string;
  onOpen(url: string): void;
  /** 半粗的那句；不给就都一样粗 */
  lead?: string;
}

export function Prose({ text, className, onOpen, lead = '' }: ProseProps) {
  const paras = prose(text);
  const lengths = leadLengths(paras, lead);
  return (
    <div className={`prose ${className}`} data-content="">
      {paras.map((lines, n) => (
        <Fragment key={n}>
          {n > 0 && '\n\n'}
          <span className="prose-para">
            {lines.map((line, at) => {
              const strong = lengths[n]?.[at] ?? 0;
              return (
                <Fragment key={at}>
                  {at > 0 && '\n'}
                  <span className="prose-line" data-mark={line.kind ?? undefined} data-deep={line.deep ? '' : undefined}>
                    {line.mark && <span className="prose-mark">{line.mark}</span>}
                    {strong > 0 && (
                      <strong className="prose-lead">
                        <RichText text={line.text.slice(0, strong)} onOpen={onOpen} />
                      </strong>
                    )}
                    {strong < line.text.length && <RichText text={line.text.slice(strong)} onOpen={onOpen} />}
                  </span>
                </Fragment>
              );
            })}
          </span>
        </Fragment>
      ))}
    </div>
  );
}
