# levels_missions.md — the missions of the fifteen sectors

Uporządkowana wersja `levels_missions.html` (użytkownik, 2026-11-30) z
odpowiedziami z 2026-11-30. To jest **specyfikacja silnika skryptów misji**
(open_questions F10): każdy wiersz poniżej ma się dać zapisać jako krok skryptu w
`levels.s`. Komunikaty w cudzysłowie są robocze ("lub podobny").

## Jak czytać

- **Tor A** – cel główny sektora. **Tor B** – łańcuch samouczka / fabuły, biegnie
  równolegle. **Brama otwiera się, gdy oba tory są skończone** (sektor z jednym
  torem: gdy ten jest skończony). Brama nie jest więc krokiem skryptu.
- **Krok** = *warunek* + *komunikat celu* + *po wykonaniu*.
  - *Komunikat celu* wchodzi na pasek, gdy krok się zaczyna, i **wraca co minutę**,
    dopóki krok nie jest wykonany. Przypomnienia dwóch torów są rozsunięte o 30 s.
  - *Po wykonaniu* – komunikat i/lub akcja; potem tor przechodzi do następnego
    kroku ("nowy cel i jego komunikat").
- "Skały 0..k" = klasy rozmiaru 0..k puste (0 = 192-ki), jak dzisiejszy `MS_ROCKS`.
  "Dwie największe klasy" = skały 0..1.
- "Wszyscy wrogowie" = żaden żywy **i żaden jeszcze nieobudzony** (ghosty
  uśpione się liczą – inaczej 2-2 otworzy bramę za wcześnie).

---

## Rozdział 1

### 1-1 (inner) — tylko tor A
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | skały 0..1 | "DESTROY BIGGEST ROCKS" | — |

### 1-2 (inner)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | skały 0..1 | "DESTROY BIGGEST ROCKS" | — |
| B | 1 | Saturnium ≥ koszt skoku (`SATN_TP_COST`) | "BREAK SMALL ROCKS FOR SATURNIUM" | "TELEPORT AVAILABLE" |
| B | 2 | wykonany skok teleportem | "DOUBLE CLICK 2ND FIRE TO TELEPORT" | — |

### 1-3 (outer)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | skały 0..1 (ghost rocks wliczone) | "DESTROY BIGGEST ROCKS" | — |
| B | 1 | ghost rock odkryty (trafiony lub zderzony – zostaje widoczny na stałe) | "FIND THE ANOMALY" | "ANOMALY FOUND" |
| B | 2 | wszystkie ghost rocks rozbite | "DESTROY GHOST ROCKS FOR SAMPLES" | — |

## Rozdział 2

### 2-1 (void)
Pierwsi wrogowie to **pająki na dużych skałach wewnątrz pola** – słabo się bronią.
Misja nie wymaga ich zabicia, ale wymusza ich aktywowanie, bo siedzą na skałach
klas 0..1 (2026-11-30).

| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | skały 0..1 | "DESTROY BIGGEST ROCKS" | — |
| B | 1 | pole siłowe dotknięte (zderzenie albo pocisk) | "EXPLORE THE AREA" | — |
| B | 2 | statek wewnątrz pola | "TELEPORT TO PENETRATE THE FORCE FIELD" | — |
| B | 3 | wieża zobaczona (na ekranie) | "FIND THE ALIEN TOWER" | "ALIEN TOWER LOCATED"; **obudź jedno UFO w okolicy wyjścia** (zabijać go nie trzeba) |

### 2-2 (outer)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |
| B | 1 | laser zdobyty (pierwszy pulsar zabity, znajdźka podjęta) | "DESTROY A PULSAR, TAKE ITS LASER" | ("LASER ACQUIRED" mówi już `pickup.s`) |
| B | 2 | pierwszy strzał laserem | "USE 2ND FIRE TO ACTIVATE LASER WEAPON" | — |

Uwaga: wrogowie przychodzą falami albo każdy zabity jest uzupełniany – tutaj przez
budzenie ghostów w miarę zabijania innych (patrz *Poza silnikiem*, 1).

### 2-3 (inner)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | skały 0..1 | "DESTROY BIGGEST ROCKS" | — |
| B | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |
| B | 2 | statek blisko bazy | "REPORT TO BASE" | **znajdźka wylatuje ze statku i leci do bazy**, znika w jej środku; "REPORT DELIVERED" |

