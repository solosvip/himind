// Linux 上的全链路检查用：替 himind 外框在网页和后台之间转话。网页、后台都是真的那一份，只有外框（要苹果的窗口）换成它和后台浏览器。
// 要的参数和外框一样（开场.sh 那一句不用改），多一个 --web 说网页在哪：
//   node 桥.mjs --web <打包好的网页> --agent-port <后台> --check-control <检查口> --pick-folder <选文件夹时回哪个> [--copied <复制的字写进哪个文件>]
// 消息的样子照 app/Sources/Shell/BridgeMessage.swift；能转哪些路照 app/Tests/Samples/ForwardedPaths.json（Swift 那边的检查对着它）。
// 外框会做、这里没接的事一律答 501 并写进日志，不装作成了：要查那几件，放到苹果机器的真窗口里查。
import { execFile, spawn } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import http from 'node:http';
import { extname, join } from 'node:path';
import { promisify } from 'node:util';
import { noticeSlow } from './没回的问话.mjs';

const option = (name) => (process.argv.includes(name) ? process.argv[process.argv.indexOf(name) + 1] : undefined);
const [web, agentPort, controlPort] = ['--web', '--agent-port', '--check-control'].map(option);
const pickFolder = option('--pick-folder')?.replace(/\/$/, '');
const copied = option('--copied');
const injected = readFileSync(new URL('桥-网页里.js', import.meta.url), 'utf8');
const forwarded = new Set(JSON.parse(readFileSync(new URL('../../app/Tests/Samples/ForwardedPaths.json', import.meta.url), 'utf8')));
const log = (text) => process.stdout.write(`${new Date().toISOString().slice(11, 23)} ${text}\n`);
const pause = (ms) => new Promise((done) => setTimeout(done, ms));

/** 问本机的一个服务，整个读回来；`watch` 拿得到正在问的那个请求 */
const ask = (port, method, path, body, watch) =>
  new Promise((done, failed) => {
    const { pathname, search } = new URL(path, 'http://127.0.0.1'); // 路里的汉字、空格照规矩写
    const sending = body === undefined ? {} : { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) };
    // 每回另开一条线：后台重启过，旧的那条已经断了，接着用会当成后台没开
    const request = http.request({ host: '127.0.0.1', port, method, path: pathname + search, headers: sending, agent: false }, async (reply) => {
      try {
        const parts = [];
        for await (const part of reply) parts.push(part);
        done({ status: reply.statusCode, headers: reply.headers, body: Buffer.concat(parts) });
      } catch (error) {
        failed(error);
      }
    });
    request.on('error', failed);
    watch?.(request);
    request.end(body);
  });
/** 问后台一句：好几秒没回就记进日志 */
const askBackend = (method, path, body) => noticeSlow(`${method} ${path}`, log, (watch) => ask(agentPort, method, path, body, watch));

// —— 说给网页听的：网页开着一条一直听的线。网页重开就换了一代，上一代问的不再答
let page = null;
let generation = 0;
let ready = false;
let online;
const push = (what) => page?.write(`data: ${JSON.stringify(what)}\n\n`);
const tell = (message) => ready && push({ receive: message });
const answer = (id, status, body) => ({ type: 'response', id, status, body });
const refuse = (id, status, reason) => answer(id, status, { error: reason });

// —— 后台有没有新东西：一直问，和外框的 AgentWatch 一个规矩
async function watch() {
  let after = 0;
  let instance;
  for (;;) {
    try {
      const reply = await ask(agentPort, 'GET', `/v1/events?after=${after}${instance ? `&instance=${encodeURIComponent(instance)}` : ''}`);
      if (reply.status !== 200) throw new Error(`后台回 ${reply.status}`);
      const events = JSON.parse(reply.body);
      if (online !== true) {
        online = true;
        tell({ type: 'agent', online });
      } else {
        if (events.changed == null || events.changed.length) tell({ type: 'changed', ids: events.changed ?? null });
        if (events.categories === true) tell({ type: 'categories' });
        if (events.knowledge) tell({ type: 'kb', ids: events.knowledge });
        if (events.prompts) tell({ type: 'prompts', ids: events.prompts });
      }
      ({ seq: after, instance } = events);
    } catch (error) {
      if (online !== false) {
        online = false;
        log(`后台连接：${error.message}`);
        tell({ type: 'agent', online });
      }
      after = 0;
      instance = undefined;
      await pause(1000);
    }
  }
}

