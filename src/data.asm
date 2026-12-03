; ==========================================================================
; DATA.ASM  -  all game variables, tables, strings and the level (Module 1)
;
; Variables are grouped by purpose. Almost every variable is a word (dw)
; so that it can be compared and moved without size problems.
; The only bytes are: fraction parts of positions, the key table and
; the level map (one byte per tile).
; ==========================================================================

; --------------------------------------------------------------------------
; Game state (state machine, Module 14)
;   0 = title, 1 = playing, 2 = paused, 3 = dying, 4 = life lost,
;   5 = win sequence, 6 = level complete, 7 = game over, 8 = exit
; --------------------------------------------------------------------------
game_state:             dw 0
state_table:            dw TitleState, PlayingState, PausedState, DyingState
                        dw LifeLostState, WinState, LevelCompleteState, GameOverState
menu_choice:            dw 0            ; 0 = START GAME, 1 = EXIT
state_timer:            dw 0            ; frames left on timed screens
win_phase:              dw 0            ; 0 = slide down, 1 = stand, 2 = gone
time_bonus:             dw 0            ; time left x 50, shown on level complete

; --------------------------------------------------------------------------
; Interrupts and keyboard (Modules 7 and 8)
; --------------------------------------------------------------------------
old_keyboard_offset:    dw 0
old_keyboard_segment:   dw 0
old_timer_offset:       dw 0
old_timer_segment:      dw 0
tick_count:             dw 0            ; increased by our timer handler
last_tick:              dw 0            ; tick seen by the game loop
frame_count:            dw 0            ; frames drawn (used for blinking)
last_key_pressed:       db 0            ; scan code of the last key pressed
previous_was_e0:        db 0            ; 1 if the last byte was the E0h prefix

; key_state: 128 bytes, one per scan code, 1 = key is held down
key_state:
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

; --------------------------------------------------------------------------
; Frame buffer and font (Modules 2 and 5)
; --------------------------------------------------------------------------
buffer_segment:         dw 0            ; segment of the 64000 byte frame buffer
font_segment:           dw 0            ; BIOS 8x8 font address
font_offset:            dw 0

; --------------------------------------------------------------------------
; Hero (Module 9). Positions are in pixels plus a fraction byte.
; Speeds are 8.8 fixed point words (high byte = pixels, low byte = fraction).
; --------------------------------------------------------------------------
mario_x:                dw 32           ; world x of the left side of the sprite
mario_x_fraction:       db 0
mario_y:                dw 144          ; y of the top of the sprite
mario_y_fraction:       db 0
mario_speed_x:          dw 0            ; 8.8, + = right, - = left
mario_speed_y:          dw 0            ; 8.8, + = down,  - = up
mario_previous_y:       dw 144          ; y in the previous frame (stomp test)
mario_on_ground:        dw 1            ; 1 = standing on a solid tile
mario_facing_left:      dw 0            ; 1 = sprite is mirrored
mario_hp:               dw 1            ; 1 = Small Mario, 2 = Super Mario
mario_height:           dw 16           ; 16 for Small, 32 for Super
invulnerable_timer:     dw 0            ; frames of blinking left
stomp_chain:            dw 0            ; stomps since Mario last stood on ground
jump_was_held:          dw 0            ; space state in the previous frame

; --------------------------------------------------------------------------
; Score, coins, lives, time, camera (Modules 6 and 13)
; --------------------------------------------------------------------------
score_low:              dw 0            ; score is 32 bits: score_high:score_low
score_high:             dw 0
coins:                  dw 0
lives:                  dw 3
time_left:              dw 300
time_fraction:          dw 0            ; +10 per tick, 182 = one second
camera_x:               dw 0            ; world x of the left edge of the screen

; --------------------------------------------------------------------------
; Mushroom (one at a time) and the coin that pops out of a "?" block
; --------------------------------------------------------------------------
mushroom_active:        dw 0
mushroom_x:             dw 0
mushroom_x_fraction:    db 0
mushroom_y:             dw 0
mushroom_y_fraction:    db 0
mushroom_speed_y:       dw 0
mushroom_direction:     db 0            ; 0 = right, 1 = left (a byte, like the enemies)

popup_timer:            dw 0            ; frames left for the popping coin
popup_x:                dw 0
popup_y:                dw 0

; --------------------------------------------------------------------------
; Tables
; --------------------------------------------------------------------------
; points for the 1st to 10th stomp in one jump (the 11th gives a life)
stomp_points:           dw 100, 200, 400, 500, 800, 1000, 2000, 4000, 5000, 8000

