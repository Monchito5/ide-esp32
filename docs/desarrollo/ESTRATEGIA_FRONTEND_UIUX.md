# Estrategia de Frontend, Accesibilidad y UI/UX (v2, Flutter)

**Proyecto**: IDE ESP32  
**Alcance**: Toda la interfaz Flutter, con **prioridad máxima en el módulo Simulación** (simulador de creación y prueba de circuitos electrónicos con controladores ESP32).  
**Implementación activa en el repositorio (Corte A + F0/F1)**:
- Tokens y paleta **"Circuito"** (WCAG 2.2 AA): `core/frontend/lib/ui/temas/tokens_ide.dart` y `tema_ide.dart` (`TokensIde.oscuro`, `TokensIde.claro`, `TokensIde.altoContraste`).
- Esquema de proyecto compatible con Wokwi `diagram.json`: `shared/contratos/simulacion/diagrama.schema.json`.
- Dominio puro de Simulación (sin `dart:ui`, `dart:io` ni Flutter): `modules/simulacion/frontend/lib/dominio/` (`Diagrama`, `Parte`, `Pin`, `Cable`, `ConstructorRedes` Union-Find, `HistorialEdicion` reversible con comandos y `ReglasElectricas` de diagnóstico).
- Catálogo declarativo Corte A (4 partes: `ESP32 DevKit`, `LED`, `Resistencia`, `Pulsador`): `modules/simulacion/frontend/lib/catalogo/`.
- Lector/escritor `diagram.json` compatible con Wokwi y plantillas: `modules/simulacion/frontend/lib/formato/`.
- Estado de señales reactivo por pin (`ValueNotifier<NivelSenal>`): `modules/simulacion/frontend/lib/sesion/estado_senales.dart`.
- Lienzo interactivo con cuadrícula de `9.6 px`, cableado ortogonal, `SemanticaParte`, inspector de propiedades/pines/diagnóstico/vista textual, tabla de GPIO con cifras tabulares y terminal serie compartida (`PanelMonitorSerie`): `modules/simulacion/frontend/lib/ui/`.

## 1. Paleta "Circuito" y Tokens (`TokensIde`)

| Token | Oscuro (`#0F1419`) | Claro (`#F7F9FB`) | Alto Contraste (`#000000`) |
|---|---|---|---|
| `fondo` / `superficie` / `superficieElevada` | `#0F1419` / `#161C24` / `#1E2630` | `#F7F9FB` / `#FFFFFF` / `#EEF2F6` | `#000000` / `#0A0E14` / `#121820` |
| `bordeControl` / `anilloFoco` | `#5B6B7D` / `#FFD166` | `#7C8B9B` / `#7A4E00` | `#FFFFFF` / `#FFD166` |
| `textoPrimario` / `textoSecundario` | `#E6EDF3` / `#9FB0C0` | `#1B2430` / `#4A5A6B` | `#FFFFFF` / `#E6EDF3` |
| `primario` / `secundario` | `#38BDF8` / `#F5B942` | `#0B6FA4` / `#8A5A00` | `#58D5FF` / `#FFD166` |
| `lienzo` / `cuadricula` | `#0D1218` / `#1C2530` | `#EEF2F6` / `#D0D7DE` | `#000000` / `#263240` |
| `senalAlta (1)` / `senalBaja (0)` | `#3FB950` / `#38BDF8` | `#1A7F37` / `#0B6FA4` | `#56F06A` / `#58D5FF` |
| `senalFlotante (Z)` / `senalConflicto (!)` | `#E3B341` / `#FF7B72` | `#9A6700` / `#CF222E` | `#FFE066` / `#FF8E88` |

Regla de accesibilidad (WCAG 1.4.1): **el color nunca es el único portador de información**. El nivel lógico de cada pin se representa simultáneamente con color y símbolo textual (`1`, `0`, `Z`, `!`).