// —— 网页说的话
async function forward({ id, method, path, body }) {
  if (!path.startsWith('/') || path.startsWith('//') || !forwarded.has(new URL(path, 'http://127.0.0.1').pathname)) {
    return refuse(id, 403, `外框不转这条路：${path}`);
  }
  try {
    const reply = await askBackend(method, path, body ?? undefined);
    let said = null;
    try { said = JSON.parse(reply.body); } catch { /* 回的不是 JSON：和外框一样当空的 */ }
    return answer(id, reply.status, said);
  } catch {
    return refuse(id, 0, '无法连接后台');
  }
}
const handlers = {
  ready() {
    ready = true;
    tell({ type: 'active', active: false }); // 检查版的窗口一直开在别的窗口后面
    if (online !== undefined) tell({ type: 'agent', online });
  },
  request: forward,
  // 选 HiGitHub 的导出文件、选一张封面：回备份盘里那一份（HiGitHub导入.sh 放的）
  pick({ id, what }) {
    if (what === 'folder') return answer(id, 200, { path: pickFolder ?? null });
    const file = { 'higithub-export': 'higithub-export.json', 'cover-image': 'cover.png' }[what];
    return file && pickFolder ? answer(id, 200, { path: join(pickFolder, file) }) : refuse(id, 501, `桥没接选「${what}」`);
  },
  library: ({ id }) => refuse(id, 409, '资料库的位置已设置'),
  copy({ text }) { if (copied) writeFileSync(copied, text); },
  open({ url }) { log(`打开网址：${url}`); },
  controls() {}, traffic() {}, menu() {}, cancelAdding() {},
};
async function said(message) {
  const asked = generation;
  const reply = handlers[message.type]
    ? await handlers[message.type](message)
    : (log(`✗ 桥没接「${message.type}」：${JSON.stringify(message).slice(0, 200)}`), message.id && refuse(message.id, 501, `桥没接「${message.type}」`));
  if (reply && asked === generation) tell(reply);
}

// —— 检查口：领一个式子、交给网页算、把结果交回去
let working = null;
const settle = (result) => {
  const { done, late } = working ?? {};
  clearTimeout(late);
  working = null;
  done?.(result);
};
/** 交给网页算；网页还没开好就先放着，开好了再交（listen） */
function hand() {
  working.sent = page !== null;
  push({ job: working.job });
}
async function serveChecks() {
  for (;;) {
    try {
      const next = await ask(controlPort, 'GET', '/next');
      if (next.status !== 200) continue;
      const job = JSON.parse(next.body);
      const result = job.expression.startsWith('himind:')
        ? { id: job.id, error: `桥没接 ${job.expression.slice(0, 40)}：这一步要在真窗口里查` }
        : await new Promise((done) => {
            // 检查口只等 30 秒：过了还没算完就不等了，接着领下一个
            working = { id: job.id, job, done, late: setTimeout(() => settle({ id: job.id, error: '网页 30 秒没算完' }), 30_000) };
            hand();
          });
      await ask(controlPort, 'POST', '/result', JSON.stringify(result));
    } catch {
      await pause(200);
    }
  }
}