Sygnał SOS kapsuły (wstęp do 3-1/3-2) jest na grafice między sektorami, nie w
skrypcie (2026-11-30).

## Rozdział 3

### 3-1 (outer)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |
| B | 1 | EMP zdobyte (pierwsza mina zniszczona, znajdźka podjęta) | "DESTROY A MINE, TAKE ITS EMP" | ("EMP ACQUIRED" mówi już `pickup.s`) |
| B | 2 | pierwsze użycie EMP (trafienie wroga niepotrzebne) | "PRESS BOTH FIRE BUTTONS FOR EMP" | — |

### 3-2 (void)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |
| B | 1 | wieża wyłączona przez EMP (choć chwilowo) | "USE EMP TO DISABLE THE TOWER" | **znajdźka-kapsuła wylatuje z wieży i leci do statku** |
| B | 2 | kapsuła dotarła (automatycznie) | — | "PILOTS RESCUED"; życia brakujące do 3, minimum jedno |

### 3-3 (outer)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |

## Rozdział 4

### 4-1 (inner)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND THE BASE, DESTROY ALL ENEMIES" | — |

Baza jest tu nieśmiertelna (jej zniszczenie dzieje się "poza ekranem", gdy jesteśmy
w innej strefie). UFO atakujące bazę – **zbudowane 2026-11-30** (`BASE_ON` 3,
"Under siege", `design_technical.md` 57). **W tym sektorze nie stawiamy
transporterów** (użytkownik, 2026-11-30): celem UFO może być tylko baza.

### 4-2 (outer)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |

### 4-3 (void)
Duże klasy (0..2) stoją **tylko wewnątrz pola**, rozsypka ma same małe – więc
"skały wewnątrz pola" to zwykły warunek klas, bez liczenia, co leży w kole
(decyzja 2026-11-30, projekt poziomu).

| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |
| B | 1 | skały 0..2 | "CLEAR BIG ROCKS INSIDE THE FIELD" | — |
| B | 2 | wieża wyłączona przez EMP | "USE EMP TO DISABLE THE TOWER" | "TOWER DEFENCE DISABLED" |
| B | 3 | wieża zniszczona | "DESTROY THE TOWER TO GET THE DATA" | **znajdźka-sześcian wylatuje z wieży i leci do statku** |
| B | 4 | dane dotarły (automatycznie) | — | "ALIEN DATA PICKED UP" |

## Rozdział 5

### 5-1 (outer)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |

### 5-2 (inner) — jeden tor
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | statek blisko bazy | "REPORT TO BASE" | **obudź pierwszych uśpionych obcych** |
| A | 2 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |

### 5-3 (outer)
| tor | krok | warunek | komunikat celu | po wykonaniu |
|---|---|---|---|---|
| A | 1 | wszyscy wrogowie | "DEFEND YOURSELF, DESTROY ALL ENEMIES" | — |

---

## Co z tego wynika dla silnika

**Warunki** (15):

| warunek | skąd | sektory |
|---|---|---|
| skały 0..k | liczone – dzisiejszy `gate_check` | 1-1..2-1, 2-3, 4-3 |
| wszyscy wrogowie (z uśpionymi) | liczone – `gate_check` + licznik ghostów | 2-2..5-3 |
| Saturnium ≥ koszt skoku | bajt `SATN` | 1-2 |
| laser zdobyty | bajt `LSRHAVE` | 2-2 |
| EMP zdobyte | bajt `EMPHAVE` | 3-1 |
| statek wewnątrz pola | bajt w `ffield.s` (do sprawdzenia) | 2-1 |
| wieża wyłączona / zniszczona | bajt stanu wieży (do sprawdzenia) | 3-2, 4-3 |
| znajdźka dotarła | bajt lub bit zdarzenia | 3-2, 4-3 |
| skok wykonany | **bit zdarzenia** (haczyk w `satn_teleport`) | 1-2 |
| ghost rock odkryty | **bit zdarzenia** (`ghosts.s`) | 1-3 |
| wszystkie ghost rocks rozbite | licznik w `ghosts.s` (do sprawdzenia) | 1-3 |
| pole dotknięte | **bit zdarzenia** (`ffield.s`) | 2-1 |
| wieża zobaczona | **bit zdarzenia** (`ffield.s`, rysowanie) | 2-1 |
| pierwszy strzał laserem / EMP | **bity zdarzeń** (`laser.s`, `emp.s`) | 2-2, 3-1 |
| statek blisko bazy | **bit zdarzenia** (`base.s`) | 2-3, 5-2 |