; address of the picture for every tile code (0 = sky, nothing drawn)
tile_pictures:          dw 0, ground_tile, brick_tile, question_tile, question_tile
                        dw empty_tile, pipe_top_left, pipe_top_right, pipe_body_left
                        dw pipe_body_right, stair_tile, coin_tile, pole_tile, pole_top_tile

; 18 palette colours, three values each (red, green, blue from 0 to 63)
palette_colours:
        db  0,  0,  0           ; 0  black (transparent in sprites)
        db 23, 37, 63           ; 1  sky blue
        db 42, 18,  4           ; 2  brown (ground)
        db 20,  8,  2           ; 3  dark brown
        db 56,  8,  6           ; 4  red
        db 63, 44, 30           ; 5  skin
        db 10, 14, 48           ; 6  blue
        db 63, 52,  8           ; 7  yellow
        db 54, 30,  6           ; 8  orange (bricks)
        db 63, 63, 63           ; 9  white
        db  6, 42, 10           ; 10 green
        db 30, 60, 22           ; 11 light green
        db  2, 22,  4           ; 12 dark green
        db 36, 18,  6           ; 13 goomba brown
        db 44, 44, 44           ; 14 grey
        db  6,  6,  8           ; 15 near black
        db 22, 22, 24           ; 16 dark grey (empty heart)
        db 62, 46, 30           ; 17 tan

; --------------------------------------------------------------------------
; Strings (every string ends with 0)
; --------------------------------------------------------------------------
text_title:             db 'SUPER MARIO ENGINE', 0
text_subtitle:          db 'x86 ASSEMBLY - NASM - DOSBOX', 0
text_start:             db 'START GAME', 0
text_exit:              db 'EXIT', 0
text_menu_help:         db 'UP/DOWN TO CHOOSE, ENTER', 0
text_team_1:            db 'STUDENT ONE    25F-0000', 0
text_team_2:            db 'STUDENT TWO    25F-0000', 0
text_course:            db 'COAL PROJECT  FAST-NUCES CFD', 0
text_score:             db 'SCORE', 0
text_coins:             db 'COINS', 0
text_world:             db 'WORLD', 0
text_world_number:      db '1-1', 0
text_world_full:        db 'WORLD 1-1', 0
text_time:              db 'TIME', 0
text_lives:             db 'LIVES', 0
text_health:            db 'HEALTH', 0
text_times_sign:        db 'x', 0
text_paused:            db 'PAUSED', 0
text_pause_help:        db 'P RESUME  ESC TITLE', 0
text_game_over:         db 'GAME OVER', 0
text_final_score:       db 'FINAL SCORE', 0
text_press_enter:       db 'PRESS ENTER FOR TITLE', 0
text_level_complete:    db 'LEVEL COMPLETE!', 0
text_time_left:         db 'TIME LEFT', 0
text_times_fifty:       db 'x 50 =', 0
text_heart:             db 3, 0         ; character 3 is a heart in the BIOS font

; --------------------------------------------------------------------------
; Level (Module 3): 60 columns x 12 rows, one byte per tile.
;   0 sky, 1 ground, 2 brick, 3 "?" coin, 4 "?" mushroom, 5 empty block,
;   6-9 pipe parts, 10 stair block, 11 coin, 12 flag pole, 13 pole top
; level_original is never changed. level_working is the copy that is
; played on; ResetMap copies the original over it with REP MOVSB.
; --------------------------------------------------------------------------
level_original:
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0   ; row 0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0   ; row 1
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,13,0   ; row 2
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0   ; row 3
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,0,0,11,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0   ; row 4
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0   ; row 5
        db 0,0,0,0,0,0,3,0,0,2,3,2,4,2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,3,0,0,0,0,0,2,2,4,2,2,0,0,0,0,0,0,0,0,0,0,0,10,0,12,0   ; row 6
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,6,7,0,0,0,0,0,11,11,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,11,0,0,0,0,0,10,10,0,12,0   ; row 7
        db 0,0,0,0,0,0,0,11,11,0,0,0,0,0,0,0,6,7,0,0,0,0,8,9,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,10,0,12,0   ; row 8
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,8,9,0,0,0,0,8,9,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,10,10,0,10,0   ; row 9
        db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1   ; row 10
        db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1   ; row 11
