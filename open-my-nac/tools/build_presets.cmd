@echo off
rem Build the three fleet-preset app bins. Run from the repo root with the
rem ESP-IDF environment loaded. Output: out\presets\open-my-nac{,-aio2,-wave1}.bin
if not exist out\presets mkdir out\presets
set NAC_PRESET=2
call :build open-my-nac.bin || goto :err
set NAC_PRESET=0
call :build open-my-nac-aio2.bin || goto :err
set NAC_PRESET=1
call :build open-my-nac-wave1.bin || goto :err
echo ALL PRESETS OK
goto :eof
:err
echo PRESET BUILD FAILED
exit /b 1
:build
rem touch the CMakeLists so ninja re-runs cmake and re-reads NAC_PRESET
copy /b main\CMakeLists.txt+,, main\CMakeLists.txt >nul
call idf.py build
if errorlevel 1 exit /b 1
copy /y build\open-my-nac.bin out\presets\%1
if errorlevel 1 exit /b 1
exit /b 0
