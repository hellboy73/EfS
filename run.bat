@echo off
rem Build the cartridge and launch madsim with the monitor on its side.
d:
cd D:\GitHub\EfS
make
if errorlevel 1 (
    pause
    exit /b 1
)
madsim.exe --mix 0 --tate --gpu roms\gpu_os.bin --cpu1 roms\cpu_os.bin --cart cart.bin
