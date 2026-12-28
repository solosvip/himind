// 这一页从哪来：先列收藏，再列查证翻过的几处；点中的那一句用到的几处一起亮。三栏时在左边，窄了排到题目下面。
import { Fragment } from 'react';
import type { Claim, SourceItem, Topic } from '../../bridge';
import { Icon } from '../../icons';
import { From } from './From';
import { ROLE_WORDS, type Site, type Sites } from './sites';

/** 查证翻过的几处分两组；以前查的没记是哪种，另放一组 */
const GROUPS = [
  ['origin', ROLE_WORDS.origin],
  ['third', ROLE_WORDS.third],
  [null, '查证来源'],
] as const;

interface SourcesProps {
  topic: Topic;
  sites: Sites;
  /** 点中的那一句 */
  claim: Claim | undefined;
  now: Date;
  onOpenItem(item: SourceItem): void;
  onOpenUrl(url: string): void;
}

export function Sources({ topic, sites, claim, now, onOpenItem, onOpenUrl }: SourcesProps) {
  const fromItems = new Set(claim?.supports.map((one) => one.item)), fromSites = new Set(sites.of(claim));
  // 一处翻过好几页的：开点中那句查的那一页
  const pageOf = (site: Site) => claim?.checked.find((one) => site.urls.includes(one.url))?.url ?? site.urls[0]!;
  return (
    <>
      <h4>{`来自 ${topic.sources.length} 条收藏`}</h4>
      <ol>
        {topic.sources.map((item) => (
          <li key={item.key} data-src={item.key} data-on={fromItems.has(item.key) || undefined}>
            <From item={item} now={now} onOpen={onOpenItem} />
          </li>
        ))}
      </ol>
      {GROUPS.map(([role, name]) => {
        const rows = sites.all.filter((site) => site.role === role);
        return (
          rows.length > 0 && (
            <Fragment key={name}>
              <h4>{`${name} ${rows.length} 处`}</h4>
              <ol>
                {rows.map((site) => (
                  <li key={site.key} data-src={site.key} data-site="" data-on={fromSites.has(site.key) || undefined}>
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
