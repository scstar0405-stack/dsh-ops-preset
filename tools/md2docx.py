#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""把运维巡检报告（Markdown）转成 .docx 或 .html。

只读输入、只写输出，不修改源文件。两种用法：

    python md2docx.py --source host_info-TAG-2026-12-08.md --output reports/archive/TAG-2026-12-08.docx
    python md2docx.py --source host_info-TAG-2026-12-08.md --output <TEMP>/out.html --html

HTML 是给无头浏览器（--print-to-pdf）用的中间产物，样式内联、无外链资源。

支持的 Markdown 子集（够覆盖 ops-host-triage / ops-incident-report 的产出）：
    标题 #..######、段落、无序列表 -/*、有序列表 1.、表格、围栏代码块 ```、
    引用 >、水平线 ---、行内 **粗体** / `代码`。
"""

import argparse
import html
import os
import re
import sys

HEADING_RE = re.compile(r'^(#{1,6})\s+(.*)$')
UL_RE = re.compile(r'^\s*[-*+]\s+(.*)$')
OL_RE = re.compile(r'^\s*(\d+)[.)]\s+(.*)$')
TABLE_SEP_RE = re.compile(r'^\s*\|?[\s:\-|]+\|?\s*$')
FENCE_RE = re.compile(r'^\s*```')
INLINE_RE = re.compile(r'(\*\*[^*]+\*\*|`[^`]+`)')

HTML_HEAD = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<title>{title}</title>
<style>
  @page {{ size: A4; margin: 18mm 16mm; }}
  body {{ font-family: "Microsoft YaHei", "微软雅黑", sans-serif; font-size: 10.5pt;
          line-height: 1.55; color: #1a1a1a; }}
  h1 {{ font-size: 17pt; border-bottom: 1px solid #ccc; padding-bottom: 4pt; }}
  h2 {{ font-size: 14pt; margin-top: 14pt; }}
  h3 {{ font-size: 12pt; margin-top: 11pt; }}
  h4 {{ font-size: 11pt; margin-top: 9pt; }}
  table {{ border-collapse: collapse; width: 100%; margin: 6pt 0; font-size: 9.5pt; }}
  th, td {{ border: 1px solid #999; padding: 3pt 5pt; vertical-align: top; }}
  th {{ background: #efefef; font-weight: bold; }}
  pre {{ background: #f6f6f6; border: 1px solid #ddd; padding: 5pt 6pt;
         font-family: Consolas, "Courier New", monospace; font-size: 8.5pt;
         white-space: pre-wrap; word-break: break-all; }}
  code {{ font-family: Consolas, "Courier New", monospace; font-size: 9pt;
          background: #f2f2f2; padding: 0 2pt; }}
  blockquote {{ border-left: 3px solid #bbb; margin-left: 12pt; padding-left: 8pt;
                color: #444; font-style: italic; }}
  hr {{ border: none; border-top: 1px solid #ddd; margin: 8pt 0; }}
  ul, ol {{ margin: 4pt 0 4pt 18pt; padding: 0; }}
  p {{ margin: 4pt 0; }}
</style>
</head>
<body>
"""

HTML_TAIL = "</body>\n</html>\n"


