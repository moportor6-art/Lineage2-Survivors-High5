# Lineage II Survivors · High Five

Fangame sin fines de lucro: Lineage II (crónica High Five) + Vampire Survivors.
Godot 4.3 · Android y Windows.

## Descargar
Cada push a `main` compila el juego en **Actions → "Compilar APK y EXE"**.
Entra a la última ejecución y baja `L2Survivors-android` (APK) o `L2Survivors-windows` (EXE).

## v0.1
- Creación de personaje (Human Fighter jugable; las demás razas llegan después).
- Aldea hub con ficha de personaje, equipo e inventario (vender objetos por adena).
- Cacería de 10 min en la Isla Parlante: oleadas, Orc Captain (min 5) y Werewolf Chieftain (min 10).
- Nivel y XP permanentes (penalización de muerte de XP estilo L2).
- MP real, ataque automático en arco y skills automáticas: Power Strike, Mortal Blow, Wild Sweep.
- Pasivas Weapon/Armor Mastery, pociones automáticas.
- Bendiciones al subir de nivel durante la cacería.
- Drops de adena y equipo NG / grado D (D usable desde Lv 20).
- Joystick táctil (izquierda) y WASD/flechas en PC.

## Datos reales (v0.3)
`tools/build_data.py` genera `data/gen/*.json` desde el datapack L2J Mobius High Five y copia los iconos del cliente.
Stats con las fórmulas de L2 (STR/CON/DEX, nivel, equipo por partes), pasivas reales y monstruos escalados al nivel del jugador.

## Hoja de ruta
Ver `ROADMAP.md`.

## Hoja de ruta (inicial)
- 0.2: Buffer de pago con buffs permanentes por nivel, herrero de enchant, tienda (pociones, Soulshots).
- 0.3: Maestro de clase y 1ª profesión (Lv 20) con su quest.
- Después: más razas, grados B y S, más zonas, quests repetibles, 2ª y 3ª profesión.

## Datos
Todo el contenido está en `data/*.json` (clases, skills, monstruos, items, zonas).

Lineage II es marca registrada de NCSoft. Este proyecto no está afiliado a NCSoft.
