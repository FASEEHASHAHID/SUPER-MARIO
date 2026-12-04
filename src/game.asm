; ==========================================================================
; GAME.ASM  -  score, HUD, drawing the scene, reset, screens and the
;              game states (Modules 13, 14 and 15)
;
; The main loop calls one state procedure per frame through state_table.
; Each state procedure reads keys, updates what it needs, draws the whole
; frame into the buffer and copies it to the screen.
; ==========================================================================

; --------------------------------------------------------------------------
; AddScore
; Purpose : the only way points are added. The score is 32 bits
;           (score_high:score_low) because it can pass 65535: the low
;           words are added with ADD and the carry goes up with ADC.
;           The score never passes 999999 (000F423Fh).
; Inputs  : [bp+4] points
; Outputs : score_low, score_high
; Changes : nothing
; --------------------------------------------------------------------------
AddScore:
        push bp
        mov  bp, sp
        push ax

        mov  ax, [bp+4]
        add  [score_low], ax
        adc  word [score_high], 0

        cmp  word [score_high], 0x000F  ; compare with 999999 = 000F:423F
        jb   add_score_done
        ja   add_score_clamp
        cmp  word [score_low], 0x423F
        jbe  add_score_done
add_score_clamp:
        mov  word [score_high], 0x000F
        mov  word [score_low], 0x423F

add_score_done:
        pop  ax
        pop  bp
        ret  2

; --------------------------------------------------------------------------
; AddCoin
; Purpose : coins + 1; at 100 coins Mario gets a life and coins go to 0
; Inputs  : coins
; Outputs : coins, lives
; Changes : nothing
; --------------------------------------------------------------------------
AddCoin:
        inc  word [coins]
        cmp  word [coins], 100
        jb   add_coin_done
        mov  word [coins], 0
        call AddLife
add_coin_done:
        ret

; --------------------------------------------------------------------------
; AddLife
; Purpose : lives + 1, never more than 99
; Inputs  : lives
; Outputs : lives
; Changes : nothing
; --------------------------------------------------------------------------
AddLife:
        cmp  word [lives], 99
        jae  add_life_done
        inc  word [lives]
add_life_done:
        ret

; --------------------------------------------------------------------------
; ResetLevel
; Purpose : start the level again (after a lost life or for a new game):
;           map, enemies, mushroom, clock, camera and Small Mario at the
;           start. Score, coins and lives are not touched here.
; Inputs  : none
; Outputs : level and hero variables
; Changes : nothing
; --------------------------------------------------------------------------
ResetLevel:
        call ResetMap
        call ResetEnemies
        mov  word [mushroom_active], 0
        mov  word [popup_timer], 0

        mov  word [mario_x], 32
        mov  word [mario_y], 144
        mov  word [mario_previous_y], 144
        mov  byte [mario_x_fraction], 0
        mov  byte [mario_y_fraction], 0
        mov  word [mario_speed_x], 0
        mov  word [mario_speed_y], 0
        mov  word [mario_on_ground], 1
        mov  word [mario_facing_left], 0
        mov  word [mario_hp], 1
        mov  word [mario_height], 16
        mov  word [invulnerable_timer], 0
        mov  word [stomp_chain], 0
        mov  word [jump_was_held], 1    ; Space must be pressed again

        mov  word [camera_x], 0
        mov  word [time_left], 300
        mov  word [time_fraction], 0
        mov  word [win_phase], 0
        ret

; --------------------------------------------------------------------------
; NewGame
; Purpose : score and coins to 0, 3 lives, then reset the level
; Inputs  : none
; Outputs : game variables
; Changes : nothing
; --------------------------------------------------------------------------
NewGame:
        mov  word [score_low], 0
        mov  word [score_high], 0
        mov  word [coins], 0
        mov  word [lives], 3
        call ResetLevel
        ret

