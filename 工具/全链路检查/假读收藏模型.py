# 全链路检查用的假模型，自己读收藏的那几问（知识库第 17 张，假AI服务.py 用它）：读一条、再看一眼、旧的变了跟着改、写一页最上面那几样，照说明书要的格式答。
# 只看这一问的材料，不记前面问过什么：重来几回，该怎么答还怎么答。收藏里哪句话写成哪一行、动哪条旧的，写在 SAYS、CHANGED 里（全是编的）；认不得的收藏，交空的。
# 后台检查里也有一份一样的（app/Tests/AgentTests/Support/StudyModel.swift），那份还管出错、停下；这里只要顺着走完。
import json
import re

PAGE, TRUNK = "手冲粉水比", "咖啡"
# 收藏里的原话：放在哪一节、小名字、短句
SAYS = {
    "手冲粉水比先用 1 比 15": ("比例", "粉水比", "先用 1 比 15"),
    "一个人喝，15 克粉就够": ("用量", "一个人", "15 克粉就够"),
    "先称水再称粉，误差小": ("用量", "先后", "先称水再称粉"),
    "浅烘的豆子要多加 10 克水": ("用量", "浅烘", "多加 10 克水"),
}
# 旧的哪一句，被收藏里的哪句原话改成了什么
CHANGED = {"手冲粉水比先用 1 比 15": ("粉水比改用 1 比 16", "手冲粉水比用 1 比 16，1 比 15 太浓", "用 1 比 16")}
KEYS = ("东西", "补别名", "合并", "说法", "动旧的", "页头")


def answer(question):
    """这一问该怎么答；不是读收藏的问话回 None"""
    if "<材料>\n" not in question:
        return None
    material = question.rsplit("<材料>\n", 1)[1].split("\n</材料>", 1)[0]
    for opening, reply in (("你在替一个人整理他存下来的东西。", read), ("一份新存的刚整理完。", none), ("库里有几条说法刚刚变了。", none),
                           ("你在给用户的知识库写一页最上面的几样。", top)):
        if question.startswith(opening):
            return reply(material)
    return None


def handed(**kept):
    return json.dumps({key: kept.get(key, []) for key in KEYS}, ensure_ascii=False)


def none(material):
    """再看一眼、跟着改：没有要动的"""
    return handed()


def read(material):
    past, fresh = material.split("\n# 新存的", 1)
    page = re.search(rf"^## {PAGE} \[(t\d+)\]", past, re.M)
    at, claims, turned = page[1] if page else "新1", [], []
    for text, (section, label, short) in SAYS.items():
        if text in fresh:
            spot = {"页": at, "节": section, "小名字": label, "短句": short, "时间线": ""}
            claims.append({"id": f"a{len(claims) + 1}", "内容": text, "谁说的": "", "看法": False, "原话": text, "整份": False, "放在": [spot]})
    for old, (quote, text, short) in CHANGED.items():
        row = re.search(rf"^(c\d+) .*{old}", past, re.M)
        if row and quote in fresh:
            section, label, _ = SAYS[old]
            turned.append({"id": row[1], "怎样": "改成", "内容": text, "从": "", "凭": "", "谁说的": "", "原话": quote, "为什么": "新的这条说 1 比 15 太浓",
                           "放在": [{"页": at, "节": section, "小名字": label, "短句": short, "时间线": f"粉水比改成{short[2:]}"}]})
    things = [{"id": at, "名": PAGE, "别名": [], "是什么": "手冲咖啡时粉和水各放多少", "归在哪下面": TRUNK, "可能就是": "", "凭什么": ""}]
    return handed(东西=things if claims and not page else [], 说法=claims, 动旧的=turned)


def top(material):
    """「结论」照头一行写一条，每节一句写它叫什么"""
    first = re.search(r"^(S\d+)［", material, re.M)
    parts = [f"J0\n| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 平常冲 | 照粉水比称[^{first[1]}] | 要备一台秤 |"] if "\n# J0 结论［" in material else []
    return "\n\n".join(parts + ["\n".join(f"{code}：讲的是{name}" for code, name in re.findall(r"^# (F\d+) ([^［\n]+)", material, re.M))])