// —— 网页要的东西
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.woff2': 'font/woff2', '.wasm': 'application/wasm', '.mjs': 'text/javascript' };
/** 往一页的最前面塞程序：原版自带的规定不许它跑程序，写在规定前面才跑得了 */
const inFront = (html, script) => html.replace(/<head[^>]*>/i, (head) => `${head}<script>${script.replaceAll('</script', '<\\/script')}</script>`);
/** himind:// 后面那一段 → 后台的哪条路（外框的 AppScheme、Shared 的 PageFile） */
function backendPath(at) {
  const [host, ...rest] = at.split('/');
  if (host === 'files') return `/v1/files/${rest.join('/')}`;
  if (host !== 'page') return null;
  const [item, folder, name] = rest.map(decodeURIComponent);
  if (rest.length === 2 && folder === '原版.html') return `/v1/pages/${item}`;
  if (rest.length === 3 && folder === '图片') return `/v1/files/item/${item}/${name}`;
  return rest.length === 3 && folder === '原版' ? `/v1/pages/${item}/${name}` : null;
}
async function himindFile(request, response, url) {
  const path = backendPath(url.pathname.slice('/himind/'.length));
  const reply = path && (await askBackend('GET', path + url.search).catch(() => null));
  if (reply?.status !== 200) return response.writeHead(404).end();
  let type = reply.headers['content-type'] ?? 'application/octet-stream';
  let { body } = reply;
  if (path.startsWith('/v1/pages/') && path.split('/').length === 4) {
    type = types['.html'];
    const frame = readFileSync(join(web, 'page-frame.js'), 'utf8');
    body = Buffer.from(inFront(body.toString(), `window.himindFrame = () => {${frame}\n};\n${injected}`));
  }
  const headers = { 'Content-Type': type, 'Cache-Control': reply.headers['cache-control'] ?? 'no-store', 'Accept-Ranges': 'bytes' };
  // 放视频的只要一段：后台给整份，这里切（外框的 ByteRange）
  const range = /^bytes=(\d+)-(\d*)$/.exec(request.headers.range ?? '');
  if (!range) return response.writeHead(200, { ...headers, 'Content-Length': body.length }).end(body);
  const [from, to] = [Number(range[1]), Math.min(range[2] ? Number(range[2]) : Infinity, body.length - 1)];
  if (from > to) return response.writeHead(416, { 'Content-Range': `bytes */${body.length}` }).end();
  const slice = body.subarray(from, to + 1);
  return response.writeHead(206, { ...headers, 'Content-Range': `bytes ${from}-${to}/${body.length}`, 'Content-Length': slice.length }).end(slice);
}
const posted = {
  say: said,
  result: (result) => working?.id === result.id && settle(result),
  trouble: ({ text }) => log(`网页报错：${text}`),
};
function listen(request, response) {
  generation += 1;
  ready = false;
  response.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store' });
  response.write(':\n\n');
  page = response;
  // 算到一半网页重开了：不再算一遍（里面可能点了东西），和真外框一样当没算成
  if (working?.sent) settle({ id: working.id, error: '网页重开了，这个式子没算完' });
  else if (working) hand();
  request.on('close', () => {
    if (page !== response) return;
    page = null;
    ready = false;
  });
}
const server = http.createServer(async (request, response) => {
  try {
    const url = new URL(request.url, 'http://127.0.0.1');
    if (url.pathname === '/__bridge/listen') return listen(request, response);
    if (url.pathname.startsWith('/himind/')) return await himindFile(request, response, url);
    if (request.method === 'POST') {
      const parts = [];
      for await (const part of request) parts.push(part);
      response.writeHead(204).end();
      return await posted[url.pathname.slice('/__bridge/'.length)]?.(JSON.parse(Buffer.concat(parts)));
    }
    const file = join(web, decodeURIComponent(url.pathname === '/' ? '/index.html' : url.pathname));
    const body = readFileSync(file);
    response.writeHead(200, { 'Content-Type': types[extname(file)] ?? 'application/octet-stream', 'Cache-Control': 'no-store' });
    return response.end(file.endsWith('index.html') ? inFront(body.toString(), injected) : body);
  } catch (error) {
    if (error.code !== 'ENOENT') log(`✗ ${request.method} ${request.url}：${error.stack}`);
    return response.headersSent ? response.end() : response.writeHead(404).end();
  }
});

// —— 开浏览器：窗口多大照 himind 的（MainWindow）；给浏览器的参数由 Linux上.sh 定（AGENT_BROWSER_ARGS）
const env = { ...process.env, AGENT_BROWSER_SESSION: `himind-e2e-${process.pid}` };
const browser = (...what) => promisify(execFile)('agent-browser', what, { env });
/** 叫浏览器关，不等它关完：开过网页原版的那几串，agent-browser 要半分钟才关得上（为什么没查到）。这台机器跑完就扔，留它自己慢慢关 */
function close() {
  spawn('agent-browser', ['close'], { env, detached: true, stdio: 'ignore' }).unref();
  process.exit(0);
}
process.on('SIGTERM', close);
process.on('SIGINT', close);
server.listen(0, '127.0.0.1', async () => {
  const { port } = server.address();
  log(`网页在 http://127.0.0.1:${port}/`);
  await browser('open', 'about:blank');
  await browser('set', 'viewport', '1280', '800');
  watch();
  serveChecks();
  await browser('open', `http://127.0.0.1:${port}/`);
});
