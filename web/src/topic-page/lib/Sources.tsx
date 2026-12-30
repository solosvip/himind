// 这一页从哪来：先列收藏，再列查证翻过的几处；点中的那一句用到的几处一起亮。三栏时在左边，窄了排到题目下面。
// 点一条收藏看它的原文，正看着原文的那条再点一下回到主题页：原文已经删掉的也点得开。
import { useLayoutEffect, useRef } from 'react';
import type { SourceItem } from '../../bridge';
import { Icon } from '../../icons';
import { keepFoot } from './fold/folding';
import { Grow } from './fold/Grow';
import { useOpened } from './fold/useOpened';
import { From } from './From';
import { sourceNames } from './sourceNames';
import { ROLE_WORDS, type Checked, type Site, type Sites } from './sites';

/** 查证翻过的几处分两组；以前查的没记是哪种，另放一组 */
const GROUPS = [
  ['origin', ROLE_WORDS.origin],
  ['third', ROLE_WORDS.third],
  [null, '查证来源'],
] as const;

/** 一组多过这么多处的先收着，只列头几处：查得细的一页翻过二三十个网页，全列着左边长长一条，一屏看不完 */
const FULL = 8;
const FIRST = 5;

interface GroupProps {
  /** 展开着没有记在哪个名下 */
  id: string;
  name: string;
  rows: readonly Site[];
  lit: ReadonlySet<string>;
  pageOf(site: Site): string;
  onOpenUrl(url: string): void;
}

function Group({ id, name, rows, lit, pageOf, onOpenUrl }: GroupProps) {
  const [all, toggle] = useOpened(id);
  const list = useRef<HTMLOListElement>(null), was = useRef<DOMRect | null>(null);
  useLayoutEffect(() => {
    // 排在正文前面时，收起来不带着下面正读着的字往上跳；左边那一栏不管，正文本来就不动
    if (was.current && !all && !list.current!.closest('.tp-left')) keepFoot(list.current!, was.current);
    was.current = null;
  }, [all]);
  const folds = rows.length > FULL, hidden = folds && !all ? rows.slice(FIRST) : [];
  return (
    <>
      <h4 data-group={name}>{`${name} ${rows.length} 处`}</h4>
      <ol data-group={name} ref={list}>
        {rows.map((site) => (
          <Grow as="li" key={site.key} show={!hidden.includes(site)} data-src={site.key} data-site="" data-on={lit.has(site.key) || undefined}>
            <button type="button" className="tp-from part-focus" title={pageOf(site)} onClick={() => onOpenUrl(pageOf(site))}>
              <Icon name="globe" size="sm" />
              <span>{site.name}</span>
              <Icon name="external" size="sm" />
            </button>
          </Grow>
        ))}
        {/* 收着的几处合成一行：点中的那一句用到其中哪一处，亮的是这一行，线也从它牵出去 */}
        {folds && (
          <li
            className="tp-src-more"
            data-src={hidden.length ? hidden.map((site) => site.key).join(' ') : undefined}
            data-site=""
            data-on={hidden.some((site) => lit.has(site.key)) || undefined}
          >
            <button
              type="button"
              className="tp-from part-focus"
              aria-expanded={all}
              onClick={() => {
                was.current = list.current!.getBoundingClientRect();
                toggle();
              }}
            >
              <Icon name="chevronD" size="sm" />
              <span>{all ? '收起' : `还有 ${hidden.length} 处`}</span>
            </button>
          </li>
        )}
      </ol>
    </>
  );
}

interface SourcesProps {
  /** 哪一页的来源：主题的号，看原文时是那条收藏的 */
  of: string;
  items: readonly SourceItem[];
  sites: Sites;
  /** 亮着哪几处：收藏、查证翻过的网页都写它自己的 key */
  lit: ReadonlySet<string>;
  /** 点中的那一句：一处翻过好几页的，开它查的那一页 */
  claim: Checked | undefined;
  now: Date;
  onOpenOriginal(key: string): void;
  onOpenUrl(url: string): void;
}

export function Sources({ of, items, sites, lit, claim, now, onOpenOriginal, onOpenUrl }: SourcesProps) {
  const pageOf = (site: Site) => claim?.checked.find((one) => site.urls.includes(one.url))?.url ?? site.urls[0]!;
  const names = sourceNames(items);
  return (
    <>
      <h4 data-group="items">{`来自 ${items.length} 条收藏`}</h4>
      <ol data-group="items">
        {items.map((item) => (
          <li key={item.key} data-src={item.key} data-on={lit.has(item.key) || undefined}>
            <From item={item} now={now} onOpen={() => onOpenOriginal(item.key)} called={names.get(item.key)} always />
          </li>
        ))}
      </ol>
      {GROUPS.map(([role, name]) => {
        const rows = sites.all.filter((site) => site.role === role);
        return rows.length > 0 && <Group key={name} id={`${of} ${name}`} {...{ name, rows, lit, pageOf, onOpenUrl }} />;
      })}
    </>
  );
}