level_working:
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0   ; row 0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0   ; row 1
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,13,0   ; row 2
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0   ; row 3
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,0,0,11,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0   ; row 4
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0   ; row 5
        db 0,0,0,0,0,0,3,0,0,2,3,2,4,2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,3,0,0,0,0,0,2,2,4,2,2,0,0,0,0,0,0,0,0,0,0,0,10,0,12,0   ; row 6
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,6,7,0,0,0,0,0,11,11,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,11,0,0,0,0,0,10,10,0,12,0   ; row 7
        db 0,0,0,0,0,0,0,11,11,0,0,0,0,0,0,0,6,7,0,0,0,0,8,9,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,10,0,12,0   ; row 8
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,8,9,0,0,0,0,8,9,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,10,10,0,10,0   ; row 9
        db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1   ; row 10
        db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1   ; row 11

; --------------------------------------------------------------------------
; Enemies (Module 11): 8 records of 16 bytes each.
;   byte  0  type        0 = empty, 1 = goomba, 2 = koopa
;   byte  1  state       0 = removed, 1 = waiting, 2 = walking, 3 = flat,
;                        4 = shell standing still, 5 = shell sliding
;   word  2  x           world x in pixels
;   word  4  y           top y in pixels
;   byte  6  x fraction
;   byte  7  y fraction
;   byte  8  direction   0 = right, 1 = left
;   byte  9  timer       flat goomba timer, or shell grace timer
;   word 10  speed       horizontal speed (8.8)
;   word 12  speed y     vertical speed (8.8)
;   word 14  unused
; enemy_start never changes; ResetEnemies copies it into enemy_table.
; --------------------------------------------------------------------------
enemy_start:
        ; goomba near the short pipe
        db 1, 1                    ; type (1 = goomba), state 1 = waiting
        dw 320, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x00D3, 0, 0           ; walking speed, vertical speed, unused
        ; goomba pair (stomp chain test)
        db 1, 1                    ; type (1 = goomba), state 1 = waiting
        dw 416, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x00D3, 0, 0           ; walking speed, vertical speed, unused
        ; goomba pair (stomp chain test)
        db 1, 1                    ; type (1 = goomba), state 1 = waiting
        dw 432, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x00D3, 0, 0           ; walking speed, vertical speed, unused
        ; koopa before the second "?" block
        db 2, 1                    ; type (2 = koopa), state 1 = waiting
        dw 592, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x013C, 0, 0           ; walking speed, vertical speed, unused
        ; goomba under the second brick group (shell test)
        db 1, 1                    ; type (1 = goomba), state 1 = waiting
        dw 704, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x00D3, 0, 0           ; walking speed, vertical speed, unused
        ; koopa between the second pit and the stairs
        db 2, 1                    ; type (2 = koopa), state 1 = waiting
        dw 816, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x013C, 0, 0           ; walking speed, vertical speed, unused
        ; empty slot
        db 0, 0
        dw 0, 0
        db 0, 0, 0, 0
        dw 0, 0, 0
        ; empty slot
        db 0, 0
        dw 0, 0
        db 0, 0, 0, 0
        dw 0, 0, 0
enemy_table:
        ; goomba near the short pipe
        db 1, 1                    ; type (1 = goomba), state 1 = waiting
        dw 320, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x00D3, 0, 0           ; walking speed, vertical speed, unused
        ; goomba pair (stomp chain test)
        db 1, 1                    ; type (1 = goomba), state 1 = waiting
        dw 416, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x00D3, 0, 0           ; walking speed, vertical speed, unused
        ; goomba pair (stomp chain test)
        db 1, 1                    ; type (1 = goomba), state 1 = waiting
        dw 432, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x00D3, 0, 0           ; walking speed, vertical speed, unused
        ; koopa before the second "?" block
        db 2, 1                    ; type (2 = koopa), state 1 = waiting
        dw 592, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x013C, 0, 0           ; walking speed, vertical speed, unused
        ; goomba under the second brick group (shell test)
        db 1, 1                    ; type (1 = goomba), state 1 = waiting
        dw 704, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x00D3, 0, 0           ; walking speed, vertical speed, unused
        ; koopa between the second pit and the stairs
        db 2, 1                    ; type (2 = koopa), state 1 = waiting
        dw 816, 144                ; x, y (row 9, standing on the ground)
        db 0, 0, 1, 0              ; x fraction, y fraction, direction 1 = left, timer
        dw 0x013C, 0, 0           ; walking speed, vertical speed, unused
        ; empty slot
        db 0, 0
        dw 0, 0
        db 0, 0, 0, 0
        dw 0, 0, 0
        ; empty slot
        db 0, 0
        dw 0, 0
        db 0, 0, 0, 0
        dw 0, 0, 0