Bity zdarzeń: 7 (skok, ghost odkryty, pole, wieża zobaczona, laser, EMP, baza) –
**jeden bajt**, haczyk ~5 B każdy.

**Akcje:** komunikat (`indicate_msg`); obudź grupę uśpionych (`gh_wake` z grupą –
2-1 jedno UFO, 5-2 pierwsza grupa); wypuść znajdźkę z punktu do celu (2-3, 3-2,
4-3); odzyskaj pilotów (3-2). Brama otwiera się sama, gdy tory są skończone.

**Pamięć:** 2 tory × (warunek 4 B + wskaźnik 2 B + komunikat 1 B + licznik minuty
1 B) + bajt zdarzeń + dzielnik sekund ≈ 18–20 B RAM. Skrypt w banku 8, czytany
krok po kroku.

**Nowe komunikaty:** ~16 (każdy: wiersz `IND_LO/HI` + `mkspeech.py`, bank 9 –
ROM, nie RAM). Wspólne powtarzają się: "DESTROY BIGGEST ROCKS" i "DEFEND
YOURSELF, DESTROY ALL ENEMIES" (`IM_GOAL1/2` dziś mówią to samo inaczej).

## Poza silnikiem

1. **Fale / uzupełnianie zabitych.** W strefie 2 – budzenie ghostów w miarę
   zabijania innych. W strefach 1 i 3 – zdefiniowane ghosty, których silnik nie
   pokazuje od początku; obudzony (albo pojawiający się) wróg wydaje dźwięk
   teleportu, jak skaczący pulsar. **Problem:** kod ghostów to lokator slotów
   strefy 2, więc w strefach 1 i 3 go nie ma. Reguła "budź następnego, gdy któryś
   zginie" – raczej parametr sektora w `ghosts.s` niż krok skryptu.
   **ZBUDOWANE 2026-11-30 – rezerwa (`design_technical.md` 55):** uśpione UFO i
   pulsary czekają w ROM-ie (w strefie 2 pierwsze 4 jako ghosty), `FCAP` per
   sektor; gdy żywych jest mniej niż `FCAP`, co ok. sekundę budzi się jeden, z
   dźwiękiem teleportu, w slocie zabitego. Pająki i miny nigdy nie czekają –
   liczą się do pułapu. Skrypt misji (A_WAKE) dostanie to samo budzenie.
2. **UFO atakujące bazę (4-1)**, gdy jest bliżej niż statek – **ZBUDOWANE
   2026-11-30** (`design_technical.md` 57). Bez transporterów: w 4-1 ich nie ma.
3. **Znajdźki widoczne w locie** (raport, kapsuła, dane) – preferowane
   (2026-11-30), jeśli się zmieszczą. Dziś znajdźka to pyłek Saturnium z innym
   tagiem (`pickup.s`): rodzi się w miejscu zabicia i jest ściągana **zawsze do
   statku**. Potrzeba: źródło i cel jako parametry (raport leci *od* statku *do*
   bazy).
   **Kształty są dwa (2026-11-30): kapsuła i sześcian** – wszystko, co nie jest
   kapsułą, jest sześcianem (laser, tarcza, EMP, raport, dane). Propozycja: trzy
   nowe znajdźki to **jeden** nowy rodzaj tagu, "misyjna" (wolna czwarta wartość
   z 2 bitów rodzaju), z bitem kształtu kapsuła/sześcian; jej dotarcie ustawia
   bit zdarzenia, a resztę (PILOTS RESCUED, życia, ALIEN DATA PICKED UP) robi
   skrypt.

## Długość komunikatów

Pasek ma **37 znaków** (`HUD_COLS`). Za długie w tabeli użytkownika i skrócone
wyżej (propozycje):

