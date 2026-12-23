// 推文正文（照新原型 推特.js 的 richText）：话题、@ 谁、链接写成 X 的蓝色，别的照写。
// onOpen：链接能点（详情里），点了交给它在浏览器里打开（外框的 open），显示时去掉 https:// 、太长的截一截（和 X 一样）；
// 列表里不给：整行点了是打开详情，链接只是蓝字。
// marks：搜索结果里标出搜到的词（第 18 张工单，新原型 推特.js 的 richText）；话题、@、链接里的不标。
import { Marked } from '../../parts';
import { textParts } from './tweetText';
import './tweet.css';

/** 链接显示时最多几个字，再长截掉写「…」 */
const LINK_SHOWN = 30;

export function shortLink(url: string): string {
  const bare = url.replace(/^https?:\/\/(www\.)?/, '');
  return bare.length > LINK_SHOWN ? `${bare.slice(0, LINK_SHOWN - 1)}…` : bare; // 省略号例外：截断的长文
}

export function RichText({ text, onOpen, marks }: { text: string; onOpen?(url: string): void; marks?: readonly string[] }) {
  return textParts(text).map((part, n) => {
    if (!part.link) return marks?.length ? <Marked key={n} text={part.text} words={marks} /> : part.text;
    if (onOpen && /^https?:\/\//.test(part.text)) {
      const url = part.text;
      return (
        <a
          key={n}
          className="tw-link part-focus"
          href={url}
          title={url}
          onClick={(event) => {
            event.preventDefault();
            onOpen(url);
          }}
        >
          {shortLink(url)}
        </a>
      );
    }
    return (
      <span key={n} className="tw-link">
        {part.text}
      </span>
    );
  });
}
