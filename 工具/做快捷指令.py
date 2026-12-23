#!/usr/bin/env python3
"""做「存到 himind」快捷指令（第 1 段第 25 张工单，施工地图「手机收集怎么拿到推文」）。

iPhone 上在 X 里点分享，再点「存到 himind」：快捷指令只把分享来的链接记进提醒事项里的「himind」列表
（后台照 app/Sources/Shared/PhoneAPI.swift 的 listName 建它、看它），iCloud 同步到 Mac，himind 收下就删；存好弹一句「已交给 himind」。
电脑关着也没关系，开机后 himind 收下。从前是往 iCloud 云盘里存小文件，iPhone 什么时候上传没个准，2026-12-14 换成现在这样。

快捷指令文件是苹果的属性列表格式（plist），这里照它的写法一步步拼出来，写成没签名的 .shortcut：
  python3 工具/做快捷指令.py <输出的 .shortcut>
没签名的快捷指令 iPhone、Mac 都不认，要用快捷指令自带的命令签名（会用到这台 Mac 登录的 Apple 账号）：
  shortcuts sign --mode anyone --input <没签名的> --output <签好的>
签好的在 Mac 上双击加进快捷指令 App，先真跑一遍再往下走（步骤对不代表跑得通，2026-12-14 存出来全是空文件）：
  printf 'https://example.com/' > 链接.txt; shortcuts run "存到 himind" --input-path 链接.txt
看提醒事项的「himind」列表里多出来的那条是不是那个网址，看完删掉。再在它的「共享 › 拷贝 iCloud 链接」拿到链接，填进 PhoneAPI.shortcutLink，设置里就出二维码。
小测试是 工具/做快捷指令的测试.py。要兼容 Python 3.9（CI 虚拟机里是 3.9）。
"""

import plistlib
import re
import sys
import uuid
from pathlib import Path

根 = Path(__file__).resolve().parent.parent
名字 = '存到 himind'
存好的话 = '已交给 himind：Mac 开着时几秒内收下，Mac 关着就等开机'
没链接的话 = '没有找到链接，未保存。请在一条推文或一篇文章上点分享，再选「存到 himind」'


def 列表名字():
    """后台看的那个列表叫什么（照 PhoneAPI.listName，两边总是同一个名字）"""
    源码 = (根 / 'app/Sources/Shared/PhoneAPI.swift').read_text(encoding='utf-8')
    m = re.search(r'listName = "([^"]+)"', 源码)
    if not m:
        raise SystemExit('PhoneAPI.swift 里找不到 listName')
    return m.group(1)


def _通知(话):
    return {'WFWorkflowActionIdentifier': 'is.workflow.actions.notification',
            'WFWorkflowActionParameters': {'WFNotificationActionBody': 话, 'WFNotificationActionSound': False}}


def _变量字(前, 变量, 后=''):
    """一段字中间夹着一个变量：变量占一个 U+FFFC 的位置。动作里的「字」参数只认这种写法，哪怕整格只有一个变量
    （写成「单个变量」那种，系统当成没填：2026-12-14 用户手机上存出来的文件是空的，文件名里也没有时间）"""
    return {'Value': {'string': 前 + '\ufffc' + 后, 'attachmentsByRange': {'{%d, 1}' % len(前): 变量}}, 'WFSerializationType': 'WFTextTokenString'}


def _单个变量(变量):
    """只能放一个变量、不能打字的参数（「如果」看什么）用的写法"""
    return {'Value': 变量, 'WFSerializationType': 'WFTextTokenAttachment'}


def _结果(编号, 输出名):
    """前面一步的结果"""
    return {'OutputUUID': 编号, 'Type': 'ActionOutput', 'OutputName': 输出名}


