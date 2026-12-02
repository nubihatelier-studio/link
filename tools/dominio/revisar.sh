#!/bin/bash
# ¿Cómo va la mudanza de la app a su dirección propia?
#
# Los pasos que hay que dar a mano —cambiar los nameservers en NIC Chile y
# enlazar el dominio en Cloudflare Pages— no avisan cuando terminan, y el DNS
# además tarda. Esto contesta en qué paso va, sin mirar tres paneles.
#
# Y vigila lo que de verdad importa mientras tanto: que la tienda siga en pie.
#
#   ./tools/dominio/revisar.sh                 # revisa creator.nubih.cl
#   ./tools/dominio/revisar.sh otra.nubih.cl   # revisa otro nombre
#
# Cada chequeo se cierra por código de salida y por contenido, nunca por lo
# que imprime: un `dig` que no encuentra nada igual sale con 0 y deja la
# salida vacía.

set -u

DOMINIO="${1:-creator.nubih.cl}"
RAIZ_DNS="${DOMINIO#*.}"          # creator.nubih.cl -> nubih.cl
DESTINO="nubih-creator.pages.dev"
TIENDA="nubih.mitiendanube.com"
IP_TIENDA_1="185.133.35.13"
IP_TIENDA_2="185.133.35.14"

ok() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
no() { printf '  \033[31m✗\033[0m %s\n' "$1"; }
eh() { printf '  \033[33m•\033[0m %s\n' "$1"; }

falta=0
tienda_mala=0

echo
echo "Mudanza de Nubih Creator a $DOMINIO"
echo

# ── Lo primero y más importante: la tienda ───────────────────────────────
echo "0. La tienda sigue en pie  (esto es lo que no se puede romper)"
apex="$(dig +short "$RAIZ_DNS" A 2>/dev/null)"
if printf '%s' "$apex" | grep -q "$IP_TIENDA_1" && printf '%s' "$apex" | grep -q "$IP_TIENDA_2"; then
  ok "$RAIZ_DNS resuelve a las dos IP de Tiendanube."
else
  no "$RAIZ_DNS NO está resolviendo a las IP de Tiendanube."
  echo "       Esperado: $IP_TIENDA_1 y $IP_TIENDA_2"
  echo "       Recibido: ${apex:-(nada)}"
  tienda_mala=1
fi

www="$(dig +short "www.$RAIZ_DNS" 2>/dev/null)"
if printf '%s' "$www" | grep -q "$TIENDA"; then
  ok "www.$RAIZ_DNS sigue apuntando a $TIENDA."
else
  no "www.$RAIZ_DNS ya no apunta a $TIENDA."
  echo "       Recibido: ${www:-(nada)}"
  tienda_mala=1
fi

codigo_tienda="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 20 "https://www.$RAIZ_DNS/" 2>/dev/null)"
if [ $? -eq 0 ] && [ "$codigo_tienda" = "200" ]; then
  ok "La tienda responde 200 por HTTPS."
else
  no "La tienda respondió '${codigo_tienda:-sin respuesta}'. Revisa antes de seguir."
  tienda_mala=1
fi

# ── Paso 1: los nameservers ──────────────────────────────────────────────
echo
echo "1. Los nameservers de $RAIZ_DNS apuntan a Cloudflare"
ns="$(dig +short NS "$RAIZ_DNS" 2>/dev/null)"
if printf '%s' "$ns" | grep -q "ns.cloudflare.com"; then
  ok "Ya están en Cloudflare."
  printf '%s\n' "$ns" | sed 's/^/       /'
elif printf '%s' "$ns" | grep -q "awsdns"; then
  no "Todavía están en AWS (Tiendanube). Hay que cambiarlos en NIC Chile."
  echo "       Poner:   kayleigh.ns.cloudflare.com"
  echo "                sam.ns.cloudflare.com"
  echo "       Sacar:   los cuatro ns-*.awsdns-*"
  falta=1
else
  no "No se pudieron leer los nameservers de $RAIZ_DNS."
  falta=1
fi

# ── Paso 2: que el nombre exista ─────────────────────────────────────────
echo
echo "2. $DOMINIO existe en el DNS"
if [ -z "$(dig +short "$DOMINIO" 2>/dev/null | head -1)" ]; then
  no "Todavía no resuelve."
  echo "       Sale del enlace en Cloudflare Pages → proyecto nubih-creator"
  echo "       → Custom domains, que sólo se puede hacer con el paso 1 listo."
  falta=1
else
  destino="$(dig +short "$DOMINIO" CNAME 2>/dev/null | head -1)"
  if [ -n "$destino" ]; then
    ok "Resuelve, por CNAME a $destino."
  else
    # Con el proxy de Cloudflare encendido no se ve el CNAME desde afuera:
    # contesta directo con las IP del proxy. Es lo normal para Pages.
    ok "Resuelve a $(dig +short "$DOMINIO" | tr '\n' ' ')(proxy de Cloudflare)."
  fi
fi

# ── Paso 3: que responda por HTTPS y sea la app ──────────────────────────
echo
echo "3. Entrega Nubih Creator por HTTPS"
cuerpo="$(curl -sS --max-time 20 "https://$DOMINIO/" 2>/dev/null)"
if [ $? -ne 0 ] || [ -z "$cuerpo" ]; then
  eh "Sin respuesta todavía (el certificado puede estar recién pedido)."
  falta=1
elif printf '%s' "$cuerpo" | grep -qi "nubih creator"; then
  ok "El HTML es el de la app."
elif printf '%s' "$cuerpo" | grep -qi "tiendanube\|mitiendanube"; then
  no "Está cayendo en la tienda, no en la app."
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
if [ $tienda_mala -ne 0 ]; then
  echo "⚠  ALGO LE PASA A LA TIENDA. Eso primero, lo demás después."
elif [ $falta -eq 0 ]; then
  echo "La dirección está lista. Queda cambiar APP_URL y rehacer el QR."
else
  echo "La tienda está bien. Todavía falta algo de los pasos de arriba."
fi
echo
exit $(( falta + tienda_mala ))
