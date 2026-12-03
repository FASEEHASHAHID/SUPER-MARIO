@echo off
rem Build MARIO.COM from the source files in the src folder
cd src
nasm mario.asm -f bin -o ..\MARIO.COM
cd ..
if exist MARIO.COM echo Build finished: MARIO.COM
