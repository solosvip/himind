# 全链路检查用的假模型：写 GitHub 项目的中文介绍（GitHub这条线第 08 张，假AI服务.py 用它）。照提示词要的样子答一份合格的，
# 只看这一问给的项目和分类；分类挑「开发与编程」。内容全是编的。
import json


def answer(question):
    """不是写介绍的问话回 None"""
    try:
        asked = json.loads(question)
        name = asked["repository"]["fullName"].split("/")[-1]
        places = asked["categories"]
    except (ValueError, TypeError, KeyError):
        return None
    place = next((one["id"] for one in places if one["path"] == "开发与编程"), None)
    return json.dumps({
        "oneLine": f"{name} 用一句命令开关桌上的台灯", "detailedSummary": "装好以后在终端里打一句命令，台灯就亮了。它还能把几盏灯编成一组，离开桌子时一起关掉。",
        "capabilities": ["一句命令开灯", "几盏灯编成一组"], "scenarios": ["半夜写代码，不想起身", "离开桌子时一起关掉"],
        "usage": {"forms": ["命令行"], "selfHost": False, "needsKey": True}, "aliases": ["台灯遥控器"],
        "usageTags": ["开发工具"], "techTags": ["Swift"], "categoryId": place,
    }, ensure_ascii=False)
