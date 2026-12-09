# Ruta de actualizaciones · Lineage II Survivors (High Five)

## ✅ Terminado
- ✅ **0.1 · Núcleo survivor**: Human Fighter, aldea, equipo, cacería de 10 min, jefes, bendiciones al subir de nivel.
- ✅ **0.2 · Recursos del cliente**: iconos, sonidos y música reales; actualizador desde la app; Releases automáticas.
- ✅ **0.3 · Datos reales**: 103 clases con stats y fórmulas de L2, árboles de skills, pasivas reales, ~950 armas/armaduras NG/D/B/S, monstruos reales, XP x1.
- ✅ **0.4 · Mundo real y cámaras**:
  - ✅ Suelo real de cada zona (máscaras de terreno + texturas del cliente), mar en la Isla Parlante.
  - ✅ Mapa del mundo de Aden para elegir zona.
  - ✅ Nueva zona: Ruins of Agony (Lv 15–25) con raids Zombie Lord Ferkel y Zombie Lord Crowl.
  - ✅ 6 modos de cámara con botón: Centrada, Suave, Adelantada, Cerca, Lejos, Inclinada.
  - ✅ Firma fija del APK: se actualiza sin desinstalar.

- ✅ **0.5 · Gráficos reales**:
  - ✅ Monstruos de las dos zonas renderizados desde sus modelos 3D y animaciones reales (quieto, correr, atacar, morir) en 8 direcciones.
  - ✅ Human Fighter real con su armadura puesta (NG ligera/pesada, D ligera/pesada) y animaciones por tipo de arma (espada, dos manos, lanza, arco, puños), con el arma en la mano.
  - ✅ Efectos de golpes, críticos, skills, buffs y subida de nivel con texturas del cliente.

## ⏳ Pendiente (en orden)
- ⬜ **0.5.x · Pendientes de gráficos**: modelo propio de Zombie Lord Crowl (usa el de zombi por ahora), aspecto exacto de cada arma y armadura (ahora una representativa por tipo/grado), aspectos B y S.
- ⬜ **0.5.1 · Mapas completos**:
  - Límites reales de cada zona y zonas no caminables (acantilados) según el mapa de alturas del cliente.
  - Relieve: sombreado por la altura real del terreno.
  - Objetos del mundo (árboles, rocas, ruinas, casas) renderizados desde sus modelos 3D y colocados como en el juego original (necesita `StaticMeshes` y `MAPS`).
  - Colisión con muros, rocas grandes y edificios.
- ⬜ **0.5.2 · Interfaz original de L2** (texturas reales de L2UI del cliente):
  - Ventana de estado con CP/HP/MP como la del juego y **barra de atajos de skills** (F1-F12) con sus iconos, recargas y MP.
  - Ventana de objetivo (nombre, nivel y vida del monstruo o jefe), iconos de buffs con su tiempo y chat de mensajes del sistema.
  - Minimapa (radar) de la zona.
  - Ventanas de inventario, skills y personaje con el estilo del cliente.
- ⬜ **0.6 · Economía y XP por dificultad**:
  - XP (y adena) multiplicada según la dificultad de cada mapa: zonas de más nivel dan más experiencia, y un bono extra si cazas en una zona por encima de tu nivel. El multiplicador se ve en el mapa de Aden. En el Modo Infinito el multiplicador sube con cada oleada.
  - **Buffer de pago con la lógica real de L2**: cada buff con sus niveles reales (Might Lv1-3, Haste Lv1-2…), que se desbloquean según tu nivel; duran **60 minutos de juego** y **se pierden al morir**. Más adelante, con subclases, el personaje podrá buffearse solo.
  - Buffs de Newbie Helper gratis para personajes de nivel bajo.
  - Tienda (pociones, Soulshots, Spiritshots), herrero de enchant (+3 seguro, rotura y cristales, brillo del arma).
  - **Hierbas** que sueltan los monstruos (Herb of Life, Mana, Power, Alacrity, Critical…) como power-ups temporales, con sus drops reales.
  - **Vitalidad** (sistema de High Five): bono de XP que se gasta cazando y se recupera descansando en la aldea.
