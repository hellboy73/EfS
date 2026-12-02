# =============================================================================
# Escape from Saturn — the cartridge
# =============================================================================
# Build:    make              -> cart.bin (two 8 KB banks = 16384 bytes)
# Run:      make run          -> launches madsim with the monitor on its side
# Check:    make preview      -> the headless end-to-end run + preview.png
# =============================================================================
# The sources live in src/ and the build happens HERE, at the root, because the
# cartridge is one image and the paths it needs — roms/, assets/ — hang off the
# root too. proto/ is frozen; nothing in this build reads from it.

TUNTEST ?= 0                    # 1: power on straight into the tunnel (make run-tunnel)
CART  = cart.bin

# What cl65 is HANDED. main.s pulls every module in with .include, so only
# these three are translation units.
UNITS = src/header.s src/bootstrap.s src/main.s

# What cl65 READS. Everything main.s includes, so touching any of it rebuilds.
MODULES = src/math.s src/input.s src/camera.s src/ship.s src/thrust.s \
          src/objects.s src/physics.s src/stars.s src/occlude.s src/hud.s \
          src/hud_game.s src/gameover.s src/debris.s src/radar.s \
          src/shots.s src/foes.s src/laser.s src/sfx.s src/window.s \
          src/music.s src/satn.s src/cam.s src/hiscore.s src/screens.s \
          src/overlay.s \
          src/pulsar.s src/emp.s src/shield.s src/trainer.s src/gate.s \
          src/pickup.s src/capsule.s src/sprites.s src/base.s src/empmine.s \
          src/speech.s src/tunnel.s src/tunnel_pod.s src/tunnel_art.s \
          src/tunnel_hud.s src/loader.s src/freight.s \
          src/slots.s src/mission.s src/ffield.s src/ghosts.s src/fuse.s
DATA    = src/shapes.s src/enemies.s src/levels.s src/radar_bg.s \
          src/flames.s src/arrows.s src/screens_art.s src/scroller_text.s \
          src/pickups_art.s src/capsule_art.s src/repair_art.s \
          src/brief_art.s src/brief_text.s

# The song. vgmstrip.py removes the VGM header and the GD3 tag - vgm_play does
# no header parsing, it executes commands from the address it is given - and
# emits the loop anchor as an assembler constant in a sibling .inc. Both are
# build outputs and gitignored; src/music.s takes them back out at MUSIC_ON=0.
#
# TEMPORARY: the title-theme sketch stands in for music until there is some.
TITLE_VGM = assets/vgm/efs_title_theme_sketch_rearranged10.vgm
MUSIC   = assets/vgm/title_stream.bin assets/vgm/title_stream.inc
SPEECH  = src/speech.inc
DEPS    = $(UNITS) $(MODULES) $(DATA) $(MUSIC) $(SPEECH) src/mad65.inc cart.cfg

all: $(CART)

# cart.lbl is the linker's LABEL file: every symbol at its RUN address. It is
# there for tools/preview.py, whose benches call real routines by name
# (rock_destroy, foe_kill) instead of poking the state those routines would
# have left behind - which is how a bench ends up agreeing with itself.
$(CART): $(DEPS)
	cl65 -g -t none -C cart.cfg -o $@ -Ln cart.lbl --asm-define TUNTEST=$(TUNTEST) $(UNITS)

# THE TUNNEL ALONE, for working on it: a second image that powers on straight into
# the tunnel - no intro, no title, no sector, no hunting for the gate - and flies it
# again and again (FIRE restarts it). Its own files, so the real cart.bin and
# cart.lbl are left as they were. `make run-tunnel`, or run_tunnel.bat.
tunnel.bin: $(DEPS)
	cl65 -g -t none -C cart.cfg -o $@ -Ln tunnel.lbl --asm-define TUNTEST=1 $(UNITS)

# THE FORCE FIELD'S TEST LEVEL: a third image whose new game starts in level 2,
# FORCE FIELD TEST (levels.s) - the trainer's FIRE2 on the other pad turns the
# field visible / invisible. `make run-fftest`.
fftest.bin: $(DEPS)
	cl65 -g -t none -C cart.cfg -o $@ -Ln fftest.lbl --asm-define TUNTEST=0 --asm-define FFTEST=1 $(UNITS)

run-fftest: fftest.bin
	./madsim.exe --tate --gpu roms/gpu_os.bin --cpu1 roms/cpu_os.bin --cart fftest.bin

