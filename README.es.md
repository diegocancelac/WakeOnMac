<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="Icono de WakeOnMac">
</p>

<h1 align="center">WakeOnMac</h1>

<p align="center">Wake-on-LAN desde tu Mac: despierta los equipos de tu red con un clic desde la barra de menús.</p>

<p align="center">
  <a href="https://github.com/diegocancelac/WakeOnMac/releases/latest"><img src="https://img.shields.io/github/v/release/diegocancelac/WakeOnMac" alt="Latest release"></a>
  <a href="https://github.com/diegocancelac/WakeOnMac/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/diegocancelac/WakeOnMac/ci.yml?branch=main&label=CI" alt="CI status"></a>
  <a href="https://github.com/diegocancelac/WakeOnMac/releases"><img src="https://img.shields.io/github/downloads/diegocancelac/WakeOnMac/total" alt="Downloads"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue" alt="License: GPL-3.0"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-black?logo=apple" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.9+">
</p>

<p align="center"><a href="README.md">Read in English</a></p>

<!-- Captura: docs/panel.png, el panel abierto desde la barra de menús, con algunos equipos (nombres y direcciones inventados). -->
![El panel de WakeOnMac en la barra de menús](docs/panel.png)

## Funciones

- **Despertar con un clic.** Envía un paquete mágico de Wake-on-LAN a la dirección de broadcast del equipo.
- **Saber qué está encendido.** Cada vez que abres el panel, WakeOnMac hace ping a tus equipos y, si alguno no responde (Windows lo bloquea por defecto), prueba un puerto TCP como el 3389. Mientras tanto, ves el último estado conocido.
- **Buscar equipos.** Recorre tu red local y lee la tabla ARP para encontrar los equipos encendidos, con su IP, su dirección MAC y, si está disponible, su nombre (mDNS, NetBIOS o DNS). Se añaden con un clic.
- **Nativa y ligera.** Una app de SwiftUI para la barra de menús, con los controles estándar de macOS. Con el panel cerrado no se ejecuta nada: ni temporizadores ni sondeos, 0 % de CPU.
- **En español e inglés.**
- **Abrir al iniciar sesión**, desde el panel.

## Requisitos

- macOS 13 Ventura o posterior, en Apple silicon o Intel.
- Equipos compatibles con Wake-on-LAN, normalmente conectados por cable Ethernet, en la misma red local que tu Mac.

## Instalación

