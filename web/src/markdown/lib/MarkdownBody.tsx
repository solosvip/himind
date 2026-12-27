// MD 正文排成元素（照新原型 MD排版.js、样式-文件.css）：节（h2）、节里的小标题（h3，再小的 h4）、段落、表格、待办、分隔线、代码块（带复制）、
// 代码块左上角写 ``` 后面写的语言（待定第 27 张），提示框（按类型配颜色和图标）、引用（左边一条竖线，和 Obsidian、推文长文里的引用一样）、图片（网上的直接显示，加载不出来时说一声；
// 笔记文件夹里的写「未找到图片」）。链接点了做什么由用的人给：网址用浏览器打开、「#某一节」滑过去、双链按文件名打开收过的那篇。
// 标题的元素 id 是「sec-」加目录里的编号，目录按它滑过去（sectionDomId）。
import { Fragment, useState, type ReactNode } from 'react';
import { Icon } from '../../icons';
import { Button } from '../../parts';
import { findHead, type ListGroup, type MdDoc, type MdNode } from './document';
import type { Inline, LinkTarget } from './inline';
import './markdown.css';

export interface MarkdownLinks {
  /** 网址：用浏览器打开 */
  url(url: string): void;
  /** 双链到的那篇收过没有（没收过的、在废纸篓里的淡一些） */
  noteFound(name: string): boolean;
  /** 点了双链 */
  note(name: string): void;
  /** 点了「#某一节」：id 是这篇里那个标题的编号，这篇里没有是 null */
  section(id: string | null, name: string): void;
  /** 代码块的「复制」 */
  copy(text: string): void;
}

export interface MarkdownBodyProps {
  doc: MdDoc;
  links: MarkdownLinks;
  /** 正文里的图自己画（哔哩哔哩的专栏：点开看大图、从备份恢复）；没给、回 null 的照这里的画 */
  image?: DrawImage;
}
export type DrawImage = (src: string) => ReactNode;

/** 目录里一项对应的元素 id */
export const sectionDomId = (id: string) => `sec-${id}`;

export function MarkdownBody({ doc, links, image }: MarkdownBodyProps) {
  const ctx = { doc, links, image };
  return (
    <div className="md-body" data-content="">
      {nodes(doc.lead, ctx)}
      {/* 照第几节认，不照名字：翻译把小标题换成中文时这一节不重画（重画的话里面的图会闪一下） */}
      {doc.sections.map((sec, n) => (
        <section key={n} className="md-sec" id={sectionDomId(sec.id)}>
          <h2>{inlines(sec.heading, ctx)}</h2>
          {nodes(sec.body, ctx)}
        </section>
      ))}
    </div>
  );
}

interface Ctx {
  doc: MdDoc;
  links: MarkdownLinks;
  image: DrawImage | undefined;
}

function nodes(list: MdNode[], ctx: Ctx): ReactNode {
  return list.map((node, i) => <Fragment key={i}>{one(node, ctx)}</Fragment>);
}

function lines(rows: Inline[][], ctx: Ctx): ReactNode {
  return rows.map((row, j) => (
    <Fragment key={j}>
      {j > 0 && <br />}
      {inlines(row, ctx)}
    </Fragment>
  ));
}