# THE GHOSTS' TEST LEVEL: a new game starts in level 3, GHOST TEST (levels.s) -
# ghost rocks round the start and four dormant enemies ahead; the trainer's FIRE2
# on the other pad wakes them (ghosts.s). `make run-ghtest`.
ghtest.bin: $(DEPS)
	cl65 -g -t none -C cart.cfg -o $@ -Ln ghtest.lbl --asm-define TUNTEST=0 --asm-define GHTEST=1 $(UNITS)

run-ghtest: ghtest.bin
	./madsim.exe --tate --gpu roms/gpu_os.bin --cpu1 roms/cpu_os.bin --cart ghtest.bin

# THE WRECKS' TEST LEVEL: a new game starts in level 4, WRECK TEST (levels.s) - the
# human base wrecked (a segment gone, sparking), two wrecked freighters and a live
# one going by. `make run-wrtest`.
wrtest.bin: $(DEPS)
	cl65 -g -t none -C cart.cfg -o $@ -Ln wrtest.lbl --asm-define TUNTEST=0 --asm-define WRTEST=1 $(UNITS)

run-wrtest: wrtest.bin
	./madsim.exe --tate --gpu roms/gpu_os.bin --cpu1 roms/cpu_os.bin --cart wrtest.bin

# THE SIEGE'S TEST LEVEL: level 5, SIEGE TEST - three UFOs round the human base go
# for it while the ship is farther off (base.s bs_think); the ship starts to the
# south. `make run-sgtest`.
sgtest.bin: $(DEPS)
	cl65 -g -t none -C cart.cfg -o $@ -Ln sgtest.lbl --asm-define TUNTEST=0 --asm-define SGTEST=1 $(UNITS)

run-sgtest: sgtest.bin
	./madsim.exe --tate --gpu roms/gpu_os.bin --cpu1 roms/cpu_os.bin --cart sgtest.bin

# The tunnel's own bench (tools/tunnel_bench.py): seconds, on the tunnel image.
tunnel-test: tunnel.bin
	python tools/tunnel_bench.py

run-tunnel: tunnel.bin
	./madsim.exe --mix 0 --tate --gpu roms/gpu_os.bin --cpu1 roms/cpu_os.bin --cart tunnel.bin

run: $(CART)
	./madsim.exe --mix 0 --tate --gpu roms/gpu_os.bin --cpu1 roms/cpu_os.bin --cart $(CART)

# Builds the cart itself first (preview.py runs make), so this is safe to call
# on a clean tree.
preview:
	python tools/preview.py

# The voice. mkspeech.py holds the phonemes for every spoken message and writes
# them - with SPK_LO/SPK_HI - as one file, so the .inc can never disagree with the
# table that indexes it. Tracked (text, diffable) and regenerated here.
src/speech.inc: tools/mkspeech.py
	python tools/mkspeech.py

assets/vgm/%_stream.bin: assets/vgm/%.vgm tools/vgmstrip.py
	python tools/vgmstrip.py $< $@ $*

assets/vgm/title_stream.bin: $(TITLE_VGM) tools/vgmstrip.py
	python tools/vgmstrip.py $< $@ title

# The screens' pictures. The output is tracked, like radar_bg.s and arrows.s;
# this rule only keeps it in step with the PNGs.
# The placements (@X0,Y0 in portrait) and band heights (/rows) are the layout.
LOGO_PNG  = assets/png/bitmaps/MAD65_logo.png
TITLE_PNG = assets/png/bitmaps/efs_title_scr.png
# the HOF picture sits 24 px from the top: PUSH FIRE's row stays free. Its bands
# are 60 rows (5 of them) because art_step's tables are indexed by a byte: with the
# sector pictures' (BRF_TAB) behind them, 27 bands is all that fits (screens.s assert)
HOF_PNG   = assets/png/bitmaps/efs_hof.png
src/screens_art.s: $(LOGO_PNG) $(TITLE_PNG) $(HOF_PNG) tools/artgen.py tools/bggen.py
	python tools/artgen.py $@ --pin HOF=9:HOFART LOGO=$(LOGO_PNG)@22,158/128 TITLE=$(TITLE_PNG)@0,0/15 HOF=$(HOF_PNG)@0,24/60