# ---- 解析：Markdown -> 块列表 -------------------------------------------------
def parse_blocks(lines):
    """把行解析成块。块是 dict，kind ∈ heading/para/code/table/ul/ol/quote/hr。"""
    blocks = []
    index = 0
    total = len(lines)
    while index < total:
        line = lines[index]

        if FENCE_RE.match(line):
            index += 1
            block = []
            while index < total and not FENCE_RE.match(lines[index]):
                block.append(lines[index])
                index += 1
            index += 1
            blocks.append({'kind': 'code', 'text': '\n'.join(block)})
            continue

        heading = HEADING_RE.match(line)
        if heading:
            blocks.append({'kind': 'heading',
                           'level': min(len(heading.group(1)), 4),
                           'text': heading.group(2).strip()})
            index += 1
            continue

        if (line.strip() and line.lstrip().startswith('|')
                and index + 1 < total and TABLE_SEP_RE.match(lines[index + 1])):
            header = split_row(line)
            index += 2
            rows = []
            while index < total and lines[index].strip().startswith('|'):
                rows.append(split_row(lines[index]))
                index += 1
            blocks.append({'kind': 'table', 'header': header, 'rows': rows})
            continue

        unordered = UL_RE.match(line)
        if unordered:
            blocks.append({'kind': 'ul', 'text': unordered.group(1)})
            index += 1
            continue

        ordered = OL_RE.match(line)
        if ordered:
            blocks.append({'kind': 'ol', 'text': ordered.group(2)})
            index += 1
            continue

        if line.lstrip().startswith('>'):
            blocks.append({'kind': 'quote', 'text': line.lstrip()[1:].strip()})
            index += 1
            continue

        if re.match(r'^\s*(-{3,}|\*{3,})\s*$', line):
            blocks.append({'kind': 'hr'})
            index += 1
            continue

        if not line.strip():
            index += 1
            continue

        blocks.append({'kind': 'para', 'text': line.strip()})
        index += 1
    return blocks


def split_row(line):
    text = line.strip()
    if text.startswith('|'):
        text = text[1:]
    if text.endswith('|'):
        text = text[:-1]
    return [cell.strip() for cell in text.split('|')]


# ---- 渲染：docx --------------------------------------------------------------
def render_docx(blocks, output):
    from docx import Document
    from docx.enum.text import WD_BREAK
    from docx.shared import Pt, RGBColor

    document = Document()
    style = document.styles['Normal']
    style.font.name = '微软雅黑'
    style.font.size = Pt(10.5)

    def add_inline(paragraph, text):
        for token in INLINE_RE.split(text):
            if not token:
                continue
            if token.startswith('**') and token.endswith('**') and len(token) > 4:
                run = paragraph.add_run(token[2:-2])
                run.bold = True
            elif token.startswith('`') and token.endswith('`') and len(token) > 2:
                run = paragraph.add_run(token[1:-1])
                run.font.name = 'Consolas'
                run.font.size = Pt(9)
                run.font.color.rgb = RGBColor(0x33, 0x33, 0x33)
            else:
                paragraph.add_run(token)

    for block in blocks:
        kind = block['kind']
        if kind == 'code':
            paragraph = document.add_paragraph()
            paragraph.paragraph_format.space_before = Pt(4)
            paragraph.paragraph_format.space_after = Pt(4)
            run = paragraph.add_run(block['text'])
            run.font.name = 'Consolas'
            run.font.size = Pt(8.5)
        elif kind == 'heading':
            document.add_heading(block['text'], level=block['level'])
        elif kind == 'table':
            header = block['header']
            table = document.add_table(rows=1, cols=len(header))
            table.style = 'Table Grid'
            for cell, text in zip(table.rows[0].cells, header):
                cell.text = ''
                add_inline(cell.paragraphs[0], text)
                for run in cell.paragraphs[0].runs:
                    run.bold = True
            for row in block['rows']:
                cells = table.add_row().cells
                for cell, text in zip(cells, row + [''] * (len(header) - len(row))):
                    cell.text = ''
                    add_inline(cell.paragraphs[0], text)
            document.add_paragraph()
        elif kind == 'ul':
            add_inline(document.add_paragraph(style='List Bullet'), block['text'])
        elif kind == 'ol':
            add_inline(document.add_paragraph(style='List Number'), block['text'])
        elif kind == 'quote':
            quote = document.add_paragraph()
            quote.paragraph_format.left_indent = Pt(18)
            add_inline(quote, block['text'])
            for run in quote.runs:
                run.italic = True
        elif kind == 'hr':
            document.add_paragraph().add_run().add_break(WD_BREAK.LINE)
        else:
            add_inline(document.add_paragraph(), block['text'])

    parent = os.path.dirname(os.path.abspath(output))
    if parent and not os.path.isdir(parent):
        os.makedirs(parent, exist_ok=True)
    document.save(output)
    return output


