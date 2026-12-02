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

1. **Los nameservers de `nubih.cl` en NIC Chile** pasan a Cloudflare:
   `kayleigh.ns.cloudflare.com` y `sam.ns.cloudflare.com`, sacando los
   cuatro `ns-*.awsdns-*`.
2. **El dominio en Cloudflare Pages**, en el proyecto `nubih-creator`,
   pestaña *Custom domains*. **No se puede antes del paso 1**: Cloudflare lo
   dice derecho, el proyecto sólo acepta un dominio cuyo DNS ya administra.
   El registro lo crea él; no hay que escribirlo a mano.
3. **Recién ahí** se cambia `APP_URL` en `src/lib/appUrl.ts` y se rehace la
   tarjeta.

La zona ya está creada en Cloudflare (2026-12-02) con los tres registros de
la tienda en **"Solo DNS"**. Falta el paso 1, que es de ella.

Si se cambia `APP_URL` antes de que los pasos 1 y 2 estén listos, el botón
"Compartir la app" y el QR quedan repartiendo una dirección muerta — y el
QR, una vez impreso, no se puede corregir.

`revisar.sh` contesta en qué paso va, para no tener que mirar dos paneles.

## Dónde se pone el CNAME: en ninguna parte, hoy

La zona `nubih.cl` la sirven nameservers de AWS que son de Tienda Nube, y su
propia ayuda dice que en ese caso **no hay panel donde agregar un registro**:

> Si tu dominio está alojado en nuestro hosting (utiliza nuestros servidores
> DNS), no podrás realizar la configuración manualmente. En este caso, es
> necesario que nos contactes indicando qué subdominio querés crear y hacia
> qué URL o tienda debe ser dirigido.
>
> — [¿Qué es un subdominio y cómo configurarlo?][sub] (29/01/2026)

O sea que el CNAME lo agrega el soporte de Tienda Nube, a pedido, o no lo
agrega nadie. No es que esté escondido en el panel.

## La otra salida: mover la zona a Cloudflare

La propia Tienda Nube la documenta, con los registros exactos: un CNAME
`www` → `nubih.mitiendanube.com` y dos registros A del dominio pelado a
`185.133.35.13` y `185.133.35.14`, los tres en **"Solo DNS"** (la nubecita
gris, sin proxy) — ver [¿Cómo configurar mi dominio en Cloudflare?][cf].

Eso es *exactamente* lo que hay hoy en la zona. Revisado el 2026-12-02:

```
nubih.cl.       A      185.133.35.13, 185.133.35.14
www.nubih.cl.   CNAME  nubih.mitiendanube.com.
```

Y nada más: **sin MX, sin TXT, sin CAA, sin otros subdominios**. No hay
correo en el dominio que se pueda romper. Por eso mover la zona, que en otro
dominio sería delicado, acá es recrear tres registros que vienen escritos en
el tutorial.

A cambio queda el DNS de `nubih.cl` en sus manos para siempre: `creator` y
cualquier otro subdominio pasan a ser cosa de un minuto, sin pedirle permiso
a nadie.

[sub]: https://ayuda.tiendanube.com/es_ES/175777-abc-del-dominio-propio/que-es-un-subdominio-y-como-crearlo
[cf]: https://ayuda.tiendanube.com/es_ES/175775-configuracion-del-dominio-propio/como-configurar-mi-dominio-en-cloudflare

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