; --------------------------------------------------------------------------
; UpdateClock
; Purpose : count the level time. Every tick adds 10 to time_fraction;
;           182 means one second (18.2 ticks per second), so the clock
;           follows real time. Also counts down the blinking time.
; Inputs  : time_left, time_fraction, invulnerable_timer
; Outputs : the same variables
; Changes : nothing
; --------------------------------------------------------------------------
UpdateClock:
        add  word [time_fraction], 10
        cmp  word [time_fraction], 182
        jb   clock_second_done
        sub  word [time_fraction], 182
        cmp  word [time_left], 0
        je   clock_second_done
        dec  word [time_left]
clock_second_done:
        cmp  word [invulnerable_timer], 0
        je   clock_done
        dec  word [invulnerable_timer]
clock_done:
        ret

; --------------------------------------------------------------------------
; CheckDeathAndFlag
; Purpose : pit (top of Mario at y >= 192) and time 0 kill Mario at any
;           health; otherwise test the flag pole
; Inputs  : hero variables, time_left
; Outputs : maybe a new state
; Changes : nothing
; --------------------------------------------------------------------------
CheckDeathAndFlag:
        cmp  word [game_state], 1       ; already dying?
        jne  check_done
        cmp  word [mario_y], 192
        jl   check_time
        push word 0                     ; pit: no hop
        call StartDeath
        jmp  check_done
check_time:
        cmp  word [time_left], 0
        jne  check_flag
        push word 1                     ; time up: hop
        call StartDeath
        jmp  check_done
check_flag:
        call CheckFlagPole
check_done:
        ret

; --------------------------------------------------------------------------
; DrawMario
; Purpose : draw the hero with the right picture:
;           Small or Super, standing / running / jumping, mirrored when
;           facing left. While invulnerable he is drawn every other frame
;           (blinking). Hidden at the end of the win sequence.
; Inputs  : hero variables, camera_x, frame_count, game_state
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawMario:
        push ax
        push bx
        push cx

        cmp  word [game_state], 5       ; win sequence, last part: gone
        jne  mario_visible_test
        cmp  word [win_phase], 2
        je   draw_mario_done
mario_visible_test:
        cmp  word [invulnerable_timer], 0
        je   mario_choose_form
        test word [frame_count], 1      ; blink: skip odd frames
        jnz  draw_mario_done

mario_choose_form:
        cmp  word [mario_hp], 2
        je   mario_super_pictures
        mov  bx, hero_small_stand       ; bx = stand, cx = run, ax = jump
        mov  cx, hero_small_run
        mov  ax, hero_small_jump
        jmp  mario_choose_pose
mario_super_pictures:
        mov  bx, hero_super_stand
        mov  cx, hero_super_run
        mov  ax, hero_super_jump

mario_choose_pose:
        cmp  word [game_state], 3       ; dying: jump pose
        je   mario_pose_jump
        cmp  word [mario_on_ground], 0  ; in the air: jump pose
        je   mario_pose_jump
        cmp  word [mario_speed_x], 0    ; still: stand pose
        je   mario_pose_ready
        test word [frame_count], 4      ; moving: stand and run pictures take
        jz   mario_pose_ready           ; turns every 4 frames (walk animation)
        mov  bx, cx
        jmp  mario_pose_ready
mario_pose_jump:
        mov  bx, ax

mario_pose_ready:
        mov  ax, [mario_x]
        sub  ax, [camera_x]             ; screen x
        push ax
        push word [mario_y]
        push bx
        push word [mario_height]
        push word [mario_facing_left]
        call DrawSprite