# ---- 渲染：html --------------------------------------------------------------
def html_inline(text):
    """转义 HTML，再把 `code` / **bold** 换成标签。"""
    escaped = html.escape(text)
    escaped = re.sub(r'`([^`]+)`', r'<code>\1</code>', escaped)
    escaped = re.sub(r'\*\*([^*]+)\*\*', r'<b>\1</b>', escaped)
    return escaped


def render_html(blocks, output, title):
    parts = [HTML_HEAD.format(title=html.escape(title))]
    in_ul = False
    in_ol = False

    def close_lists():
        nonlocal in_ul, in_ol
        if in_ul:
            parts.append('</ul>')
            in_ul = False
        if in_ol:
            parts.append('</ol>')
            in_ol = False

    for block in blocks:
        kind = block['kind']
        if kind != 'ul' and in_ul:
            close_lists()
        if kind != 'ol' and in_ol:
            close_lists()

        if kind == 'code':
            parts.append('<pre>%s</pre>' % html.escape(block['text']))
        elif kind == 'heading':
            level = block['level']
            parts.append('<h%d>%s</h%d>' % (level, html_inline(block['text']), level))
        elif kind == 'table':
            header = block['header']
            parts.append('<table><thead><tr>')
            for cell in header:
                parts.append('<th>%s</th>' % html_inline(cell))
            parts.append('</tr></thead><tbody>')
            for row in block['rows']:
                parts.append('<tr>')
                padded = row + [''] * (len(header) - len(row))
                for cell in padded[:len(header)]:
                    parts.append('<td>%s</td>' % html_inline(cell))
                parts.append('</tr>')
            parts.append('</tbody></table>')
        elif kind == 'ul':
            if not in_ul:
                parts.append('<ul>')
                in_ul = True
            parts.append('<li>%s</li>' % html_inline(block['text']))
        elif kind == 'ol':
            if not in_ol:
                parts.append('<ol>')
                in_ol = True
            parts.append('<li>%s</li>' % html_inline(block['text']))
        elif kind == 'quote':
            parts.append('<blockquote>%s</blockquote>' % html_inline(block['text']))
        elif kind == 'hr':
            parts.append('<hr>')
        else:
            parts.append('<p>%s</p>' % html_inline(block['text']))

    close_lists()
    parts.append(HTML_TAIL)

    parent = os.path.dirname(os.path.abspath(output))
    if parent and not os.path.isdir(parent):
        os.makedirs(parent, exist_ok=True)
    with open(output, 'w', encoding='utf-8', newline='\n') as handle:
        handle.write(''.join(parts))
    return output


def main():
    parser = argparse.ArgumentParser(description='Markdown -> docx / html（只读源文件）')
    parser.add_argument('--source', required=True)
    parser.add_argument('--output', required=True)
    parser.add_argument('--html', action='store_true',
                        help='输出 HTML（给无头浏览器转 PDF 用），不是 docx')
    args = parser.parse_args()

    if not os.path.isfile(args.source):
        sys.stderr.write('source not found: %s\n' % args.source)
        return 2
    if os.path.abspath(args.source) == os.path.abspath(args.output):
        sys.stderr.write('refusing to overwrite the source markdown\n')
        return 3

    with open(args.source, 'r', encoding='utf-8') as handle:
        lines = handle.read().replace('\r\n', '\n').split('\n')
    blocks = parse_blocks(lines)

    if args.html:
        title = os.path.splitext(os.path.basename(args.source))[0]
        render_html(blocks, args.output, title)
        sys.stdout.write('html=%s\n' % os.path.abspath(args.output))
        return 0

    render_docx(blocks, args.output)
    sys.stdout.write('docx=%s\n' % os.path.abspath(args.output))
    return 0


if __name__ == '__main__':
    sys.exit(main())
