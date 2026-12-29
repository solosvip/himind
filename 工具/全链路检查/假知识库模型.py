# 全链路检查用的假模型，知识库那四种长问话（知识库第 08 张，假AI服务.py 用它）：拆（知识点、选题两个方向）、归到哪、查证、写正文，照说明书要的格式答。
# 只看这一问的材料，不记前面问过什么：重来几回、后台重开，该怎么答还怎么答。收藏里哪句话归到哪，写在 SAYS 里（全是编的）。
# 后台检查里也有一份一样的（app/Tests/AgentTests/Support/SettleModel.swift），那份还管出错、停下；这里只要顺着走完。
import re

TOPIC, TRUNK, IDEA = "手冲发酸怎么调", "咖啡", "手冲发酸，先调水温还是先调研磨？"
SAYS = {"水温先提到 93 度": "水温", "豆子再磨细一格": "研磨"}
# 「要点」里一格写什么：大字、说明，照哪一句
POINTS = {"水温先提到 93 度": ("93 度", "水温先到这儿"), "豆子再磨细一格": ("细一格", "豆子磨多细")}


def answer(question):
    """这一问该怎么答；不是知识库的问话回 None"""
    if "<收藏>" in question:
        return split(question)
    if "<材料>" not in question:
        return None
    material = question.split("<材料>\n", 1)[1].split("\n</材料>", 1)[0].split("\n")
    for opening, reply in (("你在照看一棵知识树。", place), ("你在给一棵知识树查证。", verify), ("你在给用户的知识树写一页。", write)):
        if question.startswith(opening):
            return reply(material)
    return None


def split(question):
    kept = question.split("<收藏>", 1)[1]
    said = [text for text in SAYS if text in kept]
    if not said:
        return "没有：没讲怎么做"
    if "\n拆解方向：选题\n" in question:
        return f"# {IDEA}\n## 摘要\n一杯一杯试过来，看哪一步最管用\n## 时效\n要赶在 2025 年 11 月 11 日以前\n## 灵感来源\n原话：{said[0]}"
    claims = "\n".join(f"{n}. {text}\n类别：做法\n出自：作者说\n原话：{text}" for n, text in enumerate(said, 1))
    return f"# 手冲发酸：{said[0]}\n## 摘要\n手冲咖啡发酸时怎么调\n## 说法\n{claims}"


def place(material):
    """树上有这个主题就放进去，有主干就新建一个，主干都没有就待归类、提一根主干"""
    trunks = material[:material.index("# 主题")]
    topic = next((line for line in material if re.match(rf"T\d+ {TOPIC}（", line)), None)
    trunk = next((line[0] for line in trunks if line[2:].split("：")[0] == TRUNK), None)
    lines, tail = [], ""
    said = [line for line in material[material.index("# 拆出来的说法") + 1:] if line]
    for n, line in enumerate(said, 1):
        text = line.split(" ", 1)[1].split("［")[0]
        facet = SAYS[text]
        if topic:
            known = facet in topic.split("方面：")[-1].split("、")
            spot = f"放进 {topic.split(' ')[0]} › " + ("" if known else "新方面：") + facet
        elif trunk:
            spot, tail = f"新建 N1 › {facet}", f"N1\n名字：{TOPIC}\n挂在：{trunk}"
        else:
            spot, tail = "待归类 P1", f"P1\n先叫：{TOPIC}\n还差：再来一条讲它的\n添主干：{TRUNK}｜收：怎么冲、怎么选豆子｜不收：咖啡馆"
        lines += [f"{n}. {text[:9]}", "归到：" + spot, "为什么：讲的是同一件事"]
    return "\n".join(lines + ["", tail])


def verify(material):
    """接口模型上不了网，每一句都是「没查」"""
    return "\n".join(f"{line.split(' ')[0]}\n记号：没查\n为什么：没有上网的工具" for line in material if re.match(r"S\d+ ", line))


def write(material):
    """要写的那几面，把说法一句句接起来，句末引着它；讲到两句了，就写「要点」"""
    bodies, first = [], ""
    for at, head in enumerate(material):
        if not (head.startswith("# F") and head.endswith("［要写］")):
            continue
        said, who = [], []
        for line in material[at + 1:]:
            if line.startswith("# "):
                break
            if re.match(r"S\d+ ", line):
                said.append((line.split(" ")[0], line.split(" ", 1)[1].split("［")[0]))
            elif said and line.startswith("　") and len(who) < len(said):
                who.append(re.split("[，（：]", line[1:])[0])
        first = first or said[0][1]
        bodies.append(f"{head[2:].split(' ')[0]}\n**{said[0][1]}。** " + "".join(f"{name}说，{text}[^{mark}]。" for (mark, text), name in zip(said, who)))
    points = []
    for said, (big, about) in POINTS.items():
        mark = re.search(rf"^(S\d+) {said}|{said}[^\n\[]*\[\^(S\d+)\]", "\n".join(material), re.M)
        if mark:
            points.append(f"- **{big}**｜{about}[^{mark[1] or mark[2]}]")
    if len(points) > 1 and any(line.startswith("# K0 ") for line in material):
        bodies.append("\n".join(["K0", *points]))
    return "\n\n".join([f"一句话：{first or '不变'}", *bodies, "还缺：无"])