1. Descarga el último `WakeOnMac-<versión>.dmg` de [Releases](https://github.com/diegocancelac/WakeOnMac/releases).
2. Abre el DMG y arrastra **WakeOnMac** a **Aplicaciones**.
3. Abre WakeOnMac desde Aplicaciones. Su icono aparece en la barra de menús; no tiene icono en el Dock ni ventana.

### Abrir una app sin notarizar

WakeOnMac está firmada ad hoc, pero Apple no la ha notarizado, así que la primera vez que la abras macOS avisará de que no puede verificarla. Pulsa **Hecho** (u **OK**), nunca **Trasladar a la papelera**, y después:

- **macOS 15 Sequoia o posterior:** abre **Ajustes del Sistema › Privacidad y seguridad**, baja hasta el mensaje sobre WakeOnMac, pulsa **Abrir igualmente**, autentícate y confirma con **Abrir**.
- **macOS 13 Ventura y 14 Sonoma:** en el Finder, haz Control + clic (o clic derecho) sobre WakeOnMac en Aplicaciones, elige **Abrir** y confirma con **Abrir**.
- **Cualquier versión, desde el Terminal:**

  ```sh
  xattr -dr com.apple.quarantine /Applications/WakeOnMac.app
  ```

Solo hace falta una vez por versión.

### Permiso de Red local

La primera vez que WakeOnMac despierte o compruebe un equipo, macOS pedirá permiso para buscar dispositivos de tu red local y conectarse a ellos. Pulsa **Permitir**. Sin ese permiso no se pueden enviar paquetes y todos los equipos aparecen apagados. Puedes cambiarlo más adelante en **Ajustes del Sistema › Privacidad y seguridad › Red local**.

## Uso

### Añadir un equipo

Elige **Añadir equipo…** en el panel, o añádelo desde **Buscar equipos…** con sus datos ya rellenos.

| Campo | Para qué sirve |
| --- | --- |
| Nombre | Cómo aparece el equipo en el panel. |
| Dirección MAC | La tarjeta de red que se despierta. Vale cualquier formato habitual: `AA:BB:CC:DD:EE:FF`, `aa-bb-cc-dd-ee-ff`, `aabb.ccdd.eeff`. |
| Dirección IP | Opcional. Sirve para mostrar si el equipo está encendido y para rellenar la dirección de broadcast. Sin ella, el estado es *desconocido*. |
| Dirección de broadcast | Adónde se envía el paquete mágico; normalmente, la dirección de broadcast de tu red, como `192.168.1.255`. Si se deja vacía, se usa `255.255.255.255`. |
| Puerto | Puerto UDP del paquete mágico. Por defecto, el `9`; algunos equipos usan el `7`. |
| Puerto TCP | Opcional. Se prueba si el equipo no responde al ping; por ejemplo, el `3389` (Escritorio remoto) en Windows o el `22` (SSH). |

El paquete mágico siempre se envía a la dirección de broadcast, nunca a la IP del equipo: un equipo dormido no responde a las consultas necesarias para llegar a su IP, así que un paquete enviado a ella nunca saldría de tu Mac.

Cada equipo tiene un menú (**…**) para editarlo o eliminarlo.

### Buscar equipos

<!-- Captura: docs/discovery.png, la ventana Buscar equipos con algunos resultados (nombres y direcciones inventados). -->
![La ventana Buscar equipos](docs/discovery.png)

**Buscar equipos…** recorre tu red local durante unos tres segundos. Solo se encuentran los equipos encendidos, así que enciende el equipo antes de buscar o añádelo a mano. Los equipos ya guardados muestran el nombre que les pusiste.

### Estado

Al abrir el panel, WakeOnMac comprueba todos los equipos que tienen IP: un punto verde significa encendido; uno gris, apagado; y solo el contorno, desconocido. **Actualizar estado** (⌘R) vuelve a comprobarlos. Con el panel cerrado no se comprueba nada.

## Activar Wake-on-LAN en el equipo que quieres despertar

Wake-on-LAN se activa en el equipo que quieres despertar, no en tu Mac. Los pasos dependen del hardware; estos son los habituales.

**Firmware (BIOS/UEFI).** Activa la opción llamada *Wake on LAN*, *Power On by PCI-E*, *Resume by LAN* o similar. Para despertar un equipo totalmente apagado, algunas placas también necesitan desactivar *ErP* o *Deep Sleep*.

**Windows**

1. Abre el **Administrador de dispositivos**, despliega **Adaptadores de red** y abre tu adaptador Ethernet.
2. En **Administración de energía**, marca **Permitir que este dispositivo reactive el equipo** y **Permitir solo un paquete mágico para reactivar el equipo**.
3. En **Opciones avanzadas**, activa **Wake on Magic Packet**.
4. Desactiva el inicio rápido: **Panel de control › Opciones de energía › Elegir el comportamiento de los botones de inicio/apagado** y desmarca **Activar inicio rápido**. Con él activado, muchos equipos no despiertan desde apagado.
5. Windows bloquea el ping por defecto. Pon `3389` como **Puerto TCP** del equipo si tiene activado el Escritorio remoto, o permite el ping en el firewall, para que WakeOnMac pueda mostrar su estado.

**Linux**

```sh
sudo ethtool -s eth0 wol g   # cambia eth0 por tu interfaz
```

Dura hasta el siguiente reinicio. Con NetworkManager, hazlo permanente con:

```sh
nmcli connection modify "<nombre de la conexión>" 802-3-ethernet.wake-on-lan magic
```

**Mac.** Activa la opción de despertar para acceder a la red (*Wake for network access*) en **Ajustes del Sistema › Energía** (Mac de sobremesa) o **Ajustes del Sistema › Batería › Opciones** (portátiles).

### Solución de problemas

- **El equipo no despierta.** Comprueba la dirección MAC y que el equipo esté conectado por cable; la mayoría no despiertan por Wi-Fi. Prueba con la dirección de broadcast de tu red (por ejemplo, `192.168.1.255`) en lugar de `255.255.255.255`, o con el puerto `7`.
- **Todos los equipos aparecen apagados.** Revisa el permiso de Red local (más arriba).
- **El equipo está en otra red** (por ejemplo, estás fuera de casa). Los paquetes de Wake-on-LAN no atraviesan routers. Despertar equipos desde fuera de la red está previsto para una versión futura.

## Privacidad

WakeOnMac solo se comunica con los equipos de tu red local y no envía nada a ningún otro sitio. Tus equipos se guardan en `~/Library/Application Support/WakeOnMac/devices.json`. Si ese archivo no se puede leer, WakeOnMac muestra un aviso y nunca lo sobrescribe.

## Compilar desde el código

WakeOnMac es un paquete de Swift sin dependencias de terceros. El target de la app solo se declara en macOS, así que `WakeCore` (paquete mágico, direcciones, modelos y parsers) también compila y pasa sus tests en Linux.

```sh
swift test                        # macOS con Xcode 16.2 o posterior
scripts/test-linux.sh             # tests de WakeCore en Linux, con la imagen oficial de Swift (Docker)
scripts/build-app.sh              # dist/WakeOnMac.app: binario universal, icono y firma ad hoc
brew install create-dmg
scripts/make-dmg.sh               # dist/WakeOnMac.dmg
python3 scripts/check-localizations.py
```

También puedes abrir `Package.swift` en Xcode y ejecutar el esquema `WakeOnMac`. Sin el bundle de la app, solo funciona en inglés y "Abrir al iniciar sesión" queda desactivado.

GitHub Actions compila cada push y sube el DMG como artefacto; al subir un tag `v*`, publica una release.

## Licencia

WakeOnMac es software libre, publicado bajo la [Licencia Pública General de GNU v3.0 o posterior](LICENSE) (`GPL-3.0-or-later`).
