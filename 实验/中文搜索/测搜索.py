"""施工地图「推特这条线」第 4 张票：中文关键词搜索怎么做。

用编的中英文混排推文（不碰任何真数据）比三种做法，都用 SQLite 自带的全文索引（FTS5）：
  三字：trigram 切法，按子串找，三个字以上走索引；一两个字的词索引用不上，退回逐条比对（LIKE）。
  单字：存进索引前在每个汉字两边加空格，一个汉字算一个词；搜「模型」就是找「模」「型」挨着出现，英文按词、带前缀；
        再逐条核对原文里真有这个词（去掉跨标点连上、# @ 被忽略这类多搜）。
  两套：两种索引都建；三个字以上走三字，一两个字走单字加核对。
  分流：用「两套」的库；三个字以上走三字；一两个字的英文逐条比对；一两个字的汉字先看索引里记的它出现在多少条里：
        少见的走单字加核对，常见的从新往旧逐条比对（常见的词比不了多少条就凑够一屏）。
标准答案是「原文里包含这个词」（英文不分大小写），几个词之间是「都要有」。
看搜得全不全、有没有多搜、多快、索引多大。

  python3 实验/中文搜索/测搜索.py            10 万条
  python3 实验/中文搜索/测搜索.py 500000     50 万条
数据库放在 实验/中文搜索/数据/（不进仓库）。
"""

import random
import re
import sqlite3
import statistics
import sys
import time
from pathlib import Path

条数 = int(sys.argv[1]) if len(sys.argv) > 1 else 100_000
目录 = Path(__file__).resolve().parent / '数据'
目录.mkdir(exist_ok=True)

中文词 = ('大模型 模型 提示词 提示词工程 智能体 向量 检索 知识库 推理 训练 微调 开源 代码 编程 前端 后端 数据库 服务器 '
       '产品 设计 体验 用户 增长 创业 投资 融资 公司 团队 招聘 远程 效率 工具 插件 浏览器 手机 电脑 苹果 安卓 '
       '读书 写作 笔记 学习 方法 习惯 时间 健康 睡眠 跑步 咖啡 旅行 城市 北京 上海 深圳 杭州 东京 猫 狗 '
       '的 了 是 在 有 的 了 是 今天 昨天 明天 周末 早上 晚上 发现 觉得 其实 真的 非常 特别 一直 已经 还是 可以 应该 '
       '需要 如果 因为 所以 但是 我们 你们 他们 这个 那个 什么 怎么 为什么 问题 答案 经验 教训 分享 推荐 收藏 转发 '
       '评论 视频 图片 文章 算法 论文 实验 结果 指标 评测 排行榜 显卡 芯片 内存 速度 成本 价格 免费 付费 订阅 会员 '
       '上线 发布 更新 版本').split()
英文词 = ('AI LLM GPT ChatGPT GPT-4o Claude Gemini prompt prompts prompting agent agents RAG embedding vector '
       'model models open source code coding Python Swift JavaScript React iOS macOS Apple Google OpenAI '
       "OpenAI's Anthropic startup product design growth the and of to in is for with this that it on you").split()
账号 = '@karpathy @sama @elonmusk @ming_notes @amu_tools @AnthropicAI @OpenAI @swyx @levelsio @naval'.split()
话题 = '#AI #大模型 #独立开发 #读书 #Claude #提示词 #创业'.split()
标点 = list('，。！？、：；')
少见字 = '鲸鹦鹉翡翠瑰珀琥麒麟魑魅饕餮磬箫琵琶鼋鼍蝾螈貘獭鸮鹳鹭鸢鹞隼鲲鳐鲟鳗蜥蜴蚺蝮'
少见词 = [a + b for a in 少见字 for b in 少见字 if a != b]   # 两字，每个在 10 万条里约出现 20 次
少见长词 = [w + '研究' for w in 少见词[:200]]                   # 四字

查询们 = ['鲸', '鲸鹦', '鹦鲸', '鲸鹦研究', '猫', '的', '模型', '代码', '大模型', '提示词工程', '向量检索',
        'prompt', 'prom', 'gpt', 'AI', 'Claude', '@karpathy', 'karpathy', '#大模型',
        'Claude 代码', '苹果 Swift', '睡眠 跑步 咖啡', '鲸鹦 模型']
