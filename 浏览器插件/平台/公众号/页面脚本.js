(() => {
  "use strict";

  // 读公众号页面脚本的原文（不运行页面的脚本）：文章编号、发布时间、类型、公众号名和头像这些（文章数据.js），短文的字（短文.js），小绿书的图和字（小绿书.js）。
  // 脚本里的字符串照 JavaScript 的写法写（转义、单双引号），地址、字里的 & 还常写成网页的 &amp;，这里换回字。

  // 脚本里的转义（\x26、中、\n、\/、\"）换回字符：短文、小绿书的字里有 \n 换行（第 08 张），不能当成字母 n
  const CONTROL = Object.freeze({ n: "\n", r: "\r", t: "\t" });
  function unescapeScript(text) {
    return text.replace(/\\(x[0-9a-fA-F]{2}|u[0-9a-fA-F]{4}|.)/g, (_, code) =>
      code[0] === "x" || code[0] === "u" ? String.fromCharCode(parseInt(code.slice(1), 16)) : CONTROL[code] ?? code,
    );
  }

  // 地址里写成 &amp; 的这些（页面把 & 先写成 \x26amp;）：一遍换完，换出来的 & 不再当成下一个的开头；不像样的编号原样留着
  const NAMED = Object.freeze({ quot: '"', amp: "&", lt: "<", gt: ">", apos: "'" });
  function decodeEntities(text) {
    return text.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (whole, code) => {
      if (code[0] !== "#") return NAMED[code.toLowerCase()] ?? whole;
      const point = /^#x/i.test(code) ? parseInt(code.slice(2), 16) : Number(code.slice(1));
      return point > 0 && point <= 0x10ffff ? String.fromCodePoint(point) : whole;
    });
  }

  // 一个字符串（单引号、双引号的都算，里面可以有转义）；地址里的 \x26amp; 带分号，不能拿分号断句
  const STRING = String.raw`"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'`;
  // 等号后面先垫的那一句（短文的字这么写）：跳过
  const NEVER = String.raw`(?:window\.a_value_which_never_exists\s*\|\|\s*)?`;

  /** 一个带引号的字符串（照 STRING 认出来的）换回字：转义、网页写法都还原，前后空白去掉 */
  const stringValue = (literal) => decodeEntities(unescapeScript(literal.slice(1, -1))).trim();

  /**
   * 页面脚本里 var 名字 = …; 的值：等号后面用 || 连着的几个字符串取第一个不空的（真页面常写「"" || "值"」），直接写的数字也认。
   * 写成 window.名字 = … 的也认（开源项目 RSSHub 见过的写法）；等号后面先垫一句 window.a_value_which_never_exists || 的
   * （短文的字就这么写，第 08 张）跳过它。
   * 同一个名字写了几处的，按先后取第一个不空的；只认一行开头或分号后面的，被「//」注释掉的那行不算。
   */
  function scriptValue(scripts, name) {
    const start = String.raw`(?:^|[;{(])[ \t]*(?:var\s+|window\.)${name}\s*=\s*${NEVER}`;
    const line = new RegExp(String.raw`${start}((?:(?:${STRING})\s*(?:\|\|\s*)?)+|\d+)`, "gm");
    for (const text of scripts) {
      for (const match of text.matchAll(line)) {
        if (/^\d+$/.test(match[1])) return match[1];
        for (const literal of match[1].matchAll(new RegExp(STRING, "g"))) {
          const value = stringValue(literal[0]);
          if (value) return value;
        }
      }
    }
    return "";
  }

  // ---------- 读对象、数组（小绿书的图，第 08 张）：照字符串和括号数层，里面再套的不算 ----------

  /** text[at] 是引号：回和它配对的那个引号在哪；字符串没写完（到了行尾）回 -1 */
  function closing(text, at) {
    for (let next = at + 1; next < text.length; next++) {
      if (text[next] === "\\") next++;
      else if (text[next] === text[at]) return next;
      else if (text[next] === "\n") return -1;
    }
    return -1;
  }

  /** text[from] 是 { 或 [：回它直接装着的那一层（字符串原样，里面再套的 {…}、[…] 去掉）和它在哪结束；没写完回 null */
  function flat(text, from) {
    let content = "";
    let depth = 0;
    for (let at = from; at < text.length; at++) {
      const char = text[at];
      if (char === '"' || char === "'") {
        const end = closing(text, at);
        if (end < 0) return null;
        if (depth === 1) content += text.slice(at, end + 1);
        at = end;
      } else if (char === "{" || char === "[") {
        depth += 1;
      } else if (char === "}" || char === "]") {
        depth -= 1;
        if (depth === 0) return { content, end: at };
      } else if (depth === 1) {
        content += char;
      }
    }
    return null;
  }

  /** text[from] 是 [：回它直接装着的每个 {…} 那一层 */
  function objects(text, from) {
    const found = [];
    let depth = 0;
    for (let at = from; at < text.length; at++) {
      const char = text[at];
      if (char === '"' || char === "'") {
        const end = closing(text, at);
        if (end < 0) break;
        at = end;
      } else if (char === "{" && depth === 1) {
        const object = flat(text, at);
        if (!object) break;
        found.push(object.content);
        at = object.end;
      } else if (char === "{" || char === "[") {
        depth += 1;
      } else if (char === "}" || char === "]") {
        depth -= 1;
        if (depth === 0) break;
      }
    }
    return found;
  }

  /** 一层里的一项（名字可以带引号）：字符串换回字，直接写的数字照写；没有回空的 */
  function field(content, name) {
    const found = new RegExp(String.raw`(?:^|[\s,])["']?${name}["']?\s*:\s*(?:(${STRING})|(\d+))`).exec(content);
    return found ? (found[1] ? stringValue(found[1]) : found[2]) : "";
  }

  /** 页面脚本里 名字 = 或 名字: 后面那个 { 或 [ 在哪（第一份写着它的脚本），没有回 null */
  function after(scripts, name, opening) {
    const start = new RegExp(String.raw`${name}\s*[=:]\s*` + (opening === "[" ? "\\[" : "\\{"));
    for (const text of scripts) {
      const found = start.exec(text);
      if (found) return { text, at: found.index + found[0].length - 1 };
    }
    return null;
  }

  /**
   * window.cgiDataNew = { … } 最外一层的一项（名字: '…'，里面再套的不算）：2026-12 的真短文、小绿书把公众号名、头像、编号
   * 只写在这里，不写 var（公众号这条线第 08 张，拿用户给的两篇真页面核对的）。没有回空的
   */
  function cgiValue(scripts, name) {
    const data = after(scripts, "cgiDataNew", "{");
    const top = data && flat(data.text, data.at);
    return top ? field(top.content, name) : "";
  }

  globalThis.HimindWechatScript = Object.freeze({ after, cgiValue, field, flat, objects, scriptValue });
})();