draw_mario_done:
        pop  cx
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; DrawHud
; Purpose : the top 16 pixel strip: SCORE, COINS, WORLD, TIME, LIVES and
;           HEALTH (two hearts: filled = red, empty = dark grey)
; Inputs  : score, coins, time_left, lives, mario_hp
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawHud:
        push ax

        push word 0                     ; black strip, rows 0 to 15
        push word 0
        push word 320
        push word 16
        push word 15
        call FillRect

        ; ----- labels on the first text line (y = 0) -----
        push word 8
        push word 0
        push text_score
        push word 9
        call DrawText
        push word 64
        push word 0
        push text_coins
        push word 9
        call DrawText
        push word 120
        push word 0
        push text_world
        push word 9
        call DrawText
        push word 176
        push word 0
        push text_time
        push word 9
        call DrawText
        push word 216
        push word 0
        push text_lives
        push word 9
        call DrawText
        push word 266
        push word 0
        push text_health
        push word 9
        call DrawText

        ; ----- values on the second text line (y = 8) -----
        push word 8                     ; score, 6 digits
        push word 8
        push word [score_low]
        push word [score_high]
        push word 6
        push word 7
        call DrawNumber

        push word 64                    ; coins: x and 2 digits
        push word 8
        push text_times_sign
        push word 7
        call DrawText
        push word 72
        push word 8
        push word [coins]
        push word 0
        push word 2
        push word 7
        call DrawNumber

        push word 128                   ; world 1-1
        push word 8
        push text_world_number
        push word 7
        call DrawText

        push word 180                   ; time, 3 digits
        push word 8
        push word [time_left]
        push word 0
        push word 3
        push word 7
        call DrawNumber

        push word 224                   ; lives: x and 2 digits
        push word 8
        push text_times_sign
        push word 7
        call DrawText
        push word 232
        push word 8
        push word [lives]
        push word 0
        push word 2
        push word 7
        call DrawNumber

        push word 278                   ; first heart is always filled
        push word 8
        push text_heart
        push word 4
        call DrawText
        mov  ax, 16                     ; second heart: dark grey = empty
        cmp  word [mario_hp], 2
        jne  hud_second_heart
        mov  ax, 4                      ; red = filled (Super Mario)
hud_second_heart:
        push word 294
        push word 8
        push text_heart
        push ax
        call DrawText

        pop  ax
        ret

; --------------------------------------------------------------------------
; DrawScene
; Purpose : draw one full game frame into the buffer, in this order:
;           sky, tiles, items, enemies, Mario, HUD, black bottom strip
; Inputs  : all game variables
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawScene:
        push word 1                     ; sky blue
        call ClearBuffer
        call DrawMap
        call DrawItems
        call DrawEnemies
        call DrawMario
        call DrawHud
        push word 0                     ; the bottom 8 pixels stay black
        push word 192
        push word 320
        push word 8
        push word 0
        call FillRect
        ret

; ==========================================================================
; GAME STATES - one procedure per state, called once per frame
; ==========================================================================

; --------------------------------------------------------------------------
; TitleState (state 0)
; Purpose : title screen. Up / Down move the highlight, Enter chooses,
;           Esc leaves the program.
; Inputs  : keys
; Outputs : menu_choice, game_state
; Changes : nothing
; --------------------------------------------------------------------------
TitleState:
        push ax

        call GetKeyPress
        cmp  al, 0x48                   ; up arrow
        jne  title_not_up
        mov  word [menu_choice], 0
title_not_up:
        cmp  al, 0x50                   ; down arrow
        jne  title_not_down
        mov  word [menu_choice], 1
title_not_down:
        cmp  al, 0x01                   ; Esc
        je   title_exit
        cmp  al, 0x1C                   ; Enter
        jne  title_draw
        cmp  word [menu_choice], 0
        jne  title_exit
        call NewGame                    ; START GAME
        mov  word [game_state], 1
        jmp  title_draw
title_exit:
        mov  word [game_state], 8       ; EXIT

title_draw:
        call DrawTitleScreen
        call CopyBufferToScreen
        pop  ax
        ret

; --------------------------------------------------------------------------
; PlayingState (state 1)
; Purpose : one frame of play, in the order of Section 5.13
;           debug keys (listed in the README): T = time to 5, C = 99 coins
; Inputs  : keys and all game variables
; Outputs : all game variables, maybe a new state
; Changes : nothing
; --------------------------------------------------------------------------
PlayingState:
        push ax

        call GetKeyPress
        cmp  al, 0x19                   ; P = pause
        jne  playing_not_pause
        mov  word [game_state], 2
        jmp  playing_done
