# Guia de Reflash - Rock 5A 4GB (microSD)

## Recursos oficiales


| Recurso                    | URL                                                                                                                          |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Wiki oficial Radxa Rock 5A | [https://wiki.radxa.com/Rock5/5a](https://wiki.radxa.com/Rock5/5a)                                                           |
| Imagenes oficiales Radxa   | [https://wiki.radxa.com/Rock5/downloads](https://wiki.radxa.com/Rock5/downloads)                                             |
| GitHub Radxa (imágenes)    | [https://github.com/radxa-build/rock-5a/releases](https://github.com/radxa-build/rock-5a/releases)                           |
| Debian oficial Rock 5A     | [https://github.com/radxa-build/rock-5a/releases](https://github.com/radxa-build/rock-5a/releases) (buscar rock-5a_debian_*) |
| Ubuntu oficial Rock 5A     | [https://github.com/radxa-build/rock-5a/releases](https://github.com/radxa-build/rock-5a/releases) (buscar rock-5a_ubuntu_*) |
| Armbian Rock 5A            | [https://www.armbian.com/rock-5a/](https://www.armbian.com/rock-5a/)                                                         |
| DietPi Rock 5A             | [https://dietpi.com/#downloadinfo](https://dietpi.com/#downloadinfo) (buscar Rock 5A)                                        |
| Documentación Radxa        | [https://docs.radxa.com/rock5/rock5a](https://docs.radxa.com/rock5/rock5a)                                                   |


## Sistemas operativos disponibles

1. **Debian (recomendado)** - Imagen oficial de Radxa, más estable
2. **Ubuntu** - Imagen oficial de Radxa
3. **Armbian** - Comunidad activa, buen soporte
4. **DietPi** - Minimalista, ideal para servidores
5. **Android** - Disponible en descargas oficiales

## Proceso paso a paso

### 1. Descargar la imagen

- Ir a [https://github.com/radxa-build/rock-5a/releases](https://github.com/radxa-build/rock-5a/releases)
- O usar el script `01_descargar_imagen.sh`

### 2. Verificar la imagen (opcional pero recomendado)

- Verificar checksum SHA256/MD5

### 3. Identificar la microSD

- Usar `diskutil list` en macOS
- Usar el script `02_identificar_sd.sh`

### 4. Flashear la imagen

- Usar el script `03_flashear_sd.sh`
- O usar balenaEtcher (GUI): [https://etcher.balena.io/](https://etcher.balena.io/)

### 5. Verificar el flasheo

- Usar el script `04_verificar_flash.sh`

### 6. Primer arranque

- Insertar microSD en Rock 5A
- Conectar alimentación USB-C (5V/3A mínimo)
- Conectar HDMI o acceder por SSH (si la imagen lo soporta)
- Usuario/contraseña por defecto:
  - Radxa: `radxa` / `radxa`
  - Armbian: `root` / `1234` (te pide cambiar al primer login)
  - DietPi: `root` / `dietpi`

## Notas importantes

- La Rock 5A usa el SoC RK3588S
- Necesita fuente de alimentación USB-C de al menos 5V/3A
- La microSD debe ser clase 10 o superior (A1/A2 recomendado)
- Si la placa no arranca, verificar que no hay imagen en eMMC/SPI que tenga prioridad

