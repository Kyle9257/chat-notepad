from pathlib import Path
import argparse
from PIL import Image, ImageDraw, ImageFont, ImageOps

parser = argparse.ArgumentParser()
parser.add_argument("--theme", choices=("green", "yellow", "red"), default="green")
THEME = parser.parse_args().theme
PALETTES = {
    "yellow": {
        "#141a17": "#191a17", "#222c26": "#2a2b25", "#47584b": "#585b47",
        "#2a352d": "#33352b", "#344339": "#444638", "#34453a": "#444837",
        "#465a4b": "#5c6248", "#526657": "#6c7453", "#3d5042": "#50553e",
        "#1d2821": "#24271e", "#45594a": "#596046", "#526757": "#6b7352",
        "#39b956": "#c7aa37", "#d5f3dc": "#f5edc8", "#e0e9e2": "#e8e9df",
        "#99aba0": "#aaaf9c", "#b6c1bb": "#c0c3b5",
        "#46c65f": "#e6c653", "#41bd57": "#d9b943", "#44bd59": "#debf4c",
        "#3a4a3f": "#4b4f3c", "#2b3e30": "#41412b", "#40bf59": "#debf4c",
        "#27452e": "#494623", "#4bc864": "#ebcd60", "#48c661": "#e6c653",
        "#48ca62": "#ebcd60", "#75847b": "#838876", "#7d8d83": "#8c927e",
        "#17211b": "#202319", "#3dbb55": "#d9b943", "#1b251e": "#23261c",
        "#415547": "#565e43", "#2d3c31": "#3d412d", "#54c66a": "#e5c958",
        "#2c3b30": "#3b402c", "#54c76a": "#e5c958",
        "#121d16": "#1b1e15", "#344b3b": "#4b5238",
    },
    "red": {
        "#141a17": "#1c1818", "#222c26": "#2c2626", "#47584b": "#5c4848",
        "#2a352d": "#362d2c", "#344339": "#473a38", "#34453a": "#493b38",
        "#465a4b": "#624c46", "#526657": "#775a52", "#3d5042": "#55413b",
        "#1d2821": "#29201f", "#45594a": "#604a45", "#526757": "#765a51",
        "#39b956": "#c76653", "#d5f3dc": "#f6ded6", "#e0e9e2": "#eae3df",
        "#99aba0": "#b2a19b", "#b6c1bb": "#c8bab4",
        "#46c65f": "#f0846b", "#41bd57": "#de7159", "#44bd59": "#ed8067",
        "#3a4a3f": "#503e3b", "#2b3e30": "#462e2a", "#40bf59": "#ed8067",
        "#27452e": "#532e26", "#4bc864": "#f69379", "#48c661": "#f0846b",
        "#48ca62": "#f69379", "#75847b": "#8b7d78", "#7d8d83": "#968680",
        "#17211b": "#241b19", "#3dbb55": "#de7159", "#1b251e": "#281e1c",
        "#415547": "#604740", "#2d3c31": "#422f2a", "#54c66a": "#f18e75",
        "#2c3b30": "#402e29", "#54c76a": "#f18e75",
        "#121d16": "#211716", "#344b3b": "#543b36",
    },
}


def tone(color):
    return PALETTES.get(THEME, {}).get(color, color)


S = 3
CONTENT_OFFSET = 0
im = Image.new("RGB", (360*S, 552*S), tone("#141a17"))
d = ImageDraw.Draw(im)
FONT = "C:/Windows/Fonts/msyh.ttc"
BOLD = "C:/Windows/Fonts/msyhbd.ttc"


def box(bounds, fill, radius=0, outline=None):
    xy = tuple(round((v + (CONTENT_OFFSET if i % 2 else 0))*S)
               for i, v in enumerate(bounds))
    d.rounded_rectangle(xy, round(radius*S), tone(fill), tone(outline), S)


def line(points, fill, width=1):
    d.line([(round(x*S), round((y+CONTENT_OFFSET)*S)) for x, y in points],
           fill=tone(fill), width=round(width*S))


def text(x, y, value, size=16, color="#b6c1bb", bold=False):
    font = ImageFont.truetype(BOLD if bold else FONT, round(size*S))
    d.text((round(x*S), round((y+CONTENT_OFFSET)*S)), value, font=font,
           fill=tone(color), anchor="lt")
    return d.textlength(value, font=font)/S


def circle(x, y, radius, fill, outline=None):
    y += CONTENT_OFFSET
    bounds = tuple(round(v*S) for v in
                   (x-radius, y-radius, x+radius, y+radius))
    d.ellipse(bounds, tone(fill), tone(outline), S)


def curve(points, control, end):
    start = points[-1]
    for step in range(1, 25):
        t = step / 24
        points.append(tuple((1-t)**2*a + 2*(1-t)*t*b + t*t*c
                            for a, b, c in zip(start, control, end)))