function one(node: MdNode, ctx: Ctx): ReactNode {
  switch (node.k) {
    case 'p':
      return <p>{lines(node.lines, ctx)}</p>;
    case 'h':
      return node.level === 3 ? (
        <h3 id={node.id === null ? undefined : sectionDomId(node.id)}>{inlines(node.text, ctx)}</h3>
      ) : (
        <h4 className="md-h4" id={node.id === null ? undefined : sectionDomId(node.id)}>
          {inlines(node.text, ctx)}
        </h4>
      );
    case 'hr':
      return <hr />;
    case 'code':
      return (
        <div className="md-code">
          {node.lang && <div className="md-code-lang">{node.lang}</div>}
          <pre>{node.text}</pre>
          <Button size="sm" className="md-code-copy" onClick={() => ctx.links.copy(node.text)}>
            <Icon name="copy" size="md" />
            复制
          </Button>
        </div>
      );
    case 'quote':
      return <blockquote className="md-quote">{nodes(node.body, ctx)}</blockquote>;
    case 'callout':
      return (
        <div className="md-callout" data-tone={node.tone}>
          <div className="md-callout-title">
            <Icon name={node.icon} size="md" />
            <span>{inlines(node.title, ctx)}</span>
          </div>
          {nodes(node.body, ctx)}
        </div>
      );
    case 'list':
      return groups(node.groups, ctx);
    case 'table':
      return (
        <div className="md-table">
          <table>
            <thead>
              <tr>
                {node.head.map((cell, j) => (
                  <th key={j} style={{ textAlign: node.align[j] ?? undefined }}>
                    {inlines(cell, ctx)}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {node.rows.map((row, r) => (
                <tr key={r}>
                  {row.map((cell, j) => (
                    <td key={j} style={{ textAlign: node.align[j] ?? undefined }}>
                      {inlines(cell, ctx)}
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      );
  }
}

function groups(list: ListGroup[], ctx: Ctx): ReactNode {
  return list.map((g, i) => {
    const items = g.items.map((x, j) =>
      x.done === null ? (
        <li key={j}>
          {lines(x.lines, ctx)}
          {groups(x.kids, ctx)}
        </li>
      ) : (
        <li key={j} className="md-task" data-done={x.done ? '' : undefined}>
          <span className="md-check" role="img" aria-label={x.done ? '已完成' : '未完成'} data-on={x.done ? '' : undefined}>
            {x.done && <Icon name="check" size="sm" />}
          </span>
          <span className="md-task-t">{lines(x.lines, ctx)}</span>
          {groups(x.kids, ctx)}
        </li>
      ),
    );
    return g.ordered ? (
      <ol key={i} className="md-list" start={g.start ?? undefined}>
        {items}
      </ol>
    ) : (
      <ul key={i} className="md-list">
        {items}
      </ul>
    );
  });
}

function inlines(list: Inline[], ctx: Ctx): ReactNode {
  return list.map((x, i) => <Fragment key={i}>{inlineOne(x, ctx)}</Fragment>);
}

function inlineOne(x: Inline, ctx: Ctx): ReactNode {
  switch (x.k) {
    case 'text':
      return x.text;
    case 'code':
      return <code>{x.text}</code>;
    case 'br':
      return <br />;
    case 'b':
      return <b>{inlines(x.kids, ctx)}</b>;
    case 'i':
      return <i>{inlines(x.kids, ctx)}</i>;
    case 's':
      return <s>{inlines(x.kids, ctx)}</s>;
    case 'mark':
      return <mark>{inlines(x.kids, ctx)}</mark>;
    case 'img':
      return ctx.image?.(x.src) ?? <MdImage src={x.src} alt={x.alt} width={x.width} />;
    case 'missing':
      return <Missing name={x.name} why="未找到图片" />;
    case 'link':
      return <MdLink to={x.to} wiki={x.wiki} ctx={ctx}>{inlines(x.kids, ctx)}</MdLink>;
  }
}

function MdLink({ to, wiki, ctx, children }: { to: LinkTarget; wiki: boolean; ctx: Ctx; children: ReactNode }) {
  const gone = to.kind === 'note' && !ctx.links.noteFound(to.name);
  const open = () => {
    if (to.kind === 'url') ctx.links.url(to.url);
    else if (to.kind === 'note') ctx.links.note(to.name);
    else ctx.links.section(findHead(ctx.doc, to.name), to.name);
  };
  return (
    <a
      className={wiki ? 'md-wiki' : 'md-link'}
      data-gone={gone ? '' : undefined}
      href={to.kind === 'url' ? to.url : '#'}
      data-tip={to.kind === 'url' ? to.url : undefined}
      onClick={(event) => {
        event.preventDefault();
        open();
      }}
    >
      {children}
    </a>
  );
}

function MdImage({ src, alt, width }: { src: string; alt: string; width: number | null }) {
  const [broken, setBroken] = useState(false);
  if (broken) return <Missing name={alt || (src.split(/[?#]/)[0]!.split('/').pop() ?? src)} why="图片无法加载" />;
  return <img className="md-img" src={src} alt={alt} loading="lazy" style={width === null ? undefined : { width }} onError={() => setBroken(true)} />;
}

function Missing({ name, why }: { name: string; why: string }) {
  return (
    <span className="md-img-gone">
      <Icon name="image" size="md" />
      {`${why}：${name}`}
    </span>
  );
}
