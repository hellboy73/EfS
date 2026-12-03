# Inwentura komunikatów paska (indicator bar)

Stan: 2026-12-01. Źródła: `src/hud_game.s` (ids `IM_*`, kolejka), `tools/mkspeech.py`
(które są czytane), miejsca wywołań `indicate_msg` / `indicate_urgent`.

## Zasady paska

- **Kolejka FIFO**, 4 miejsca (`IND_QMAX`); piąty komunikat jest gubiony.
- **Duplikat** (już na pasku albo już czeka) jest gubiony.
- **Czas**: 120 klatek (~2 s) dla cichego; 70 gdy ktoś czeka; **czytany** — pasek trzyma się
  do końca głosu + 25 klatek. Czytana linia blokuje następną do końca wypowiedzi.
- **Priorytet**: tylko `indicate_urgent` skacze na początek kolejki i ucina bieżący
  komunikat. Dwa wyjątki od FIFO: `ind_drop_hull` (ship.s, śmierć statku) usuwa z kolejki
  HULL BREACH / HULL CRITICAL.
- Głos: jeden kanał (PSG muzyki, chip 0), `spk_say` zastępuje wypowiedź; urgent jest
  dziś wszędzie cichy, więc nie ucina mowy.

## Tabela

| id | tekst | czytany | priorytet | skąd | uwagi |
|---|---|---|---|---|---|
| 0 IM_HULL | HULL BREACH | nie | zwykły | physics.s | usuwany przy śmierci |
| 1 IM_CRITICAL | WARNING! HULL CRITICAL | **tak** | zwykły | physics.s | usuwany przy śmierci |
| 2 IM_LEVEL | CLEAR THE SECTOR | **tak** | zwykły | gameover.s level_begin | start sektora |
| 3 IM_LIFE | SHIP LOST | **tak** | zwykły | ship.s ship_die | po ind_drop_hull, więc pierwszy |
| 4 IM_ENEMY | ENEMY DETECTED | nie | zwykły | foes.s foe_alarm | |
| 5 IM_GUN | BLASTER ARMED | nie | **URGENT** | laser.s wpn_toggle | stan, nie raport |
| 6 IM_LASER | LASER ARMED | nie | **URGENT** | laser.s wpn_toggle | |
| 7 IM_EMP_NA | EMP NOT AVAILABLE | nie | **URGENT** | emp.s | odpowiedź na przycisk |
| 8 IM_SHIELD_ON | SHIELD ENABLED | **tak** | zwykły | shield.s | |
| 9 IM_SHIELD_OFF | SHIELD OFF | **tak** | zwykły | shield.s | ostrzeżenie, 4 s do końca |
| 10 IM_GATE | EXIT GATE OPEN | **tak** | zwykły | gate.s | |
| 11 IM_LASER_GOT | LASER ACQUIRED | **tak** | zwykły | pickup.s | |
| 12 IM_EMP_GOT | EMP ACQUIRED | **tak** | zwykły | pickup.s | |
| 13 IM_EMP_RDY | EMP AVAILABLE | **tak** | zwykły | emp.s emp_ready | |
| 14 IM_GOAL1 | BREAK BIGGEST ROCKS | **tak** | zwykły | gameover.s | tylko sektor demo, po IM_LEVEL |
| 15 IM_GOAL2 | DEFEAT ALL ENEMIES | **tak** | zwykły | gameover.s | j.w. |
| 16 IM_PILOT_OK | PILOT RESCUED | **tak** | zwykły | tunnel_hud.s | tunel |
| 17 IM_PILOT_LOST | PILOT LOST IN SPACE | **tak** | zwykły | tunnel.s | tunel |
| 18 IM_TUN_GUN | BLASTER DISABLED | **tak** | zwykły | tunnel_hud.s | start tunelu, 1. rozkaz |
| 19-22 IM_TUN_POD1-4 | RESCUE THE LIFEPOD / RESCUE 2-4 LIFEPODS | **tak** | zwykły | tunnel_hud.s | wg liczby; brak, gdy nie stracono statku |
| 23 IM_TUN_ROCKS | AVOID THE ROCKS | **tak** | zwykły | tunnel_hud.s | |
| 24 IM_TUN_DUST | COLLECT SATURNIUM DUST | **tak** | zwykły | tunnel_hud.s | |
| 25 IM_TUN_CLEAN | CLEAN RUN BONUS | **tak** | zwykły | tunnel_hud.s | tylko rush |
| 26 IM_EXTRA | EXTRA SHIP BONUS | **tak** | zwykły | hud_game.s score_add | 20 000 pkt |
| 27 IM_NO_SATN | NOT ENOUGH SATURNIUM | nie | **URGENT** | satn.s satn_teleport | nowy, 2026-12-01 |
| 72 IM_TASK | TASK COMPLETED | **tak** | zwykły | mission.s ms_fin | krok bez własnego komunikatu końcowego, nie ostatni; 1 s później następny cel |
| 73 IM_MISSION | MISSION ACCOMPLISHED | **tak** | zwykły | mission.s ms_fin | ostatni krok obu torów; 1 s później EXIT GATE OPEN |

Razem 28 id (IM_COUNT): 22 czytane, 6 cichych (HULL, ENEMY, GUN, LASER, EMP_NA, NO_SATN).
Urgent: GUN, LASER, EMP_NA, NO_SATN — wszystkie ciche i wszystkie to odpowiedź na
przycisk gracza.

## Obserwacje

- Wszystkie 4 urgenty są ciche; gdyby któryś dostał głos, `spk_say` utnie trwającą wypowiedź
  (dziś nie zachodzi).
- IM_ENEMY i IM_HULL są ciche, a to komunikaty "zdarzeniowe" — pasek i tak je pokazuje;
  tylko HULL CRITICAL jest czytany, bo wymaga reakcji w sekundach.
- **Laser bez Saturnium** nie odmawia po cichu: laser.s `wpn_trigger` sam wraca do blastera
  (komunikat BLASTER ARMED + dźwięk przełączenia), a ta sama klatka FIRE jest strzałem.
  Osobny komunikat nie jest potrzebny.
- Poza paskiem są jeszcze teksty stałe (etykiety HUD: SHIPS/LEVEL/SCORE, baner GAME OVER,
  pomoc `TXT_H2` w hud.s, teksty odpraw `docs/briefings.txt`) — nie należą do kolejki
  i nie są czytane.