| było | znaków | propozycja | znaków |
|---|---|---|---|
| BREAK SMALLEST ROCKS TO COLLECT SATURNIUM | 41 | BREAK SMALL ROCKS FOR SATURNIUM | 31 |
| DESTROY GHOST ROCKS TO COLLECT THE SAMPLES | 42 | DESTROY GHOST ROCKS FOR SAMPLES | 31 |
| FIND ENEMY AND USE BOTH FIRE BUTTONS TO ACTIVATE EMP | 52 | PRESS BOTH FIRE BUTTONS FOR EMP | 31 |
| DESTROY BIGGEST ROCKS INSIDE THE FORCE FIELD | 44 | CLEAR BIG ROCKS INSIDE THE FIELD | 32 |

Na styk (37): TELEPORT TO PENETRATE THE FORCE FIELD, USE 2ND FIRE TO ACTIVATE
LASER WEAPON, DEFEND THE BASE, DESTROY ALL ENEMIES.

## Stan (2026-12-01)

Zbudowane w `mission.s`: tor B w 1-2, 1-3, 2-1, 2-2, 2-3, 3-1, 3-2, 4-3, 5-2.
Odstępstwa od tabel:

- **2-1, "wieża zobaczona"** = środek wieży na framebufferze w 0..511 px w obie
  strony (`tw_seen`, run area; w `FFWALL` został tylko `jsr`). "Statek wewnątrz
  pola" = kwadrat 44 strony wpisany w koło pola.
- **Budzenie** to akcja `MA_CAP+n`: ustawia pułap rezerwy `FCAP` na n. Sektor
  trzymany na `FCAP 0` (2-1, 5-2) zaczyna wtedy budzić uśpionych. 2-1: pułap 8
  (UFO przy wyjściu), 5-2: pułap 10 (6 min + obcy).
- **5-2** ma dwa tory, nie jeden: A "DEFEAT ALL ENEMIES" od startu (miny już są),
  B "REPORT TO BASE" → budzenie. Brama nadal czeka na wszystkich.
- **1-3, "ghost rock odkryty"** = któryś żywy ghost rock trafiony lub zderzony,
  albo żadnego już nie ma (skan slotów, `ms_ghost`).
- **Rezerwa budzi z kolejki:** tyknięcie (co 64 klatki), które znajdzie miejsce,
  tylko zapisuje budzenie, następne je wykonuje – nowy wróg 1–2 s po zabiciu,
  potem co sekundę.

- **Start sektora:** "CLEAR THE SECTOR" i cel toru A to jeden komunikat w dwóch
  częściach – idą do kolejki razem (`lb_hud` → `ms_ann`), nic nie wchodzi między
  nie; cel toru B przychodzi po nich.
- **3-2:** znajdźka z wieży leci jako kapsuła (`MA_POD`, sprite z `capsule.s`,
  tempo klatek znajdźek); 4-3 – sześcian.
- **4-1:** tor A ma własny rekord, "DEFEND THE BASE, DESTROY ALL ENEMIES"; po
  wykonaniu "BASE SECURED", potem "EXIT GATE OPEN".
- **Znajdźki misyjne** (`SPT_FIND`) lecą w świecie, nie względem statku –
  prędkość statku nie skraca ich lotu (`satn.s` `do_satn`).
- **Kamera** traktuje wieżę albo bazę jak cel, gdy nie ma wroga, a statek jest
  w 32 stronach (512 px przy 1:1) od niej: oddala się, żeby ją pokazać, bez
  strzałki (`cam.s` `cam_tower`, `CAM_TWR`). Transportery nie.

- **2-3, raport:** przy bazie (`MC_NEAR 12`) znajdźka-sześcian wylatuje ze
  statku (`MA_REPORT`), leci w świecie do środka bazy (`pk_aim`, `EV_BASE`), a
  jej dotarcie (`EV_FIND`) mówi "REPORT DELIVERED".

- **Radar** pokazuje zawsze wszystkich wrogów i skały, których wymaga cała
  misja: klasy toru A (`gate_load`) poszerzone o kroki toru B na skałach
  (`ms_load`) – w 4-3 więc 192, 128 i 64, te same, które liczy EMP wieży.
  Bezpiecznik radaru może nadal część wyciąć.

Silnik misji ma wszystko z tabel powyżej.

## Otwarte

- 2-1: czy duże skały (0..1) są tylko wewnątrz pola (te z pająkami), czy też na
  zewnątrz; i czy w polu jest dość Saturnium na skok z powrotem (sprawdzenie
  projektu poziomu, jak 3-2).
