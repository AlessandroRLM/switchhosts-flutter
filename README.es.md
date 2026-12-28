# SwitchHosts (Flutter)

[English](README.md) | Español

Este repositorio contiene un port experimental y no oficial de SwitchHosts `v4.3.0` a Flutter para escritorio en Linux. El fork se mantiene de forma independiente bajo licencia Apache-2.0 y no tiene afiliación con `oldj`.

SwitchHosts (Flutter) evalúa una alternativa práctica frente a la dicotomía entre Electron y Rust en aplicaciones de escritorio, porque conserva intacto el comportamiento de `v4.3.0` mientras compila a un único proceso nativo AOT con Dart 3 y Flutter.

## Benchmarks: Electron vs Tauri 2 vs Flutter

Todas las mediciones se ejecutaron en el mismo hardware Linux `x86_64` (kernel `7.3.8-1-cachyos`, `AMD Ryzen 5 4600H`, Hyprland) y sobre conjuntos de datos idénticos. Las cifras de memoria suman `/proc/<pid>/smaps_rollup` en todos los procesos del process tree completo, lo que incluye los subprocesos de Chromium en Electron y tanto `WebKitWebProcess` como `WebKitNetworkProcess` en Tauri 2.

![Comparación de RAM en idle sobre el process tree completo entre Electron v4.3.0, Tauri 2 v5.0.0-beta.22, Flutter Fase 1 y Flutter Fase 2](port/benchmarks/charts/es/memory-footprint.png)

![Comparación de latencia de cold boot y tamaño del bundle Linux extraído](port/benchmarks/charts/es/boot-and-bundle.png)

| Objetivo | Procesos | Cold boot en idle | PSS en idle | `Private_Dirty` en idle | `Private_Dirty` con 50k hosts | Bundle (comprimido) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Electron `v4.3.0` | 8 | 883.2 ms | 430.1 MB | 206.9 MB | 211.1 MB | 292.5 MB (86.1 MB) |
| Tauri 2 `v5.0.0-beta.22` | 3 | 252.4 ms | 283.9 MB | 185.8 MB | 191.3 MB | 236.2 MB (73.5 MB)\* |
| Flutter Fase 1 (1:1) | 1 | 264.2 ms | 171.3 MB | 60.1 MB | 69.9 MB | 24.7 MB (10.1 MB) |
| **Flutter Fase 2 (Opt)** | **1** | **283.7 ms** | **175.2 MB** | **57.0 MB** | **66.5 MB** | **23.3 MB (9.5 MB)** |

\* El AppImage de Tauri en Linux incluye WebKitGTK empaquetado (236.2 MB extraído y 73.5 MB comprimido), mientras que su binario `.deb` enlazado al WebKit del sistema pesa 8.8 MB. El archivo `libapp.so` de Flutter Fase 2 ocupa 5.7 MB.

Los resultados crudos y el script reproducible del benchmark están disponibles en [port/benchmarks/REPORT.md](port/benchmarks/REPORT.md), [port/benchmarks/results.json](port/benchmarks/results.json) y [port/benchmarks/run_bench.py](port/benchmarks/run_bench.py).

## Mejoras de Fase 2 guiadas por profiling

Antes de modificar código en Fase 2 se perfiló `/proc/<pid>/smaps`, el heap del Dart VM Service (`~8 MB` de objetos vivos de Dart) y micro-benchmarks compilados en AOT, de modo que cada cambio respondió a un cuello de botella medido y la semántica de persistencia en `lib/src/data/` permaneció intacta.

![Latencia de Fase 1 frente a Fase 2 en cargas Dart AOT de 50,000 líneas y en la API HTTP local](port/benchmarks/charts/es/phase2-compute.png)

## Qué incluye este port

- El flujo completo de `v4.3.0` cubre hosts locales, remotos, de grupo y carpetas, syntax highlighting, alternado de comentarios, Find and Replace global, papelera, historial de snapshots, importación y exportación de respaldos y los 9 idiomas originales.
- La aplicación al sistema y la automatización soportan los modos de escritura `append` y `overwrite`, elevación en Linux mediante `pkexec`, comandos de shell posteriores a la aplicación con historial, API HTTP local en el puerto `50761` y controles de bandeja nativos con `libayatana-appindicator3`.
- En la primera ejecución la migración lee automáticamente los datos heredados de PotDb en `~/.SwitchHosts` cuando todavía no existe un manifiesto JSON.
- El stack de runtime se limita a 2 dependencias de UI (`material_ui` y `re_editor`), manejo de estado con `ChangeNotifier` e `InheritedNotifier`, y method channels nativos sobre GTK3 en `linux/runner/my_application.cc`.
- La verificación de paridad reúne 68 casos deterministas del differential oracle de `v4.3.0` en `port/oracle/`, 267 pruebas aleatorizadas y 4 recorridos de escritorio sobre el binario compilado en `integration_test/`, documentados en [port/MAP.md](port/MAP.md).

## Compilación y ejecución en Linux

Para compilar el proyecto se requieren Flutter 3.50 o superior (Dart 3.14+), `clang`, `cmake`, `ninja`, las cabeceras de GTK3 y las cabeceras de `libayatana-appindicator3`.

```bash
flutter pub get
flutter analyze
flutter test --test-randomize-ordering-seed=random
flutter build linux --release --split-debug-info=build/debug-info
```

El binario compilado se ejecuta desde `build/linux/x64/release/bundle/switchhosts_flutter`.

Para probar la aplicación sin modificar `~/.SwitchHosts` ni `/etc/hosts`, conviene pasar rutas aisladas mediante variables de entorno antes de lanzar el binario:

```bash
SWITCHHOSTS_DATA_DIR=/tmp/swh-test/data \
SWITCHHOSTS_SYSTEM_HOSTS_PATH=/tmp/swh-test/hosts \
./build/linux/x64/release/bundle/switchhosts_flutter
```

## Límites actuales

- Solo la plataforma Linux `x86_64` ha sido compilada, perfilada y verificada.
- Los runners, los canales de bandeja del sistema y los flujos de escritura con privilegios para macOS y Windows no están implementados.
- La bandeja del sistema en Linux utiliza un menú nativo con casillas de `libayatana-appindicator3` en lugar de una miniventana emergente.

## Licencia

Apache-2.0. El proyecto conserva el archivo [LICENSE](LICENSE) original (`Copyright 2011-2025 oldj`) procedente de [oldj/SwitchHosts](https://github.com/oldj/SwitchHosts).
