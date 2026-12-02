# La dirección de la app

Hoy la app vive en `nubih-creator.pages.dev`. La idea es que viva en
`creator.nubih.cl`, que es más corta, se dicta por teléfono sin deletrear y
no queda amarrada al nombre del servicio que la hospeda.

Acá está lo que hay que correr cuando esa dirección cambie. No corre en el
build ni en la app: son dos herramientas de mano.

```bash
./tools/dominio/revisar.sh          # ¿en qué paso va el cambio?
python3 tools/dominio/qr.py         # rehace la tarjeta con el QR
```

## El orden importa

1. **El CNAME en el DNS.** `creator` → `nubih-creator.pages.dev`.
2. **El dominio en Cloudflare Pages**, en el proyecto `nubih-creator`,
   pestaña *Custom domains*. Cloudflare pide el certificado solo; demora.
3. **Recién ahí** se cambia `APP_URL` en `src/lib/appUrl.ts` y se rehace la
   tarjeta.

Si se cambia `APP_URL` antes de que los pasos 1 y 2 estén listos, el botón
"Compartir la app" y el QR quedan repartiendo una dirección muerta — y el
QR, una vez impreso, no se puede corregir.

`revisar.sh` contesta en qué paso va, para no tener que mirar dos paneles.

## Dónde se pone el CNAME

No en Cloudflare: **la zona `nubih.cl` no está en Cloudflare**. La sirven
nameservers de AWS que son de Tienda Nube —el `www` apunta a
`nubih.mitiendanube.com`—, así que el registro se agrega donde Tienda Nube
deje administrar el DNS, o pidiéndoselo a su soporte.

La otra salida, si Tienda Nube no deja agregar el registro, es mover la zona
entera a Cloudflare. Da control total, pero obliga a recrear a mano todos
los registros que hoy tienen la tienda en pie, y un error ahí voltea
`nubih.cl`. No se hace sin tener antes la lista completa de los registros
actuales.

## La tarjeta del QR

`qr.py` **no tiene la dirección escrita adentro**: la lee de
`src/lib/appUrl.ts`, la misma constante que usa el botón "Compartir la app".
Es a propósito — un QR impreso que lleva a otra parte que el link de la app
es un error que nadie nota hasta que ya está repartido. Para forzar otra,
`--url`.

Medidas, sacadas midiendo la tarjeta original, no inventadas: lienzo
1400 × 1800, fondo `#FBFAF7`, verde `#25606B`, gris de la bajada `#6E6973`,
el QR en una caja de 943 px, el link en Arial Bold 58 y la bajada en Arial
38. Esas dos fuentes no son una suposición: con ese tamaño el texto de la
tarjeta vieja medía 664 × 55 px, y Arial Bold 58 da exactamente 664 × 55.

El QR va con corrección **H**, la más alta. Se imprime, se fotografía
torcido y se fotocopia: H aguanta que se pierda cerca de un tercio del
dibujo. Cuesta módulos más chicos, pero `creator.nubih.cl` es tan corta que
cabe en 29 × 29 — más gruesos que los 33 × 33 que necesitaba
`nubih-creator.pages.dev`. La dirección corta además escanea mejor.

## Lo que costó, para no volver a tropezar

- **El PNG del logo trae aire transparente alrededor.** Si se escala por el
  tamaño del archivo en vez de por su caja alfa, el logo queda chico y
  descentrado respecto de la tarjeta vieja.
- **Dibujar cada módulo con un pixel de más** para tapar las costuras
  blancas deja el QR 2 px más grande que su caja. Se redondean los dos
  bordes a la misma grilla y se tocan exactos, sin desbordar.
- **Que el dibujo salga de `segno` no prueba que la tarjeta escanee.**
  Entremedio hay escalado, redondeo y compresión. Por eso `qr.py` se relee a
  sí mismo con el reconocimiento que ya trae macOS (Vision, el mismo de
  `tools/cartilla-miyuki`) y se cae si la tarjeta no escanea o si escanea
  hacia otra dirección.
- **`dig` sin resultados sale con código 0.** Los chequeos de `revisar.sh`
  se cierran por código de salida y por contenido, nunca por "imprimió algo".