起点 = 1_700_000_000
一年前 = 起点 + 2 * 365 * 86400


def 造一条(随机):
    片段 = []
    目标 = 随机.randint(1000, 3000) if 随机.random() < 0.05 else 随机.randint(20, 160)   # 5% 是长文
    字数 = 0
    while 字数 < 目标:
        r = 随机.random()
        if r < 0.62:
            词 = 随机.choice(中文词)
        elif r < 0.85:
            词 = ' ' + 随机.choice(英文词) + ' '
        elif r < 0.88:
            词 = ' ' + 随机.choice(账号) + ' '
        elif r < 0.90:
            词 = ' ' + 随机.choice(话题) + ' '
        else:
            词 = 随机.choice(标点)
        片段.append(词)
        字数 += len(词)
    if 随机.random() < 0.3:
        片段.insert(随机.randrange(len(片段) + 1), 随机.choice(少见词))
    if 随机.random() < 0.02:
        片段.insert(随机.randrange(len(片段) + 1), 随机.choice(少见长词))
    return ''.join(片段).strip()


汉字 = re.compile(r'([぀-ヿ㐀-鿿豈-﫿])')


def 拆成单字(text):
    """每个汉字两边加空格，让 unicode61 把一个汉字当一个词。"""
    return 汉字.sub(r' \1 ', text)


def 转义LIKE(词):
    return '%' + 词.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_') + '%'


def 三字条件(词):
    if len(词) >= 3:
        return 'd.id IN (SELECT rowid FROM fts_tri WHERE fts_tri MATCH ?)', '"%s"' % 词.replace('"', '""')
    return "d.text LIKE ? ESCAPE '\\'", 转义LIKE(词)


def 单字条件(词):
    """汉字拆成挨着的单字短语，英文词尾带前缀；索引只负责缩小范围，再用 instr 核对原文里真有这个词。"""
    字们 = 拆成单字(词).split()
    短语 = '"%s"' % ' '.join(字们).replace('"', '""') + (' *' if re.search(r'[A-Za-z0-9]$', 词) else '')
    if not re.search(r'[A-Za-z0-9぀-ヿ㐀-鿿豈-﫿]', 词):
        return "d.text LIKE ? ESCAPE '\\'", 转义LIKE(词)
    return ('d.id IN (SELECT rowid FROM fts_uni WHERE fts_uni MATCH ?) AND instr(lower(d.text), ?) > 0',
            (短语, 词.lower()))


def 两套条件(词):
    return 三字条件(词) if len(词) >= 3 else 单字条件(词)


def 分流条件工厂(库, 总数, 门槛=0.02):
    """一两个字的汉字词：取它里面最少见那个字出现在多少条里（索引自带的计数），低于总数的 2% 走单字索引，否则逐条比对。"""
    库.execute("CREATE VIRTUAL TABLE IF NOT EXISTS uni_vocab USING fts5vocab(fts_uni, 'row')")

    def 条件(词):
        if len(词) >= 3:
            return 三字条件(词)
        字们 = 汉字.findall(词)
        if not 字们 or len(字们) != len(词):
            return "d.text LIKE ? ESCAPE '\\'", 转义LIKE(词)
        条数们 = [(库.execute('SELECT doc FROM uni_vocab WHERE term = ?', (字,)).fetchone() or (0,))[0] for 字 in 字们]
        return 单字条件(词) if min(条数们) < 总数 * 门槛 else ("d.text LIKE ? ESCAPE '\\'", 转义LIKE(词))
    return 条件


做法们 = {'三字': (('tri',), 三字条件), '单字': (('uni',), 单字条件), '两套': (('tri', 'uni'), 两套条件)}


