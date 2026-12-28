// 这一页从哪来：先列收藏，再列查证翻过的几处；点中的那一句用到的几处一起亮。三栏时在左边，窄了排到题目下面。
// 点一条收藏看它的原文，正看着原文的那条再点一下回到主题页：原文已经删掉的也点得开。
import { Fragment } from 'react';
import type { SourceItem } from '../../bridge';
import { Icon } from '../../icons';
import { From } from './From';
import { ROLE_WORDS, type Checked, type Site, type Sites } from './sites';

/** 查证翻过的几处分两组；以前查的没记是哪种，另放一组 */
const GROUPS = [
  ['origin', ROLE_WORDS.origin],
  ['third', ROLE_WORDS.third],
  [null, '查证来源'],
] as const;

interface SourcesProps {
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

export function Sources({ items, sites, lit, claim, now, onOpenOriginal, onOpenUrl }: SourcesProps) {
  const pageOf = (site: Site) => claim?.checked.find((one) => site.urls.includes(one.url))?.url ?? site.urls[0]!;
  return (
    <>
      <h4 data-group="items">{`来自 ${items.length} 条收藏`}</h4>
      <ol data-group="items">
        {items.map((item) => (
          <li key={item.key} data-src={item.key} data-on={lit.has(item.key) || undefined}>
            <From item={item} now={now} onOpen={() => onOpenOriginal(item.key)} always />
          </li>
        ))}
      </ol>
      {GROUPS.map(([role, name]) => {
        const rows = sites.all.filter((site) => site.role === role);
        return (
          rows.length > 0 && (
            <Fragment key={name}>
              <h4 data-group={name}>{`${name} ${rows.length} 处`}</h4>
              <ol data-group={name}>
                {rows.map((site) => (
                  <li key={site.key} data-src={site.key} data-site="" data-on={lit.has(site.key) || undefined}>
                    <button type="button" className="tp-from part-focus" title={pageOf(site)} onClick={() => onOpenUrl(pageOf(site))}>
                      <Icon name="globe" size="sm" />
                      <span>{site.name}</span>
                    </button>
                  </li>
                ))}
              </ol>
            </Fragment>
          )
        );
      })}
    </>
  );
}