- ⬜ **0.7 · 1ª profesión (Lv 20)**: quest del maestro de clase; Warrior, Human Knight, Rogue.
  - **SP y maestro de skills**: las skills se aprenden pagando SP y adena, como en L2.
  - **Tatuajes (Henna)**: dyes de STR/DEX/CON/INT/WIT/MEN para ajustar stats.
- ⬜ **0.8 · Todas las razas**: Mystic humano, Elfos, Elfos Oscuros, Orcos, Enanos, Kamael, con su aldea.
- ⬜ **0.9 · 2ª profesión (Lv 40)**: Cruma Tower, Dragon Valley; quests repetibles.
  - **Kamaloka**: instancias de caza por nivel (perfectas para el survivor).
  - **Ciclo día/noche**: monstruos que solo salen de noche y bonos nocturnos.
- ⬜ **1.0 · 3ª profesión (Lv 76)**: raid bosses (Queen Ant, Core, Orfen, Baium…), balance.
  - **Enchant de skills** (+1 a +30, rutas de poder, costo o duración).
- ⬜ **1.1 · Bonos de set**: sets completos con su bono (Brigandine, Doom, Dark Crystal, Draconic, Vesper…), joyas épicas.
- ⬜ **1.2 · Soul Crystals y Special Abilities**; armas S84 (Vesper, Elegia).
  - **Talismanes y capas** de High Five (más pasivas para el build).
- ⬜ **1.3 · Enanos artesanos**: Spoil y Crafting con recetas reales.
  - **Pesca** como minijuego en la aldea (cebos, cofres y recompensas).
- ⬜ **1.4 · Mascotas y transformaciones**: lobo, Strider y Hatchlings que pelean a tu lado; transformaciones de High Five como poder temporal; Wyvern.
- ⬜ **1.5 · Subclase, Noblesse y Clan**:
  - Subclase y quest de Noblesse (Blessing of Noblesse).
  - **Clan**: subir el nivel del clan y aprender sus **habilidades de clan** (pasivas reales); Clan Hall con sus buffs.
- ⬜ **1.6 · Augmentation y atributos** (fuego, agua, viento, tierra, sagrado, oscuro).
- ⬜ **1.7 · Seven Signs y mazmorras**: Catacumbas y Necrópolis por oleadas, Ancient Adena, Dimensional Rift y Four Sepulchers.
- ⬜ **1.8 · Olympiad y Héroes (Coliseo)**:
  - **Semana de Olympiad**: duelos en el Coliseo contra rivales de la máquina toda la semana (puntos por victoria).
  - **Raid bosses diarios**: un raid distinto cada día; vencerlos suma puntos de Héroe.
  - Al cerrar la semana, si cumpliste (puntos de Olympiad + raids diarios), ganas el **rango de Héroe** durante la semana siguiente:
    - El **brillo/aura de Héroe** alrededor del personaje (con la textura real del cliente).
    - **Skills de Héroe** y acceso a las **armas de Héroe** reales.
  - Si la semana siguiente no lo defiendes, se pierde el rango (como en L2).
  - **Armas malditas** (Zariche y Akamanah) como evento raro: drop muy poco común que te transforma con su aspecto y skills reales, y sube de etapa con cada kill.
    - Sin guardias persiguiéndote ni karma. A cambio, el arma dura un tiempo limitado y se va si dejas de matar, como en L2.
- ⬜ **1.9 · Asedios**: defender o tomar castillos y fortalezas contra oleadas.
- ⬜ **2.0 · Jefes épicos y Gracia**: Antharas, Valakas, Frintezza y Freya; Hellbound, Seed of Destruction y Seed of Infinity.
- ⬜ **2.1 · Modo Infinito con subclases acumulativas** (inspirado en el server "La Zona"):
  - Dificultad sin límite; récord por oleada.
  - Al llegar a **Lv 76** eliges otra clase y vuelves a **Lv 40**; hasta **18 clases**.
  - Se acumulan sobre todo las **pasivas y auto-buffs/toggles** de cada clase.
  - **Barras de skills**: ataque 6 + 2, defensivas 6, buffs 6 (opcional). Las pasivas no ocupan espacio.
  - Equipo, buffs comprados y enchants se conservan entre clases.

## Siempre
- Lista de lo que falta tras cada versión.
- Opción de agregarlo al launcher de ports.
