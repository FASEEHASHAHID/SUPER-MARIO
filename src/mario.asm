; ==========================================================================
; MARIO.ASM  -  Super Mario Engine, main file (Module 1)
;
; A side-scrolling platform game for DOS, VGA mode 13h (320 x 200, 256
; colours). Assemble with:   nasm mario.asm -f bin -o MARIO.COM
;
; This file holds the program start, the main loop and the clean exit.
; The other files are joined in with %include:
;   data.asm        variables, tables, strings, level map, enemy table
;   sprites.asm     sprite and tile pictures
;   graphics.asm    palette, frame buffer, pixels, rectangles, sprites, text
;   interrupts.asm  keyboard and timer interrupt handlers
;   level.asm       map lookup, map reset, map drawing, camera
;   player.asm      hero movement, physics, collisions, blocks, coins
;   enemies.asm     goombas, koopas, shells, mushroom
;   game.asm        score, HUD, screens and the game states
; ==========================================================================

[org 0x0100]

        jmp start

%include "data.asm"
%include "sprites.asm"
%include "graphics.asm"
%include "interrupts.asm"
%include "level.asm"
%include "player.asm"
%include "enemies.asm"
%include "game.asm"

; --------------------------------------------------------------------------
; start: program entry point
;   1. choose the segment for the frame buffer
;   2. get the address of the BIOS 8x8 font
;   3. switch to VGA mode 13h and load our palette
;   4. install the keyboard and timer handlers
;   5. run the main loop until the state becomes EXIT (8)
;   6. restore everything and return to DOS
; --------------------------------------------------------------------------
start:
        ; A .COM program owns all free memory. Our own segment uses the
        ; first 64 KB, so the next 64 KB (CS + 1000h) is free for the
        ; 64000 byte frame buffer.
        mov  ax, cs
        add  ax, 0x1000
        mov  [buffer_segment], ax

        ; INT 10h, AX = 1130h, BH = 3 returns ES:BP = 8x8 font of the BIOS
        push bp
        mov  ax, 0x1130
        mov  bh, 3
        int  0x10
        mov  [font_segment], es
        mov  [font_offset], bp
        pop  bp
        push ds
        pop  es                         ; ES back to our own segment

        mov  ax, 0x0013                 ; VGA mode 13h: 320 x 200, 256 colours
        int  0x10
        call SetPalette

        call InstallHandlers
        mov  word [game_state], 0       ; begin at the title screen

main_loop:
        call WaitForTick                ; one frame per timer tick
        mov  bx, [game_state]
        shl  bx, 1                      ; each table entry is one word
        call [state_table + bx]         ; run one frame of the current state
        cmp  word [game_state], 8       ; 8 = EXIT
        jne  main_loop

        ; ---------- clean exit (the only exit path) ----------
        call RemoveHandlers             ; give the keyboard and timer back
        mov  ax, 0x0003                 ; back to 80 x 25 text mode
        int  0x10
        mov  ax, 0x4C00                 ; return to DOS
        int  0x21