playing_not_pause:
        cmp  al, 0x01                   ; Esc = back to the title
        jne  playing_not_escape
        mov  word [game_state], 0
        jmp  playing_done
playing_not_escape:
        cmp  al, 0x14                   ; debug key T: 5 seconds left
        jne  playing_not_t
        mov  word [time_left], 5
playing_not_t:
        cmp  al, 0x2E                   ; debug key C: 99 coins
        jne  playing_not_c
        mov  word [coins], 99
playing_not_c:

        call UpdateMario                ; 3. hero movement and tiles
        call UpdateEnemies              ; 4. enemies, shells, mushroom
        call UpdateMushroom
        call UpdatePopupCoin
        call MarioVsEnemies             ; 5. stomp, damage, kick, collect
        call MarioVsMushroom
        call UpdateClock                ; 6. clock and blinking time
        call CheckDeathAndFlag          ; 7. pit, time, flag pole
        call UpdateCamera               ; 8. camera
        call DrawScene                  ; 9. draw everything
        call CopyBufferToScreen         ; 10. show it

playing_done:
        pop  ax
        ret

; --------------------------------------------------------------------------
; PausedState (state 2)
; Purpose : everything is frozen; the picture stays with "PAUSED" on it.
;           P resumes, Esc goes to the title.
; Inputs  : keys
; Outputs : game_state
; Changes : nothing
; --------------------------------------------------------------------------
PausedState:
        push ax

        call GetKeyPress
        cmp  al, 0x19                   ; P = resume
        jne  paused_not_p
        mov  word [game_state], 1
paused_not_p:
        cmp  al, 0x01                   ; Esc = title
        jne  paused_draw
        mov  word [game_state], 0

paused_draw:
        call DrawScene
        push word 72                    ; box in the middle of the screen
        push word 76
        push word 176
        push word 44
        push word 15
        call FillRect
        push word 72
        push word 76
        push word 176
        push word 44
        push word 7
        call DrawFrame
        push word 136
        push word 86
        push text_paused
        push word 7
        call DrawText
        push word 84
        push word 102
        push text_pause_help
        push word 9
        call DrawText
        call CopyBufferToScreen

        pop  ax
        ret

; --------------------------------------------------------------------------
; DyingState (state 3)
; Purpose : death animation: Mario (jump picture) falls with gravity and
;           no collisions until he is below the screen and at least
;           27 frames (1.5 s) have passed. Then lives - 1 and the
;           Life-lost screen, or Game Over when no lives are left.
; Inputs  : hero variables, state_timer, lives
; Outputs : hero variables, lives, game_state
; Changes : nothing
; --------------------------------------------------------------------------
DyingState:
        push ax

        mov  ax, [mario_speed_y]
        add  ax, 0x00AE                 ; gravity
        cmp  ax, 0x0698
        jle  dying_speed_ok
        mov  ax, 0x0698
dying_speed_ok:
        mov  [mario_speed_y], ax
        push mario_y
        push mario_y_fraction
        push ax
        call AddSpeed

        cmp  word [state_timer], 0
        je   dying_timer_done
        dec  word [state_timer]
        jmp  dying_draw
dying_timer_done:
        cmp  word [mario_y], 200        ; still on the screen?
        jl   dying_draw

        dec  word [lives]
        cmp  word [lives], 0
        je   dying_game_over
        mov  word [game_state], 4       ; LIFE LOST
        mov  word [state_timer], 36     ; about 2 seconds
        jmp  dying_draw
dying_game_over:
        mov  word [game_state], 7       ; GAME OVER

dying_draw:
        call DrawScene
        call CopyBufferToScreen
        pop  ax
        ret