def 建库(名, 索引们, 推文们):
    路径 = 目录 / ('%s-%d.db' % (名, 条数))
    if 路径.exists():
        路径.unlink()
    库 = sqlite3.connect(路径)
    库.executescript('''
        CREATE TABLE docs(id INTEGER PRIMARY KEY, source TEXT, saved_at INTEGER, status TEXT, text TEXT);
        CREATE INDEX docs_time ON docs(saved_at);
        CREATE INDEX docs_filter ON docs(source, status, saved_at);
    ''')
    if 'tri' in 索引们:
        库.execute("CREATE VIRTUAL TABLE fts_tri USING fts5(text, content='docs', content_rowid='id', tokenize='trigram case_sensitive 0')")
    if 'uni' in 索引们:
        库.execute("CREATE VIRTUAL TABLE fts_uni USING fts5(body, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2')")
    开始 = time.perf_counter()
    with 库:
        库.executemany('INSERT INTO docs VALUES (?,?,?,?,?)', 推文们)
        if 'tri' in 索引们:
            库.execute('INSERT INTO fts_tri(rowid, text) SELECT id, text FROM docs')
            库.execute("INSERT INTO fts_tri(fts_tri) VALUES ('optimize')")
        if 'uni' in 索引们:
            库.executemany('INSERT INTO fts_uni(rowid, body) VALUES (?, ?)', ((t[0], 拆成单字(t[4])) for t in 推文们))
            库.execute("INSERT INTO fts_uni(fts_uni) VALUES ('optimize')")
    耗时 = time.perf_counter() - 开始
    库.execute('VACUUM')
    return 库, 路径.stat().st_size, 耗时


def 拼(拼条件, 词们):
    sql, 参数 = [], []
    for 词 in 词们:
        s, p = 拼条件(词)
        sql.append(s)
        参数.extend(p if isinstance(p, tuple) else (p,))
    return ' AND '.join(sql), 参数


def 计时(库, q, 参数):
    用时 = []
    for _ in range(5):
        开始 = time.perf_counter()
        结果 = 库.execute(q, 参数).fetchall()
        用时.append((time.perf_counter() - 开始) * 1000)
    return statistics.median(用时), 结果


def 测一种(库, 拼条件, 小写):
    print('%-14s %7s %7s %6s %6s %9s %9s %9s' % ('查询', '应有', '搜到', '漏', '多', '最新50条', '带筛选', '全部命中'))
    for 查询 in 查询们:
        词们 = 查询.split()
        应有 = {i for i, t in 小写.items() if all(w.lower() in t for w in 词们)}
        where, 参数 = 拼(拼条件, 词们)
        数, 结果 = 计时(库, 'SELECT d.id FROM docs d WHERE ' + where, 参数)
        搜到 = {r[0] for r in 结果}
        新, _ = 计时(库, 'SELECT d.id FROM docs d WHERE %s ORDER BY d.saved_at DESC LIMIT 50' % where, 参数)
        筛, _ = 计时(库, "SELECT d.id FROM docs d WHERE d.source='x' AND d.status='未读' AND d.saved_at >= ? AND %s "
                       'ORDER BY d.saved_at DESC LIMIT 50' % where, [一年前] + 参数)
        print('%-14s %7d %7d %6d %6d %7.1fms %7.1fms %7.1fms' % (
            查询, len(应有), len(搜到), len(应有 - 搜到), len(搜到 - 应有), 新, 筛, 数))


def main():
    随机 = random.Random(20261024)
    来源们 = ['x'] * 8 + ['公众号', '小红书']
    推文们 = [(i, 随机.choice(来源们), 起点 + 随机.randint(0, 3 * 365 * 86400),
             随机.choice(['未读', '未读', '已读', '标星', '不要了']), 造一条(随机)) for i in range(1, 条数 + 1)]
    小写 = {t[0]: t[4].lower() for t in 推文们}
    print('造了 %d 条，平均 %d 字' % (条数, statistics.mean(len(t[4]) for t in 推文们)))

    _, 基础大小, _ = 建库('基础', (), 推文们)
    print('只有正文的库：%.0f MB' % (基础大小 / 1e6))
    for 名, (索引们, 拼条件) in 做法们.items():
        库, 大小, 耗时 = 建库(名, 索引们, 推文们)
        print('\n== %s：索引约 %.0f MB，建索引 %.1f 秒' % (名, (大小 - 基础大小) / 1e6, 耗时))
        测一种(库, 拼条件, 小写)
        if 名 == '两套':
            print('\n== 分流（用两套的库）')
            测一种(库, 分流条件工厂(库, 条数), 小写)
        库.close()


if __name__ == '__main__':
    main()