# The SECTOR PICTURES - one before each sector, 1-1 .. 5-3 in order (screens.s
# brief_frame). tools/briefgen.py: artgen's raster and RLE, packed into banks 13..28
# (cart.cfg, BRF0..BRF15), every picture at portrait (0,16). Tracked, like
# screens_art.s. Redraw a PNG and run make.
BRIEF_PNG = $(foreach c,1 2 3 4 5,$(foreach s,1 2 3,assets/png/bitmaps/$(c)-$(s).png))             assets/png/bitmaps/efs_win.png assets/png/bitmaps/efs_failed.png   # the 16th: the WIN screen, after 5-3; the 17th: MISSION FAILED
src/brief_art.s: $(BRIEF_PNG) tools/briefgen.py tools/artgen.py tools/bggen.py
	python tools/briefgen.py $@ 13 16 BRF 0,16 $(BRIEF_PNG)

# The text typed under each sector's picture (screens.s brief_frame), from the file
# the author edits. Its records are in bank 29 (TUNART, the tunnel cockpit's bank, 3.6 KB
# of 8 used) since the 17 pictures fill banks 13..28 (the MISSION FAILED one joined them).
src/brief_text.s: docs/briefings.txt tools/brieftext.py
	python tools/brieftext.py $@ TUNART 29 $<

# The tunnel's HUD: the same tool, a second set - its bands in bank 29 (TUNART, its own),
# its tables in TUNCODE, TUN_ART_* names. The 300 x 300 cockpit is centred: portrait
# (0,50), the screen being 300 x 400. Tracked, like screens_art.s.
# The picture is the WHOLE screen (the 300x400 blank layer), so its bands rewrite the
# sector's top band and radar corner too, and the ship stands where the radar was:
# TUNSHIP_PNG's top-left at portrait (223,351) - with the 6 px black margin the PNG has,
# the 35 x 40 hull (nose up) is at (229,357), where the radar was, and inside the
# free cells 24+ of lines 44..49 (y 352..399, tunnel_hud.s) - the repair's sparks too:
# they reach 2 px below the hull, so 1 px lower and frame 24's fall off the screen.
# Edit the PNG and run make; a lit pixel off the screen stops the build.
TUNHUD_PNG  = assets/png/tunnel_hud.png
TUNSHIP_PNG = assets/png/ship_rest_h44_1x.png
TUNSHIP_AT  = 223,351
src/tunnel_art.s: $(TUNHUD_PNG) $(TUNSHIP_PNG) tools/artgen.py tools/bggen.py Makefile
	python tools/artgen.py $@ --banks 29:TUNART --code-seg TUNCODE --prefix TUN_ \
	    HUD=300x400@0,0+$(TUNHUD_PNG)@0,50+$(TUNSHIP_PNG)@$(TUNSHIP_AT)/15

# The repair effect round that ship (tunnel_hud.s tun_repair): the user's frames, each
# cut down to what it adds to TUNSHIP_PNG - one byte-wide sprite a frame, placed by the
# same TUNSHIP_AT. Tracked, like capsule_art.s. Edit a frame (or add one) and run make.
REPAIR_PNG = $(wildcard assets/png/ship/ship_anim[0-9]*.png)
src/repair_art.s: $(REPAIR_PNG) $(TUNSHIP_PNG) tools/repairgen.py tools/artgen.py tools/sprgen.py Makefile
	python tools/repairgen.py $(TUNSHIP_PNG) $(TUNSHIP_AT) assets/png/ship/ship_anim

# The pickup's sprite, every animation frame (pickup.s). Tracked, like arrows.s.
# PICKUP_SET picks the set: assets/png/<set>1.png, <set>2.png, ... as far as they go.
PICKUP_SET = bonusbox
PICKUP_PNG = $(wildcard assets/png/$(PICKUP_SET)[0-9].png)
src/pickups_art.s: $(PICKUP_PNG) tools/pickupgen.py tools/sprgen.py Makefile
	python tools/pickupgen.py $(PICKUP_SET)

# The ejected capsule's sprite (capsule.s, PROTOTYPE). Tracked, like pickups_art.s.
CAPSULE_SET = capsule
CAPSULE_PNG = $(wildcard assets/png/$(CAPSULE_SET)[0-9].png)
src/capsule_art.s: $(CAPSULE_PNG) tools/capsulegen.py tools/sprgen.py Makefile
	python tools/capsulegen.py $(CAPSULE_SET)

# ...and the .inc is a CO-PRODUCT of that same run, not a second one.
assets/vgm/%_stream.inc: assets/vgm/%_stream.bin ;

clean:
	rm -f $(CART) cart.lbl tunnel.bin tunnel.lbl *.o src/*.o assets/vgm/*_stream.bin assets/vgm/*_stream.inc    # cl65 names its intermediates <src>.<pid>.<n>.o

.PHONY: all run run-tunnel tunnel-test preview clean