; --------------------------------------------------------------------------
; LifeLostState (state 4)
; Purpose : show "WORLD 1-1", the hero and the lives left for about
;           2 seconds, then reset the level and play again
; Inputs  : state_timer, lives
; Outputs : game_state
; Changes : nothing
; --------------------------------------------------------------------------
LifeLostState:
        dec  word [state_timer]
        jnz  life_lost_draw
        call ResetLevel
        mov  word [game_state], 1

life_lost_draw:
        push word 0
        call ClearBuffer
        push word 124
        push word 72
        push text_world_full
        push word 9
        call DrawText
        push word 132
        push word 96
        push hero_small_stand
        push word 16
        push word 0
        call DrawSprite
        push word 156
        push word 100
        push text_times_sign
        push word 9
        call DrawText
        push word 172
        push word 100
        push word [lives]
        push word 0
        push word 2
        push word 9
        call DrawNumber
        call CopyBufferToScreen
        ret

; --------------------------------------------------------------------------
; WinState (state 5)
; Purpose : the win sequence after touching the pole (Section 5.11)
;           phase 0: slide down the pole to its base
;           phase 1: stand on the ground past the pole for 1 second
;           phase 2: gone (into the castle), then the time bonus
;                    (time left x 50) is added and Level Complete shows
; Inputs  : win_phase, state_timer, hero variables, time_left
; Outputs : hero, score, time_bonus, game_state
; Changes : nothing
; --------------------------------------------------------------------------
WinState:
        push ax
        push bx

        cmp  word [win_phase], 0
        jne  win_not_sliding
        add  word [mario_y], 3          ; slide down
        mov  ax, [mario_y]
        add  ax, [mario_height]
        cmp  ax, 144                    ; top of the base block
        jl   win_draw
        mov  ax, 144
        sub  ax, [mario_height]
        mov  [mario_y], ax
        mov  word [win_phase], 1
        mov  word [state_timer], 18
        jmp  win_draw

win_not_sliding:
        cmp  word [win_phase], 1
        jne  win_gone
        mov  word [mario_x], 944        ; on the ground right of the pole
        mov  ax, 160
        sub  ax, [mario_height]
        mov  [mario_y], ax
        mov  word [mario_on_ground], 1
        dec  word [state_timer]
        jnz  win_draw
        mov  word [win_phase], 2
        mov  word [state_timer], 10
        jmp  win_draw

win_gone:
        dec  word [state_timer]
        jnz  win_draw
        mov  ax, [time_left]            ; bonus = time x 50 = x*32 + x*16 + x*2
        mov  bx, ax
        shl  bx, 5
        mov  [time_bonus], bx
        mov  bx, ax
        shl  bx, 4
        add  [time_bonus], bx
        shl  ax, 1
        add  [time_bonus], ax
        push word [time_bonus]
        call AddScore
        mov  word [game_state], 6       ; LEVEL COMPLETE

win_draw:
        call DrawScene
        call CopyBufferToScreen
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; LevelCompleteState (state 6)
; Purpose : show score, coins and the time bonus. Enter -> title.
; Inputs  : keys, score, coins, time_left, time_bonus
; Outputs : game_state
; Changes : nothing
; --------------------------------------------------------------------------
LevelCompleteState:
        push ax

        call GetKeyPress
        cmp  al, 0x1C                   ; Enter
        jne  complete_draw
        mov  word [game_state], 0

