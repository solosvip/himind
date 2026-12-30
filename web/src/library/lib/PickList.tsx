// 选题（拿来挑的方向）：题目放大了看，下面是从哪个角度讲；右边是给谁看、趁不趁早这些短栏，写没写过（点开改），从哪条收藏来的。
// 左边一颗星，工具栏里能只看标星的。日子过了的题目浅一档。标成另一种、取消了星的那条在原处淡出，下面的滑上来。
import { Fragment } from 'react';
import type { EntryRow, IdeaState, WindowShell } from '../../bridge';
import { changeKnowledge, type Listing } from '../../knowledge';
import { CardWall } from '../../long-list';
import { RowButton, showToast, tokenPx } from '../../parts';
import { IdeaLink, IdeaMark } from './Idea';
import { Source } from './Source';
import { Phrased } from './Phrased';
import './pickList.css';

/** leaves：只看标星的时候取消一颗，这条就从眼前走了，说一声、能撤销 */
async function star(shell: WindowShell, id: string, on: boolean, leaves = false): Promise<void> {
  const done = await changeKnowledge(shell, { op: 'star', id, on });
  if (!done.ok) return void showToast(`无法${on ? '标星' : '取消星标'}：${done.message}`, { icon: 'alert' });
  if (!leaves) return;
  const undo = async () => {
    const back = await changeKnowledge(shell, { op: 'undo', turn: done.value.turn });
    if (!back.ok) showToast(`无法撤销：${back.message}`, { icon: 'alert' });
  };
  showToast('已取消星标', { actions: [{ label: '撤销', onClick: () => void undo() }] });
}

interface Props {
  shell: WindowShell;
  listing: Listing;
  /** 看的是哪一种；自己建的方向也有 */
  state: IdeaState;
  /** 只看标星的 */
  starred: boolean;
  rows: readonly EntryRow[];
  onOpen(id: string): void;
  onView(index: number): void;
}

/** 一张没画出来以前多高：题目和那一句照字数折行 */
function estimate(row: EntryRow, width: number): number {
  const main = Math.min(width, tokenPx('--kb-pick-main'));
  const lines = (text: string, letter: string) => Math.ceil(text.length / Math.max(6, Math.floor(main / tokenPx(letter))));
  const title = lines(row.title, '--kb-pick-letter') * tokenPx('--kb-pick-line');
  return tokenPx('--kb-pick-rest') + title + lines(row.summary, '--kb-pick-say-letter') * tokenPx('--kb-pick-say-line');
}

export function PickList({ shell, listing, state, starred, rows, onOpen, onView }: Props) {
  const first = rows[0]?.id;
  return (
    <CardWall
      className="kb-pick"
      rows={rows}
      rowKey={(row) => row.id}
      estimate={estimate}
      place={`kb/${listing.direction.id}/${state}`}
      fromStart
      moves
      label={listing.direction.name}
      onView={onView}
      renderCard={(row, _, at) => (
        <li
          key={at.key}
          className="kb-pi"
          style={at.style}
          data-card-key={at.key}
          data-first={row.id === first || undefined}
          data-late={row.idea?.late || undefined}
        >
          <div className="kb-pi-in">
            <RowButton
              icon={row.starred ? 'starFill' : 'star'}
              iconSize="md"
              tone="star"
              label={row.starred ? '取消星标' : '标星'}
              pressed={row.starred}
              onClick={() => void star(shell, row.id, !row.starred, starred)}
            />
            <button type="button" className="kb-pi-open part-focus" onClick={() => onOpen(row.id)}>
              <b>
                <Phrased text={row.title} />
              </b>
              <span>{row.summary}</span>
            </button>
            <dl>
              {row.fields.map((one) => (
                <Fragment key={one.name}>
                  <dt>{one.name}</dt>
                  <dd>{one.text}</dd>
                </Fragment>
              ))}
              {row.idea && (
                <>
                  <dt>状态</dt>
                  <dd>
                    <IdeaMark shell={shell} id={row.id} idea={row.idea} />
                  </dd>
                </>
              )}
              {row.idea?.url && (
                <>
                  <dt>发布</dt>
                  <dd>
                    <IdeaLink shell={shell} url={row.idea.url} />
                  </dd>
                </>
              )}
              <dt>来自</dt>
              <dd>
                <Source item={row.item} />
              </dd>
            </dl>
          </div>
        </li>
      )}
    />
  );
}
