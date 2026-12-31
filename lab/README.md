# Laboratorio virtual

Una maqueta del centro en un portátil con KVM: un router, un servidor y tres puestos. Todo lo que se mide en el proyecto sale de aquí. Solo hay cuentas y datos ficticios.

```mermaid
flowchart TB
    I(("Internet")) --- H["Portátil anfitrión<br>red default · 192.168.122.1"]
    H --- R["router-aula<br>NAT, cortafuegos, DHCP y DNS"]
    R --- G["Red gestio · 10.10.10.0/24"]
    R --- A["Red aula · 10.10.20.0/24"]
    G --- S["servidor-gestion<br>10.10.10.10"]
    A --- P1["a101-01<br>Ubuntu"]
    A --- P2["a101-02<br>Ubuntu"]
    A --- P3["a102-01<br>Xubuntu, perfil ligero"]
```

| Máquina | RAM | Disco | Cómo se crea |
|---|---|---|---|
| `router-aula` | 1 GB | 10 GB | A mano, con la ISO de Ubuntu Server |
| `servidor-gestion` | 2 GB | 25 GB | A mano, con la ISO de Ubuntu Server |
| `a101-01`, `a101-02` | 6 GB | 40 GB | Sola: `crea-puesto.sh` |
| `a102-01` | 4 GB | 40 GB | Sola: `crea-puesto.sh` |

**Con 16 GB de RAM no caben todas.** Router, servidor y un puesto a la vez; dos puestos solo si uno es el ligero.

## 1. Redes

```bash
export LIBVIRT_DEFAULT_URI=qemu:///system
for red in gestio aula; do
  virsh net-define lab/libvirt/$red.xml
  virsh net-autostart $red
  virsh net-start $red
done
```

Son redes aisladas: sin DHCP y sin salida. Quien las comunica es el router.

## 2. Router

Tres tarjetas, en este orden: `default`, `gestio`, `aula`. Las direcciones van en `/etc/netplan/99-eularis.yaml`, copiado de [router/99-eularis.yaml](router/99-eularis.yaml).

```bash
# En el portátil (la IP del router sale con: virsh domifaddr router)
scp -r ~/eularis USUARIO@IP_DEL_ROUTER:

# En el router
sudo apt update && sudo apt install -y ansible-core
cd ~/eularis
sudo ansible-playbook -c local -l router-aula router.yml
```

Desde ese momento hay NAT, DHCP, DNS y cortafuegos.

## 3. Servidor

```bash
virt-install --name servidor --memory 2048 --vcpus 2 \
  --osinfo detect=on,require=off --disk size=25,bus=virtio \
  --cdrom ~/ISOs/ubuntu-26.04.1/ubuntu-26.04.1-live-server-amd64.iso \
  --network network=gestio,model=virtio --graphics spice
```

La red `gestio` no tiene DHCP, así que en la pantalla de red del instalador se pone a mano: subred `10.10.10.0/24`, dirección `10.10.10.10`, puerta de enlace y DNS `10.10.10.1`. El resultado es el de [servidor/99-eularis.yaml](servidor/99-eularis.yaml). Usuario `eularis` y *Install OpenSSH server*.

El portátil llega al servidor **a través del router**. En `~/.ssh/config`:

```
Host eularis-router
    HostName IP_DEL_ROUTER
    User USUARIO
Host eularis-servidor
    HostName 10.10.10.10
    User eularis
    ProxyJump eularis-router
```

Después se sigue la [guía](../docs/guia/guia-es.md) desde el paso A4.2, con `eularis-servidor` en lugar de `eularis@10.10.10.10`.

## 4. Puestos

Con las ISO del paso A6 de la guía:

```bash
lab/crea-puesto.sh a101-01 ~/ISOs/eularis-ubuntu.iso
lab/crea-puesto.sh a102-01 ~/ISOs/eularis-ligero.iso 4096
```

El script crea la máquina con la MAC del inventario, espera a que se instale sola, dice los minutos y guarda la instantánea `recien-instalado`, que es el punto de partida de todas las pruebas.

## Comprobar que las redes están separadas

Desde un puesto:

```bash
ping -c1 10.10.10.10                 # no debe responder
curl -sI http://10.10.10.10/eularis.git/HEAD | head -1   # debe decir 200: es lo único abierto, con el puerto de registros
ssh eularis@10.10.10.10              # no debe conectar
```

En el router, `sudo journalctl -k -g "aula a gestion"` enseña los intentos cortados.