complete_draw:
        push word 0
        call ClearBuffer
        push word 8
        push word 8
        push word 304
        push word 184
        push word 7
        call DrawFrame
        push word 100
        push word 40
        push text_level_complete
        push word 7
        call DrawText

        push word 88                    ; SCORE ......
        push word 72
        push text_score
        push word 9
        call DrawText
        push word 184
        push word 72
        push word [score_low]
        push word [score_high]
        push word 6
        push word 7
        call DrawNumber

        push word 88                    ; COINS ......
        push word 88
        push text_coins
        push word 9
        call DrawText
        push word 184
        push word 88
        push word [coins]
        push word 0
        push word 2
        push word 7
        call DrawNumber

        push word 56                    ; TIME LEFT 187 x 50 = 09350
        push word 104
        push text_time_left
        push word 9
        call DrawText
        push word 136
        push word 104
        push word [time_left]
        push word 0
        push word 3
        push word 7
        call DrawNumber
        push word 176
        push word 104
        push text_times_fifty
        push word 9
        call DrawText
        push word 232
        push word 104
        push word [time_bonus]
        push word 0
        push word 5
        push word 7
        call DrawNumber

        push word 76
        push word 150
        push text_press_enter
        push word 9
        call DrawText
        call CopyBufferToScreen

        pop  ax
        ret

; --------------------------------------------------------------------------
; GameOverState (state 7)
; Purpose : show GAME OVER and the final score. Enter -> title.
; Inputs  : keys, score
; Outputs : game_state
; Changes : nothing
; --------------------------------------------------------------------------
GameOverState:
        push ax

        call GetKeyPress
        cmp  al, 0x1C                   ; Enter
        jne  game_over_draw
        mov  word [game_state], 0

game_over_draw:
        push word 0
        call ClearBuffer
        push word 8
        push word 8
        push word 304
        push word 184
        push word 4
        call DrawFrame
        push word 124
        push word 64
        push text_game_over
        push word 4
        call DrawText
        push word 116
        push word 96
        push text_final_score
        push word 9
        call DrawText
        push word 136
        push word 110
        push word [score_low]
        push word [score_high]
        push word 6
        push word 7
        call DrawNumber
        push word 76
        push word 150
        push text_press_enter
        push word 9
        call DrawText
        call CopyBufferToScreen

        pop  ax
        ret

; --------------------------------------------------------------------------
; DrawTitleScreen
; Purpose : title screen: game name, menu with highlight, hero and goomba
;           standing on the ground, team details, border
; Inputs  : menu_choice
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawTitleScreen:
        push ax
        push bx

        push word 1                     ; sky
        call ClearBuffer

        mov  bx, 0                      ; two rows of ground tiles
title_ground_loop:
        push bx
        push word 160
        push word 1
        call DrawTile
        push bx
        push word 176
        push word 1
        call DrawTile
        add  bx, 16
        cmp  bx, 320
        jb   title_ground_loop
        push word 0
        push word 192
        push word 320
        push word 8
        push word 3
        call FillRect

        push word 32                    ; name box
        push word 20
        push word 256
        push word 44
        push word 15
        call FillRect
        push word 32
        push word 20
        push word 256
        push word 44
        push word 8
        call DrawFrame
        push word 88
        push word 32
        push text_title
        push word 7
        call DrawText
        push word 48
        push word 46
        push text_subtitle
        push word 9
        call DrawText

        mov  ax, [menu_choice]          ; highlight bar: y = 82 + choice * 16
        shl  ax, 4
        add  ax, 82
        push word 104
        push ax
        push word 112
        push word 12
        push word 4
        call FillRect
        push word 120
        push word 84
        push text_start
        push word 9
        call DrawText
        push word 144
        push word 100
        push text_exit
        push word 9
        call DrawText
        push word 64
        push word 122
        push text_menu_help
        push word 15
        call DrawText

        push word 16                    ; hero and goomba
        push word 128
        push hero_super_stand
        push word 32
        push word 0
        call DrawSprite
        push word 288
        push word 144
        push goomba_walk
        push word 16
        push word 0
        call DrawSprite

        push word 44                    ; team box
        push word 156
        push word 232
        push word 40
        push word 15
        call FillRect
        push word 68
        push word 160
        push text_team_1
        push word 9
        call DrawText
        push word 68
        push word 170
        push text_team_2
        push word 9
        call DrawText
        push word 48
        push word 182
        push text_course
        push word 7
        call DrawText

        pop  bx
        pop  ax
        ret
