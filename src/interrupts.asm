; ==========================================================================
; INTERRUPTS.ASM  -  keyboard and timer handlers (Modules 7 and 8)
;
; Keyboard (INT 09h): our handler reads the scan code from port 60h and
; keeps a table of which keys are held, so several keys work together.
; Timer (INT 08h): our handler counts ticks (18.2 per second) and then
; jumps to the old handler, so DOS keeps its clock.
; The game loop waits for the tick count to change, so the game runs at
; the same speed on every computer.
; ==========================================================================

; --------------------------------------------------------------------------
; KeyboardHandler (interrupt service routine for INT 09h)
; Purpose : update key_state for every press and release.
;           A code with bit 7 set is a release. Arrow keys send an E0h
;           byte first; we skip it and handle the next byte normally.
;           After E0h, code 2Ah is a "fake shift" and is ignored.
; Inputs  : scan code from port 60h
; Outputs : key_state[code] = 1 (pressed) or 0 (released),
;           last_key_pressed = code (for menus and P / Esc)
; Changes : nothing (all registers saved)
; --------------------------------------------------------------------------
KeyboardHandler:
        push ax
        push bx

        in   al, 0x60                   ; read the scan code
        cmp  al, 0xE0                   ; extended key prefix?
        jne  keyboard_not_prefix
        mov  byte [cs:previous_was_e0], 1
        jmp  keyboard_done

keyboard_not_prefix:
        mov  bl, al
        and  bl, 0x7F                   ; scan code without the release bit
        mov  bh, 0
        cmp  byte [cs:previous_was_e0], 1
        jne  keyboard_normal_key
        mov  byte [cs:previous_was_e0], 0
        cmp  bl, 0x2A                   ; E0 2A = fake shift, ignore it
        je   keyboard_done

keyboard_normal_key:
        test al, 0x80                   ; bit 7 set = key released
        jnz  keyboard_released
        cmp  byte [cs:key_state + bx], 1 ; already held = keyboard auto-repeat,
        je   keyboard_done              ; so it is not a new key press
        mov  byte [cs:key_state + bx], 1
        mov  [cs:last_key_pressed], al
        jmp  keyboard_done

keyboard_released:
        mov  byte [cs:key_state + bx], 0

keyboard_done:
        mov  al, 0x20                   ; end of interrupt to the PIC
        out  0x20, al
        pop  bx
        pop  ax
        iret

; --------------------------------------------------------------------------
; TimerHandler (interrupt service routine for INT 08h)
; Purpose : count one tick, then chain to the original timer handler
;           (it sends the end of interrupt and keeps the DOS clock right)
; Inputs  : none
; Outputs : tick_count + 1
; Changes : nothing
; --------------------------------------------------------------------------
TimerHandler:
        inc  word [cs:tick_count]
        jmp  far [cs:old_timer_offset]  ; offset and segment are side by side

; --------------------------------------------------------------------------
; InstallHandlers
; Purpose : save the old INT 09h and INT 08h vectors (INT 21h, AH = 35h)
;           and put ours in their place (INT 21h, AH = 25h)
; Inputs  : none
; Outputs : old vectors stored in old_keyboard_* and old_timer_*
; Changes : nothing
; --------------------------------------------------------------------------
InstallHandlers:
        push ax
        push bx
        push dx
        push es

        mov  ax, 0x3509                 ; get the keyboard vector in ES:BX
        int  0x21
        mov  [old_keyboard_offset], bx
        mov  [old_keyboard_segment], es

        mov  ax, 0x3508                 ; get the timer vector in ES:BX
        int  0x21
        mov  [old_timer_offset], bx
        mov  [old_timer_segment], es

        mov  ax, 0x2509                 ; set the keyboard vector to DS:DX
        mov  dx, KeyboardHandler
        int  0x21

        mov  ax, 0x2508                 ; set the timer vector to DS:DX
        mov  dx, TimerHandler
        int  0x21

        pop  es
        pop  dx
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; RemoveHandlers
; Purpose : put the original keyboard and timer vectors back
; Inputs  : old_keyboard_* and old_timer_*
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
RemoveHandlers:
        push ax
        push dx
        push ds

        mov  dx, [old_keyboard_offset]  ; read both words before DS changes
        mov  ax, [old_keyboard_segment]
        mov  ds, ax
        mov  ax, 0x2509                 ; set vector 09h to DS:DX
        int  0x21
        pop  ds
        push ds

        mov  dx, [old_timer_offset]
        mov  ax, [old_timer_segment]
        mov  ds, ax
        mov  ax, 0x2508                 ; set vector 08h to DS:DX
        int  0x21

        pop  ds
        pop  dx
        pop  ax
        ret

; --------------------------------------------------------------------------
; WaitForTick
; Purpose : wait until the timer handler has counted a new tick.
;           This sets the game speed (one frame per tick, 18.2 per second).
; Inputs  : tick_count, last_tick
; Outputs : last_tick updated, frame_count + 1
; Changes : nothing
; --------------------------------------------------------------------------
WaitForTick:
        push ax
wait_tick_loop:
        mov  ax, [tick_count]
        cmp  ax, [last_tick]
        je   wait_tick_loop
        mov  [last_tick], ax
        inc  word [frame_count]
        pop  ax
        ret

; --------------------------------------------------------------------------
; GetKeyPress
; Purpose : take the last key that was pressed (for menus, P, Esc, Enter)
; Inputs  : last_key_pressed
; Outputs : AX = scan code, or 0 if no key was pressed since the last call
; Changes : AX
; --------------------------------------------------------------------------
GetKeyPress:
        cli                             ; stop the keyboard handler for a moment
        mov  al, [last_key_pressed]
        mov  byte [last_key_pressed], 0
        sti
        mov  ah, 0
        ret