def 快捷指令():
    取链接, 写名字, 如果, 结束 = (str(uuid.UUID(int=n)).upper() for n in (1, 2, 4, 5))
    链接 = _结果(取链接, 'URLs')
    列表 = _单个变量(_结果(写名字, 'Text'))
    动作 = [
        # 1. 从分享来的东西里拿出链接（X 分享的是链接；分享一段带链接的字也认）
        {'WFWorkflowActionIdentifier': 'is.workflow.actions.detect.link',
         'WFWorkflowActionParameters': {'UUID': 取链接, 'WFInput': _变量字('', {'Type': 'ExtensionInput'})}},
        # 2. 拿到了链接才记（100 是「有任何值」）；没拿到就照实说，不记一条空的
        {'WFWorkflowActionIdentifier': 'is.workflow.actions.conditional',
         'WFWorkflowActionParameters': {'GroupingIdentifier': 如果, 'WFControlFlowMode': 0, 'WFCondition': 100,
                                        'WFInput': {'Type': 'Variable', 'Variable': _单个变量(链接)}}},
        # 3. 列表名单独写一步、当变量交给下一步，系统才照名字去找。直接把名字写进下一步（带上真编号也一样），
        #    它不认，悄悄记进用户默认的那个列表，也不报错（2026-12-14 在 Mac 上五种写法真跑试出来的）
        {'WFWorkflowActionIdentifier': 'is.workflow.actions.gettext',
         'WFWorkflowActionParameters': {'UUID': 写名字, 'WFTextActionText': 列表名字()}},
        # 4. 链接当标题，记进「himind」列表；不定时间，手机不会响
        {'WFWorkflowActionIdentifier': 'is.workflow.actions.addnewreminder',
         'WFWorkflowActionParameters': {'WFCalendarItemTitle': _变量字('', 链接), 'WFCalendarItemCalendar': 列表,
                                        'WFCalendarDescriptor': 列表, 'WFAlertEnabled': 'No Alert'}},
        # 5. 告诉用户交出去了。不写标题：系统自己会在上面写快捷指令的名字，再写就是两遍
        _通知(存好的话),
        {'WFWorkflowActionIdentifier': 'is.workflow.actions.conditional', 'WFWorkflowActionParameters': {'GroupingIdentifier': 如果, 'WFControlFlowMode': 1}},
        _通知(没链接的话),
        {'WFWorkflowActionIdentifier': 'is.workflow.actions.conditional',
         'WFWorkflowActionParameters': {'UUID': 结束, 'GroupingIdentifier': 如果, 'WFControlFlowMode': 2}},
    ]
    # 干活的每一步都要有固定的编号（「如果」只管分岔，用不着）：iPhone 点「始终允许」时照步骤的编号记。没写编号的那一步每跑一回换一个新的，
    # 点过的就不算数，回回都问（2026-12-14 用户手机上那时「存文件」那一步漏了，同一句话记了五条，编号各不一样）
    for 第几步, 一步 in enumerate(动作, 1):
        if not 一步['WFWorkflowActionIdentifier'].endswith('conditional'):
            编号 = str(uuid.uuid5(uuid.NAMESPACE_URL, 'himind/存到 himind/%d' % 第几步)).upper()
            一步['WFWorkflowActionParameters'].setdefault('UUID', 编号)
    return {
        'WFWorkflowName': 名字,
        'WFWorkflowClientVersion': '2607.0.2',
        'WFWorkflowMinimumClientVersion': 900,
        'WFWorkflowMinimumClientVersionString': '900',
        'WFWorkflowIcon': {'WFWorkflowIconStartColor': 4282601983, 'WFWorkflowIconGlyphNumber': 59511},
        # 只出现在分享菜单里，收链接和字
        'WFWorkflowTypes': ['ActionExtension'],
        'WFWorkflowInputContentItemClasses': ['WFURLContentItem', 'WFStringContentItem'],
        'WFWorkflowHasShortcutInputVariables': True,
        'WFWorkflowOutputContentItemClasses': [],
        'WFWorkflowImportQuestions': [],
        'WFQuickActionSurfaces': [],
        'WFWorkflowActions': 动作,
    }


def main(参数):
    if len(参数) != 1 or not 参数[0].endswith('.shortcut'):
        print('用法：python3 工具/做快捷指令.py <输出的 .shortcut>', file=sys.stderr)
        return 2
    Path(参数[0]).write_bytes(plistlib.dumps(快捷指令(), fmt=plistlib.FMT_BINARY))
    print('写好了（还没签名）：%s' % 参数[0])
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
