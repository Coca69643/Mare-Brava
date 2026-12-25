"""Junta o código do jogo em um HTML só: versão web e versão do app Android."""
import base64
import pathlib

game = pathlib.Path(__file__).resolve().parent
src = game / 'src'
head = (src / 'head.html').read_text(encoding='utf-8')
body = (src / 'body.html').read_text(encoding='utf-8')
js = ''.join(p.read_text(encoding='utf-8') for p in sorted((src / 'js').glob('*.js')))


def page(head_html):
    return ('<!DOCTYPE html>\n<html lang="pt-BR">\n<head>\n<meta charset="utf-8">\n'
            '<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">\n'
            + head_html + '</head>\n<body>\n' + body
            + "<script>\n(() => {\n'use strict';\n" + js + "\n})();\n</script>\n</body>\n</html>\n")


def offline_fonts():
    """O app não usa internet: as fontes baixadas entram dentro do próprio arquivo."""
    faces = [('Alfa Slab One', 400, 'alfaslabone.ttf'),
             ('Barlow Semi Condensed', 500, 'barlow-Medium.ttf'),
             ('Barlow Semi Condensed', 600, 'barlow-SemiBold.ttf'),
             ('Barlow Semi Condensed', 700, 'barlow-Bold.ttf')]
    css = ''
    for family, weight, name in faces:
        path = game / 'fonts' / name
        if path.is_file() and path.stat().st_size > 1000:
            data = base64.b64encode(path.read_bytes()).decode()
            css += ("@font-face{font-family:'%s';font-weight:%d;"
                    "src:url(data:font/ttf;base64,%s) format('truetype')}\n" % (family, weight, data))
    return '<style>\n' + css + '</style>\n' if css else ''


app_head = ''.join(line for line in head.splitlines(True) if 'fonts.googleapis.com' not in line)
outputs = {
    game / 'dist' / 'index.html': page(head),
    game.parent / 'android' / 'app' / 'src' / 'main' / 'assets' / 'index.html': page(offline_fonts() + app_head),
}
for path, html in outputs.items():
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(html, encoding='utf-8')
    print(path.relative_to(game.parent), len(html), 'caracteres')
