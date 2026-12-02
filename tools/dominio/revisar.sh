#!/bin/bash
# ¿Está lista la dirección propia de la app?
#
# Los dos pasos que hay que dar a mano —el CNAME en el DNS y el dominio en
# Cloudflare Pages— no avisan cuando terminan, y el DNS además tarda. Esto
# contesta en qué paso va la cosa, sin tener que mirar dos paneles.
#
#   ./tools/dominio/revisar.sh                 # revisa creator.nubih.cl
#   ./tools/dominio/revisar.sh otra.nubih.cl   # revisa otro nombre
#
# Cada chequeo se cierra por código de salida, nunca por lo que imprime:
# un `dig` que no encuentra nada igual sale con 0 y deja la salida vacía.

set -u

DOMINIO="${1:-creator.nubih.cl}"
DESTINO="nubih-creator.pages.dev"

ok() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
no() { printf '  \033[31m✗\033[0m %s\n' "$1"; }
eh() { printf '  \033[33m•\033[0m %s\n' "$1"; }

falta=0

echo
echo "Dirección propia de Nubih Creator — $DOMINIO"
echo

# ── Paso 1: el CNAME en el DNS ───────────────────────────────────────────
echo "1. El CNAME en el DNS"
cname="$(dig +short "$DOMINIO" CNAME 2>/dev/null | head -1)"
if [ -z "$cname" ]; then
  # Puede estar aplanado (ALIAS/ANAME): entonces no hay CNAME pero sí hay IP.
  if [ -n "$(dig +short "$DOMINIO" A 2>/dev/null | head -1)" ]; then
    eh "No hay CNAME, pero el nombre sí resuelve: debe estar aplanado como ALIAS."
  else
    no "$DOMINIO todavía no existe en el DNS."
    echo "       Hay que crear:  creator  CNAME  $DESTINO"
    echo "       La zona nubih.cl la sirve AWS (Tienda Nube), no Cloudflare:"
    dig +short NS nubih.cl 2>/dev/null | sed 's/^/         /'
    falta=1
  fi
else
  if printf '%s' "$cname" | grep -q "^${DESTINO}\.\?$"; then
    ok "Apunta a $DESTINO."
  else
    no "Apunta a $cname, no a $DESTINO."
    falta=1
  fi
fi

# ── Paso 2: el dominio dado de alta en Cloudflare Pages ──────────────────
echo
echo "2. El dominio en Cloudflare Pages"
if [ -z "$(dig +short "$DOMINIO" 2>/dev/null | head -1)" ]; then
  eh "Todavía no se puede saber: primero tiene que resolver el nombre."
  falta=1
else
  codigo="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 15 "https://$DOMINIO/" 2>/dev/null)"
  curl_ok=$?
  if [ $curl_ok -ne 0 ]; then
    no "La conexión HTTPS falla todavía (certificado recién pedido, o el dominio no está dado de alta en Pages)."
    falta=1
  elif [ "$codigo" = "200" ]; then
    ok "Responde 200 por HTTPS."
  else
    no "Responde $codigo."
    falta=1
  fi
fi

# ── Paso 3: que lo que sirve sea la app, no la tienda ────────────────────
echo
echo "3. Lo que entrega es Nubih Creator"
cuerpo="$(curl -sS --max-time 15 "https://$DOMINIO/" 2>/dev/null)"
if [ $? -ne 0 ] || [ -z "$cuerpo" ]; then
  eh "Sin respuesta que mirar todavía."
  falta=1
elif printf '%s' "$cuerpo" | grep -qi "nubih creator"; then
  ok "El HTML es el de la app."
elif printf '%s' "$cuerpo" | grep -qi "tiendanube\|mitiendanube"; then
  no "Está cayendo en la tienda, no en la app: el CNAME no está mandando a Pages."
  falta=1
else
  no "Responde algo que no es la app."
  falta=1
fi

# ── Paso 4: la dirección que la app reparte ──────────────────────────────
echo
echo "4. La dirección que la app le pasa a la gente"
raiz="$(cd "$(dirname "$0")/../.." && pwd)"
actual="$(sed -n "s/^export const APP_URL = '\(.*\)'$/\1/p" "$raiz/src/lib/appUrl.ts")"
if [ -z "$actual" ]; then
  no "No se pudo leer APP_URL de src/lib/appUrl.ts."
  falta=1
elif [ "$actual" = "https://$DOMINIO" ]; then
  ok "appUrl.ts ya dice https://$DOMINIO."
  echo "       Falta solo rehacer la tarjeta:  python3 tools/dominio/qr.py"
else
  eh "appUrl.ts todavía dice $actual."
  echo "       Se cambia cuando los pasos 1 a 3 estén en verde, no antes:"
  echo "       si se cambia primero, el link de 'Compartir la app' y el QR"
  echo "       quedan apuntando a una dirección muerta."
fi

echo
if [ $falta -eq 0 ]; then
  echo "La dirección está lista. Queda cambiar APP_URL y rehacer el QR."
else
  echo "Todavía falta algo de arriba."
fi
echo
exit $falta
