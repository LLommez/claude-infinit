#!/usr/bin/env python3
"""Gera assets/icon.icns: o icone do Claude em preto e branco.

Ferramenta de manutencao do repositorio -- quem apenas instala o Claude
Infinit NAO precisa rodar isto, o .icns ja vem pronto em assets/.

uso:  python3 tools/make-icon.py [destino.icns]
requer: Pillow  (pip install Pillow)
"""
import colorsys
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageFilter

SRC_ICNS = "/Applications/Claude.app/Contents/Resources/electron.icns"
FUNDO = (22, 22, 24)        # preto
ESTRELA = (247, 244, 239)   # branco quente, o mesmo creme do original
SAT_MIN, SAT_MAX = 0.10, 0.28
GRAO = 0.9                  # preserva a textura granulada do icone original

# (tamanho em pt, retina?) -> nome exigido pelo iconutil
TAMANHOS = [(16, False), (16, True), (32, False), (32, True),
            (128, False), (128, True), (256, False), (256, True),
            (512, False), (512, True)]


def preto_e_branco(img):
    """Separa fundo e estrela pela saturacao e repinta os dois."""
    img = img.convert("RGBA")
    w, h = img.size
    px = img.load()

    mascara = Image.new("L", (w, h))
    brilho = Image.new("L", (w, h))
    mp, bp = mascara.load(), brilho.load()
    for y in range(h):
        for x in range(w):
            r, g, b, _ = px[x, y]
            _, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            t = (s - SAT_MIN) / (SAT_MAX - SAT_MIN)
            mp[x, y] = int(255 * max(0.0, min(1.0, t)))
            bp[x, y] = int(255 * v)

    suave = brilho.filter(ImageFilter.GaussianBlur(2)).load()

    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    op = out.load()
    for y in range(h):
        for x in range(w):
            a = px[x, y][3]
            if a == 0:
                continue
            m = mp[x, y] / 255
            grao = (bp[x, y] - suave[x, y]) * GRAO
            op[x, y] = tuple(
                max(0, min(255, round(FUNDO[i] * m + ESTRELA[i] * (1 - m) + grao)))
                for i in range(3)
            ) + (a,)
    return out


def main():
    destino = os.path.abspath(
        sys.argv[1] if len(sys.argv) > 1
        else os.path.join(os.path.dirname(__file__), "..", "assets", "icon.icns")
    )
    if not os.path.exists(SRC_ICNS):
        sys.exit(f"erro: {SRC_ICNS} nao encontrado. Instale o Claude Desktop.")

    with tempfile.TemporaryDirectory() as tmp:
        extraido = os.path.join(tmp, "orig.iconset")
        subprocess.run(["iconutil", "-c", "iconset", SRC_ICNS, "-o", extraido], check=True)

        maior = max(
            (os.path.join(extraido, f) for f in os.listdir(extraido) if f.endswith(".png")),
            key=lambda p: Image.open(p).size[0],
        )
        base = preto_e_branco(Image.open(maior))

        novo = os.path.join(tmp, "icon.iconset")
        os.makedirs(novo)
        for pt, retina in TAMANHOS:
            px_ = pt * 2 if retina else pt
            nome = f"icon_{pt}x{pt}{'@2x' if retina else ''}.png"
            base.resize((px_, px_), Image.LANCZOS).save(os.path.join(novo, nome))

        os.makedirs(os.path.dirname(destino), exist_ok=True)
        subprocess.run(["iconutil", "-c", "icns", novo, "-o", destino], check=True)

    print(destino)


if __name__ == "__main__":
    main()
