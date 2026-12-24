// Linux 上接系统自带的 libxml2（后台自己取来的网页理成 XHTML 用，Collect/HTMLTidy.swift）；Mac 上 import libxml2 是系统的，用不到这里
#include <libxml/HTMLparser.h>
#include <libxml/parser.h>
#include <libxml/tree.h>
#include <libxml/xmlsave.h>
