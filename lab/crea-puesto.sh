#!/bin/bash
# Eularis · crea un puesto del laboratorio y espera a que se instale solo (prueba P1)
#
#   ./crea-puesto.sh a101-01 ~/ISOs/eularis-ubuntu.iso          6 GB de RAM
#   ./crea-puesto.sh a102-01 ~/ISOs/eularis-ligero.iso 4096     4 GB de RAM
#
# La MAC sale del inventario, así el puesto se reconoce al arrancar. Al terminar dice cuántos
# minutos ha tardado: es el dato de la P1.
set -euo pipefail
export LIBVIRT_DEFAULT_URI=qemu:///system
error() { echo "Error: $*" >&2; exit 1; }
[ $# -ge 2 ] || error "uso: $0 NOMBRE ISO [RAM_EN_MB]"
nombre=$1; iso=$2; ram=${3:-6144}
inventario=$(cd "$(dirname "$0")/.." && pwd)/inventario/hosts.yml
[ -f "$iso" ] || error "no encuentro $iso"
mac=$(sed -nE "s/^\s*$nombre:.*mac:\s*\"?([0-9A-Fa-f:]{17})\"?.*/\1/p" "$inventario")
[ -n "$mac" ] || error "$nombre no está en inventario/hosts.yml, o no tiene MAC"
virsh dominfo "$nombre" > /dev/null 2>&1 && error "la máquina $nombre ya existe"

echo "Instalando $nombre ($ram MB, $mac). No hay que tocar nada; se apaga sola al terminar."
inicio=$(date +%s)
virt-install --name "$nombre" --memory "$ram" --vcpus 4 --cpu host-passthrough \
    --osinfo detect=on,require=off \
    --disk "size=40,bus=virtio" --cdrom "$iso" \
    --network "network=aula,model=virtio,mac=$mac" \
    --graphics spice --noautoconsole --noreboot --wait -1
minutos=$(awk -v s=$(($(date +%s) - inicio)) 'BEGIN { printf "%.1f", s / 60 }')
[ "$(LC_ALL=C virsh domstate "$nombre" | head -1)" = "shut off" ] || error "la máquina no se ha apagado: abre virt-manager y mira en qué pantalla está"

echo "Instalado en $minutos minutos."
# Punto de partida para repetir las pruebas:  virsh snapshot-revert NOMBRE recien-instalado
virsh snapshot-create-as "$nombre" recien-instalado "Tal como lo deja el USB" > /dev/null \
    || echo "No se ha guardado la instantánea: créala en virt-manager antes de arrancar" >&2
echo "Enciéndelo con:  virsh start $nombre"