# Frame and traffic-light structure share material and edge treatment.
box((4, 5, 355, 546), "#222c26", 14, "#47584b")
box((7, 8, 352, 120), "#2a352d", 11)
box((7, 110, 352, 122), "#2a352d")
line([(18, 122), (342, 122)], "#344339")
line([(18, 52), (342, 52)], "#344339")
# Mirror the complete assembly without mirroring text or other controls.
assembly = Image.new("RGBA", im.size)
d = ImageDraw.Draw(assembly)
# A single contour removes overlapping end caps at both structural joints.
rail = [(201, 17), (339, 17)]
curve(rail, (351, 17), (351, 29))
rail.append((351, 534))
curve(rail, (351, 537), (348, 537))
rail.append((326, 537))
curve(rail, (323, 537), (323, 534))
curve(rail, (323, 531), (326, 531))
rail.append((337, 531))
curve(rail, (344, 531), (344, 524))
rail.append((344, 30))
curve(rail, (344, 23), (337, 23))
rail.append((201, 23))
curve(rail, (198, 23), (198, 20))
curve(rail, (198, 17), (201, 17))
rail = [(x, y+44 if y < 100 else y) for x, y in rail]
d.polygon([(round(x*S), round(y*S)) for x, y in rail], tone("#34453a"))
line(rail, "#465a4b")
highlight = [(201, 19), (338, 19)]
curve(highlight, (347, 19), (347, 30))
highlight.append((347, 524))
curve(highlight, (347, 534), (337, 534))
highlight.append((326, 534))
highlight = [(x, y+44 if y < 100 else y) for x, y in highlight]
line(highlight, "#526657", 0.7)
CONTENT_OFFSET = 44
for x in (219, 256, 293):
    box((x-2, 22, x+2, 32), "#3d5042", 1)
box((200, 31, 318, 68), "#1d2821", 8, "#45594a")
line([(208, 33), (310, 33)], "#526757")
for x, state, dark, edge, active, active_edge, core in (
    (219, "red", "#53352f", "#755047", "#d75842", "#f78f70", "#ffc0a0"),
    (256, "yellow", "#50482c", "#72653d", "#c7a231", "#edcd68", "#fff0a5"),
    (293, "green", "#2d4934", "#4b6b50", "#35994b", "#71c17d", "#9df1a0"),
):
    circle(x, 49, 13, "#121d16", "#344b3b")
    circle(x, 49, 10, active if THEME == state else dark,
           active_edge if THEME == state else edge)
    if THEME == state:
        circle(x, 49, 5.5, core)

assembly = ImageOps.mirror(assembly)
im.paste(assembly, (0, 0), assembly)
d = ImageDraw.Draw(im)
CONTENT_OFFSET = 0

# App identity and standard window controls occupy their own title bar.
box((20, 19, 41, 40), "#39b956", 5)
box((26, 23, 35, 36), None, 1, "#d5f3dc")
line([(28, 27), (33, 27)], "#d5f3dc")
line([(28, 31), (33, 31)], "#d5f3dc")
text(50, 22, "Notepad", 18, "#e0e9e2", True)
text(139, 28, "v1.9.0", 11, "#99aba0")
line([(248, 31), (258, 31)], "#b6c1bb", 1.3)
box((281, 24, 291, 34), None, 0, "#b6c1bb")
line([(319, 25), (328, 34)], "#b6c1bb", 1.3)
line([(328, 25), (319, 34)], "#b6c1bb", 1.3)

text(178, 82, "交通灯界面优化", 16, "#e0e9e2", True)
text(178, 104, "1/8", 11, "#99aba0")

CONTENT_OFFSET = 40
text(24, 98, "规划 / 待办", 16, "#46c65f")
text(146, 98, "快捷命令", 16)
box((24, 121, 115, 123), "#41bd57", 1)
text(24, 133, "目标：三级红绿灯换肤", 16, "#44bd59")
line([(16, 162), (335, 162)], "#3a4a3f")

box((24, 174, 333, 217), "#2b3e30", 3)
box((24, 174, 28, 217), "#40bf59", 1)
circle(38, 195, 6, "#27452e", "#4bc864")
circle(38, 195, 3, "#48c661")
text(56, 186, "theme 三级色板", 17, "#48ca62")
line([(32, 242), (36, 246), (43, 235)], "#44b987", 1.6)
length = text(56, 235, "storage 错位 1-3", 17, "#75847b")
line([(56, 245), (56+length, 245)], "#75847b")
circle(38, 290, 3, None, "#7d8d83")
text(56, 280, "np 前缀映射", 17)
circle(38, 335, 3, None, "#7d8d83")
text(56, 325, "!! tasklist 整窗换肤", 17, "#e6bd42", True)

box((24, 376, 320, 382), "#17211b", 3)
box((24, 376, 131, 382), "#3dbb55", 3)
box((24, 400, 265, 442), "#1b251e", 5, "#415547")
box((274, 400, 320, 442), "#2d3c31", 5)
line([(291, 421), (303, 421)], "#54c66a", 1.5)
line([(297, 415), (297, 427)], "#54c66a", 1.5)
for x1, x2, label in (
    (24, 113, "复制全部"),
    (120, 231, "清空已完成"),
    (238, 320, "重置"),
):
    box((x1, 456, x2, 488), "#2c3b30", 5)
    font = ImageFont.truetype(FONT, 15*S)
    width = d.textlength(label, font=font)/S
    text((x1+x2-width)/2, 465, label, 15, "#54c76a")

output = Path(__file__).resolve().parents[2] / (
    "output/imagegen/traffic-light-integrated-v7.png" if THEME == "green"
    else f"output/imagegen/traffic-light-{THEME}-v8.png")
im.save(output)
print(output)
