#!/usr/bin/env python3
"""Rehace la tarjeta con el QR de la app.

La dirección NO se escribe acá: se lee de `src/lib/appUrl.ts`, que es la
misma constante que usa el botón "Compartir la app". Así el QR impreso y el
link que reparte la app no pueden terminar apuntando a direcciones distintas,
que es justo lo que pasa cuando cada uno se edita por su lado.

    python3 tools/dominio/qr.py                      # lee APP_URL del código
    python3 tools/dominio/qr.py --url https://otra   # manda esta, pase lo que pase
    python3 tools/dominio/qr.py -o /ruta/tarjeta.png

Necesita `segno` (el QR) y `pillow` (el dibujo):

    python3 -m pip install --user segno pillow
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

try:
    import segno
    from PIL import Image, ImageDraw, ImageFont
except ImportError as exc:  # pragma: no cover - es una herramienta de mano
    sys.exit(f"Falta una librería ({exc.name}). Instala: python3 -m pip install --user segno pillow")

RAIZ = Path(__file__).resolve().parents[2]
APP_URL_TS = RAIZ / "src" / "lib" / "appUrl.ts"
LOGO = RAIZ / "public" / "logo-wordmark.png"
SALIDA = RAIZ.parent / "QR Nubih Creator.png"

BAJADA = "Crea tus patrones de mostacillas · gratis, sin instalar nada"

# ── Las medidas de la tarjeta ────────────────────────────────────────────
# Sacadas de la tarjeta original midiendo la imagen, no inventadas: el fondo
# y el verde son los colores que ya tenía, y las fuentes son las que calzan
# al pixel con el texto que traía (Arial Bold 58 daba 664 × 55, que es
# exactamente lo que medía el link impreso).
ANCHO, ALTO = 1400, 1800
FONDO = (251, 250, 247)
VERDE = (37, 96, 107)
GRIS = (110, 105, 115)

LOGO_TOP, LOGO_ALTO = 124, 189   # caja alfa del logo; su tinta visible queda en 126-310
QR_TOP, QR_LADO = 425, 943
LINK_TOP = 1467         # alto de la tinta, sin contar el espacio de la fuente
BAJADA_TOP = 1544

FUENTE_LINK = ("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 58)
FUENTE_BAJADA = ("/System/Library/Fonts/Supplemental/Arial.ttf", 38)
# Si algún día no está Arial: Helvetica tiene las mismas medidas.
RESERVA = {
    "/System/Library/Fonts/Supplemental/Arial Bold.ttf": ("/System/Library/Fonts/Helvetica.ttc", 1),
    "/System/Library/Fonts/Supplemental/Arial.ttf": ("/System/Library/Fonts/Helvetica.ttc", 0),
}


def leer_app_url() -> str:
    """La dirección tal como la tiene el código, sin el `https://` tocado."""
    texto = APP_URL_TS.read_text(encoding="utf-8")
    hallado = re.search(r"^export const APP_URL = '([^']+)'$", texto, re.MULTILINE)
    if not hallado:
        sys.exit(f"No se pudo leer APP_URL de {APP_URL_TS}")
    return hallado.group(1)


def cargar_fuente(ruta: str, tamano: int) -> ImageFont.FreeTypeFont:
    if Path(ruta).exists():
        return ImageFont.truetype(ruta, tamano)
    alterna, indice = RESERVA[ruta]
    return ImageFont.truetype(alterna, tamano, index=indice)


def tinta(dibujo_texto: str, fuente: ImageFont.FreeTypeFont) -> tuple[int, int, int, int]:
    """La caja de la tinta de verdad: `textbbox` incluye el aire de la fuente."""
    sonda = Image.new("L", (ANCHO * 2, 400), 0)
    ImageDraw.Draw(sonda).text((50, 100), dibujo_texto, font=fuente, fill=255)
    caja = sonda.getbbox()
    if caja is None:
        sys.exit("El texto salió vacío.")
    return caja


def centrar_texto(lienzo: Image.Image, texto: str, fuente, color, arriba: int) -> None:
    """Deja la TINTA centrada y con su borde superior en `arriba`."""
    x0, y0, x1, y1 = tinta(texto, fuente)
    ancho = x1 - x0
    # `text()` dibuja desde el origen de la fuente; se corrige por lo que la
    # sonda midió de desplazamiento para que el pixel de arriba caiga justo.
    ImageDraw.Draw(lienzo).text(
        ((ANCHO - ancho) // 2 - (x0 - 50), arriba - (y0 - 100)),
        texto,
        font=fuente,
        fill=color,
    )


def construir(url: str, bajada: str, salida: Path) -> None:
    lienzo = Image.new("RGB", (ANCHO, ALTO), FONDO)

    # El logo, centrado y medido por su tinta: el PNG trae aire transparente
    # alrededor, así que se recorta antes de escalar o el alto no calza.
    logo = Image.open(LOGO).convert("RGBA")
    logo = logo.crop(logo.getchannel("A").getbbox())
    escala = LOGO_ALTO / logo.height
    logo = logo.resize((round(logo.width * escala), LOGO_ALTO), Image.LANCZOS)
    lienzo.paste(logo, ((ANCHO - logo.width) // 2, LOGO_TOP), logo)

    # El QR. Corrección H —la más alta— porque esto se imprime y se fotografía
    # arrugado: aguanta que se pierda cerca de un tercio del dibujo. El lado
    # se calcula para llenar siempre la misma caja, aunque una dirección más
    # corta genere un QR con menos módulos.
    qr = segno.make(url, error="H", boost_error=False)
    modulos = len(qr.matrix)
    paso = QR_LADO / modulos
    dibujo = ImageDraw.Draw(lienzo)
    izq = (ANCHO - QR_LADO) // 2
    for fila, valores in enumerate(qr.matrix):
        for col, valor in enumerate(valores):
            if valor:
                # Los bordes se redondean a la misma grilla para los dos
                # módulos vecinos: así se tocan exactos, sin costura blanca
                # entre medio ni desborde de la caja.
                x0 = izq + round(col * paso)
                y0 = QR_TOP + round(fila * paso)
                x1 = izq + round((col + 1) * paso) - 1
                y1 = QR_TOP + round((fila + 1) * paso) - 1
                dibujo.rectangle([x0, y0, x1, y1], fill=VERDE)

    legible = re.sub(r"^https?://", "", url)
    centrar_texto(lienzo, legible, cargar_fuente(*FUENTE_LINK), VERDE, LINK_TOP)
    centrar_texto(lienzo, bajada, cargar_fuente(*FUENTE_BAJADA), GRIS, BAJADA_TOP)

    salida.parent.mkdir(parents=True, exist_ok=True)
    lienzo.save(salida)
    print(f"Tarjeta: {salida}")
    print(f"  dirección: {url}  ({modulos} × {modulos} módulos, corrección H)")
    print("  " + releer(salida, url))


def releer(archivo: Path, esperado: str) -> str:
    """Lee la tarjeta recién escrita como la leería una cámara.

    Que el dibujo salga de `segno` no prueba que el PNG se pueda escanear:
    entremedio hay escalado, redondeo de módulos y compresión. Esto lo lee
    de vuelta con el reconocimiento que ya trae macOS —el mismo que usa la
    herramienta de la cartilla—, así una tarjeta que no escanea, o que
    escanea pero lleva otra dirección, no sale de acá sin aviso.
    """
    try:
        import Quartz  # noqa: PLC0415 - opcional, y solo en macOS
        import Vision  # noqa: PLC0415
        from Foundation import NSURL  # noqa: PLC0415
    except ImportError:
        return "sin releer (falta pyobjc-framework-Vision; se instala con pip)"

    fuente = Quartz.CGImageSourceCreateWithURL(NSURL.fileURLWithPath_(str(archivo)), None)
    imagen = Quartz.CGImageSourceCreateImageAtIndex(fuente, 0, None)
    peticion = Vision.VNDetectBarcodesRequest.alloc().init()
    Vision.VNImageRequestHandler.alloc().initWithCGImage_options_(imagen, {}).performRequests_error_(
        [peticion], None
    )
    leidos = [r.payloadStringValue() for r in (peticion.results() or [])]
    if esperado in leidos:
        return "releída con la cámara del sistema: lleva a la dirección correcta"
    if leidos:
        sys.exit(f"  ✗ La tarjeta escanea, pero lleva a {leidos[0]!r} en vez de {esperado!r}")
    sys.exit("  ✗ La tarjeta no se pudo escanear. No la repartas: revisa el dibujo del QR.")


def main() -> None:
    parser = argparse.ArgumentParser(description="Rehace la tarjeta con el QR de la app.")
    parser.add_argument("--url", help="Manda esta dirección en vez de la de appUrl.ts.")
    parser.add_argument("--bajada", default=BAJADA, help="La línea de abajo.")
    parser.add_argument("-o", "--salida", type=Path, default=SALIDA)
    args = parser.parse_args()
    construir(args.url or leer_app_url(), args.bajada, args.salida)


if __name__ == "__main__":
    main()
