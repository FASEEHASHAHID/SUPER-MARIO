; ==========================================================================
; ENEMIES.ASM  -  goombas, koopas, shells and the mushroom
;                 (Modules 10, 11 and 12)
;
; Enemies live in enemy_table: 8 records of 16 bytes (see data.asm).
; SI points to the record being worked on, so a field is reached with
; based addressing, for example [si+2] = x and [si+4] = y.
;
; Speeds (scaled for 18.2 frames per second, see player.asm):
;   goomba 00D3h (0.82 px/frame), koopa 013Ch (1.23),
;   sliding shell 04F2h (4.9), mushroom 01A6h (1.65)
; ==========================================================================

; --------------------------------------------------------------------------
; ResetEnemies
; Purpose : put every enemy back at its start (REP MOVSB, 8 x 16 bytes)
; Inputs  : enemy_start
; Outputs : enemy_table
; Changes : nothing
; --------------------------------------------------------------------------
ResetEnemies:
        push cx
        push si
        push di
        push es

        push ds
        pop  es
        mov  si, enemy_start
        mov  di, enemy_table
        mov  cx, 128
        cld
        rep  movsb

        pop  es
        pop  di
        pop  si
        pop  cx
        ret

; --------------------------------------------------------------------------
; RectanglesOverlap
; Purpose : rectangle overlap test used for every entity collision.
;           Two rectangles overlap when
;           x1 < x2 + w2  and  x2 < x1 + w1  and
;           y1 < y2 + h2  and  y2 < y1 + h1
; Inputs  : [bp+18] x1, [bp+16] y1, [bp+14] w1, [bp+12] h1,
;           [bp+10] x2, [bp+8]  y2, [bp+6]  w2, [bp+4]  h2
; Outputs : AX = 1 if they overlap, 0 if not
; Changes : AX
; --------------------------------------------------------------------------
RectanglesOverlap:
        push bp
        mov  bp, sp
        push bx

        mov  ax, 0
        mov  bx, [bp+10]
        add  bx, [bp+6]                 ; x2 + w2
        cmp  [bp+18], bx
        jge  overlap_done
        mov  bx, [bp+18]
        add  bx, [bp+14]                ; x1 + w1
        cmp  [bp+10], bx
        jge  overlap_done
        mov  bx, [bp+8]
        add  bx, [bp+4]                 ; y2 + h2
        cmp  [bp+16], bx
        jge  overlap_done
        mov  bx, [bp+16]
        add  bx, [bp+12]                ; y1 + h1
        cmp  [bp+8], bx
        jge  overlap_done
        mov  ax, 1

overlap_done:
        pop  bx
        pop  bp
        ret  16

; --------------------------------------------------------------------------
; WallTurn
; Purpose : for a 16 x 16 walker (enemy or mushroom): if its front side
;           is inside a solid tile, put it back against the wall and turn
;           it around
; Inputs  : [bp+10] address of x (word), [bp+8] address of x fraction (byte)
;           [bp+6] address of direction (byte, 0 = right, 1 = left),
;           [bp+4] y
; Outputs : AX = 1 if it turned, 0 if not
; Changes : AX
; --------------------------------------------------------------------------
WallTurn:
        push bp
        mov  bp, sp
        push bx
        push cx
        push si
        push di

        mov  si, [bp+10]
        mov  bx, [si]                   ; bx = x
        mov  di, [bp+6]                 ; di = address of the direction
        cmp  byte [di], 1
        je   wall_front_ready
        add  bx, 15                     ; moving right: front is x + 15
wall_front_ready:
        mov  cx, [bp+4]
        add  cx, 8                      ; middle height
        push bx
        push cx
        call IsSolidAt
        cmp  ax, 1
        jne  wall_no_turn

        and  bx, 0xFFF0                 ; left side of the wall tile
        cmp  byte [di], 1
        je   wall_was_left
        sub  bx, 16                     ; was going right: stop before the wall
        mov  byte [di], 1               ; now go left
        jmp  wall_store
wall_was_left:
        add  bx, 16                     ; was going left: stop after the wall
        mov  byte [di], 0               ; now go right
wall_store:
        mov  [si], bx
        mov  si, [bp+8]
        mov  byte [si], 0               ; clear the fraction
        mov  ax, 1
        jmp  wall_done

wall_no_turn:
        mov  ax, 0
wall_done:
        pop  di
        pop  si
        pop  cx
        pop  bx
        pop  bp
        ret  8

; --------------------------------------------------------------------------
; FallAndLand
; Purpose : gravity for a 16 x 16 body (enemy or mushroom): add gravity
;           to its vertical speed, move it, and if the tile below is solid
;           put it on top of that tile
; Inputs  : [bp+10] x, [bp+8] address of y (word),
;           [bp+6] address of y fraction (byte), [bp+4] address of speed y
; Outputs : y, y fraction and speed y in memory
; Changes : nothing
; --------------------------------------------------------------------------
FallAndLand:
        push bp
        mov  bp, sp
        push ax
        push bx
        push cx
        push si
        push di

        mov  di, [bp+4]
        mov  ax, [di]                   ; speed y
        add  ax, 0x00AE                 ; gravity
        cmp  ax, 0x0698                 ; max fall speed
        jle  fall_speed_ok
        mov  ax, 0x0698
fall_speed_ok:
        mov  [di], ax
        push word [bp+8]
        push word [bp+6]
        push ax
        call AddSpeed

        mov  si, [bp+8]
        mov  cx, [si]
        add  cx, 16                     ; first pixel below the body
        mov  bx, [bp+10]
        add  bx, 3
        push bx
        push cx
        call IsSolidAt
        cmp  ax, 1
        je   fall_landed
        mov  bx, [bp+10]
        add  bx, 12
        push bx
        push cx
        call IsSolidAt
        cmp  ax, 1
        jne  fall_done
fall_landed:
        and  cx, 0xFFF0                 ; top of the floor tile
        sub  cx, 16
        mov  [si], cx
        mov  si, [bp+6]
        mov  byte [si], 0
        mov  word [di], 0               ; stop falling

fall_done:
        pop  di
        pop  si
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  8

; --------------------------------------------------------------------------
; UpdateEnemies
; Purpose : walk through the enemy table and update every record
; Inputs  : enemy_table
; Outputs : enemy_table
; Changes : nothing
; --------------------------------------------------------------------------
UpdateEnemies:
        push cx
        push si

        mov  si, enemy_table
        mov  cx, 8
update_enemies_loop:
        push si
        call UpdateEnemy
        add  si, 16                     ; next record
        loop update_enemies_loop

        pop  si
        pop  cx
        ret

; --------------------------------------------------------------------------
; UpdateEnemy
; Purpose : one frame for one enemy (Section 5.5)
;           waiting : starts walking when it is within one tile of the screen
;           flat    : counts down, then is removed
;           walking : moves, turns at walls and other enemies,
;                     a koopa also turns at platform edges
;           shell   : a still shell only falls; a sliding shell moves fast,
;                     bounces off walls and removes enemies it touches
;           removed when it falls below the map or is far left of the camera
; Inputs  : [bp+4] address of the enemy record
; Outputs : the record is updated
; Changes : nothing
; --------------------------------------------------------------------------
UpdateEnemy:
        push bp
        mov  bp, sp
        push ax
        push bx
        push cx
        push dx
        push si

        mov  si, [bp+4]
        mov  al, [si+1]                 ; state
        cmp  al, 0
        je   enemy_done                 ; removed
        cmp  al, 1
        je   enemy_waiting
        cmp  al, 3
        je   enemy_flat
        cmp  al, 4
        je   enemy_gravity              ; still shell: no walking

        ; ---------- walking (2) or sliding shell (5): move sideways ----------
        mov  ax, [si+10]                ; speed
        cmp  byte [si+8], 1             ; facing left?
        jne  enemy_speed_ready
        neg  ax
enemy_speed_ready:
        mov  bx, si
        add  bx, 2                      ; address of x
        mov  dx, si
        add  dx, 6                      ; address of x fraction
        push bx
        push dx
        push ax
        call AddSpeed

        mov  cx, si
        add  cx, 8                      ; address of direction
        push bx
        push dx
        push cx
        push word [si+4]
        call WallTurn
        cmp  ax, 1
        je   enemy_meet_others

        ; a walking koopa standing on ground turns at platform edges
        cmp  byte [si], 2
        jne  enemy_meet_others
        cmp  byte [si+1], 2
        jne  enemy_meet_others
        cmp  word [si+12], 0            ; in the air?
        jne  enemy_meet_others
        mov  bx, [si+2]
        cmp  byte [si+8], 1
        je   enemy_edge_point
        add  bx, 15                     ; front foot when walking right
enemy_edge_point:
        mov  cx, [si+4]
        add  cx, 16                     ; just below the front foot
        push bx
        push cx
        call IsSolidAt
        cmp  ax, 1
        je   enemy_meet_others
        xor  byte [si+8], 1             ; no floor ahead: turn around

enemy_meet_others:
        push si
        call EnemyMeetsOthers

enemy_gravity:
        push word [si+2]
        mov  bx, si
        add  bx, 4                      ; address of y
        push bx
        mov  bx, si
        add  bx, 7                      ; address of y fraction
        push bx
        mov  bx, si
        add  bx, 12                     ; address of speed y
        push bx
        call FallAndLand

        cmp  byte [si+9], 0             ; shell grace timer
        je   enemy_check_removal
        dec  byte [si+9]

enemy_check_removal:
        cmp  word [si+4], 192           ; fell below the map
        jge  enemy_remove
        mov  ax, [camera_x]
        sub  ax, 48                     ; more than 32 pixels left of the screen
        cmp  [si+2], ax
        jl   enemy_remove
        jmp  enemy_done

enemy_waiting:
        mov  ax, [camera_x]
        add  ax, 336                    ; right edge of the screen + one tile
        cmp  [si+2], ax
        jge  enemy_done
        mov  byte [si+1], 2             ; start walking
        jmp  enemy_done

enemy_flat:
        dec  byte [si+9]
        jnz  enemy_done
enemy_remove:
        mov  byte [si+1], 0

enemy_done:
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  2

; --------------------------------------------------------------------------
; EnemyMeetsOthers
; Purpose : check one enemy against all others.
;           a sliding shell removes every enemy it touches (+500 each);
;           a walking enemy turns around when it walks into another one
; Inputs  : [bp+4] address of the enemy record
; Outputs : records changed, score
; Changes : nothing
; --------------------------------------------------------------------------
EnemyMeetsOthers:
        push bp
        mov  bp, sp
        push ax
        push cx
        push si
        push di

        mov  si, [bp+4]
        mov  di, enemy_table
        mov  cx, 8
meet_loop:
        cmp  di, si                     ; do not test an enemy with itself
        je   meet_next
        mov  al, [di+1]                 ; state of the other enemy
        cmp  al, 0
        je   meet_next                  ; removed
        cmp  al, 3
        je   meet_next                  ; flat goombas are harmless

        push word [si+2]
        push word [si+4]
        push word 16
        push word 16
        push word [di+2]
        push word [di+4]
        push word 16
        push word 16
        call RectanglesOverlap
        cmp  ax, 0
        je   meet_next

        cmp  byte [si+1], 5             ; am I a sliding shell?
        jne  meet_walker
        mov  byte [di+1], 0             ; the other enemy is defeated
        push word 500
        call AddScore
        jmp  meet_next

meet_walker:
        cmp  byte [si+1], 2             ; only walking enemies turn
        jne  meet_next
        cmp  byte [di+1], 5             ; a sliding shell will remove me anyway
        je   meet_next
        mov  ax, [di+2]
        cmp  byte [si+8], 0
        jne  meet_moving_left
        cmp  ax, [si+2]                 ; moving right and the other is ahead
        jle  meet_next
        mov  byte [si+8], 1
        jmp  meet_next
meet_moving_left:
        cmp  ax, [si+2]                 ; moving left and the other is ahead
        jge  meet_next
        mov  byte [si+8], 0

meet_next:
        add  di, 16
        loop meet_loop

        pop  di
        pop  si
        pop  cx
        pop  ax
        pop  bp
        ret  2

; --------------------------------------------------------------------------
; MarioVsEnemies
; Purpose : test Mario against every walking enemy and every shell
; Inputs  : enemy_table
; Outputs : see MarioTouchEnemy
; Changes : nothing
; --------------------------------------------------------------------------
MarioVsEnemies:
        push cx
        push si

        mov  si, enemy_table
        mov  cx, 8
mario_enemies_loop:
        push si
        call MarioTouchEnemy
        add  si, 16
        loop mario_enemies_loop

        pop  si
        pop  cx
        ret

; --------------------------------------------------------------------------
; MarioTouchEnemy
; Purpose : the collision outcomes of Section 5.6 for one enemy
;           stomp = Mario moving down and in the previous frame his feet
;                   were above the upper half of the enemy
;           walking enemy : stomp -> goomba flat / koopa shell, chain points,
;                           side  -> Mario is hurt
;           still shell   : touched or stomped -> kicked (+400)
;           sliding shell : stomp -> stops, chain points, side -> Mario hurt
;           A shell ignores Mario for 5 frames after it changes (grace).
; Inputs  : [bp+4] address of the enemy record
; Outputs : enemy record, score, hero
; Changes : nothing
; --------------------------------------------------------------------------
MarioTouchEnemy:
        push bp
        mov  bp, sp
        push ax
        push bx
        push dx
        push si

        cmp  word [game_state], 1       ; Mario may already be dying
        jne  touch_done
        mov  si, [bp+4]
        mov  al, [si+1]
        cmp  al, 2
        je   touch_test
        cmp  al, 4
        je   touch_test
        cmp  al, 5
        je   touch_test
        jmp  touch_done

touch_test:
        mov  ax, [mario_x]
        add  ax, 2
        push ax                         ; Mario hitbox: x + 2, y, 12, height
        push word [mario_y]
        push word 12
        push word [mario_height]
        mov  ax, [si+2]
        add  ax, 2
        push ax                         ; enemy hitbox: x + 2, y, 12, 16
        push word [si+4]
        push word 12
        push word 16
        call RectanglesOverlap
        cmp  ax, 0
        je   touch_done

        ; ---------- is it a stomp? dx = 1 if yes ----------
        mov  dx, 0
        mov  ax, [mario_y]
        cmp  ax, [mario_previous_y]     ; moved down in this frame?
        jle  touch_stomp_known          ; (positions, so a bounce from another
                                        ; stomp in this frame does not matter)
        mov  ax, [mario_previous_y]
        add  ax, [mario_height]         ; feet in the previous frame
        mov  bx, [si+4]
        add  bx, 8                      ; upper half of the enemy
        cmp  ax, bx
        jg   touch_stomp_known
        mov  dx, 1
touch_stomp_known:

        cmp  byte [si+1], 4
        je   touch_still_shell
        cmp  dx, 1
        je   touch_stomp

        ; ---------- side contact ----------
        cmp  byte [si+9], 0             ; a shell that was just kicked
        jne  touch_done
        call HurtMario
        jmp  touch_done

touch_stomp:
        call AwardStomp
        call BounceMario
        cmp  byte [si], 1               ; goomba?
        jne  touch_make_shell
        mov  byte [si+1], 3             ; flat
        mov  byte [si+9], 18            ; for one second
        jmp  touch_done
touch_make_shell:
        mov  byte [si+1], 4             ; koopa or sliding shell -> still shell
        mov  byte [si+9], 5             ; grace frames
        jmp  touch_done

touch_still_shell:
        cmp  byte [si+9], 0             ; still in its grace frames?
        jne  touch_done
        mov  byte [si+1], 5             ; kick: the shell slides
        mov  word [si+10], 0x04F2
        mov  byte [si+9], 5             ; it ignores Mario for 5 frames
        mov  byte [si+8], 1             ; slide left ...
        mov  ax, [mario_x]
        cmp  ax, [si+2]
        jge  touch_kicked
        mov  byte [si+8], 0             ; ... or right if Mario is on the left
touch_kicked:
        push word 400
        call AddScore
        cmp  dx, 1
        jne  touch_done
        call BounceMario

touch_done:
        pop  si
        pop  dx
        pop  bx
        pop  ax
        pop  bp
        ret  2

; --------------------------------------------------------------------------
; AwardStomp
; Purpose : stomp chain points: 100, 200, 400, 500, 800, 1000, 2000,
;           4000, 5000, 8000, then an extra life for every further stomp
; Inputs  : stomp_chain
; Outputs : score or lives, stomp_chain + 1
; Changes : nothing
; --------------------------------------------------------------------------
AwardStomp:
        push bx

        mov  bx, [stomp_chain]
        cmp  bx, 10
        jb   stomp_give_points
        call AddLife                    ; 11th stomp and more: 1-UP
        jmp  stomp_count
stomp_give_points:
        shl  bx, 1                      ; word table
        push word [stomp_points + bx]
        call AddScore
stomp_count:
        inc  word [stomp_chain]

        pop  bx
        ret

; --------------------------------------------------------------------------
; SpawnMushroom
; Purpose : a mushroom appears on top of its block and moves right
; Inputs  : [bp+6] world x, [bp+4] world y
; Outputs : mushroom variables
; Changes : nothing
; --------------------------------------------------------------------------
SpawnMushroom:
        push bp
        mov  bp, sp
        push ax

        mov  word [mushroom_active], 1
        mov  ax, [bp+6]
        mov  [mushroom_x], ax
        mov  ax, [bp+4]
        mov  [mushroom_y], ax
        mov  byte [mushroom_x_fraction], 0
        mov  byte [mushroom_y_fraction], 0
        mov  word [mushroom_speed_y], 0
        mov  byte [mushroom_direction], 0

        pop  ax
        pop  bp
        ret  4

; --------------------------------------------------------------------------
; UpdateMushroom
; Purpose : move the mushroom: sideways, turn at walls, gravity.
;           It disappears in a pit or far left of the screen.
; Inputs  : mushroom variables
; Outputs : mushroom variables
; Changes : nothing
; --------------------------------------------------------------------------
UpdateMushroom:
        push ax

        cmp  word [mushroom_active], 1
        jne  mushroom_update_done

        mov  ax, 0x01A6                 ; mushroom speed
        cmp  byte [mushroom_direction], 1
        jne  mushroom_speed_ready
        neg  ax
mushroom_speed_ready:
        push mushroom_x
        push mushroom_x_fraction
        push ax
        call AddSpeed

        push mushroom_x
        push mushroom_x_fraction
        push mushroom_direction
        push word [mushroom_y]
        call WallTurn

        push word [mushroom_x]
        push mushroom_y
        push mushroom_y_fraction
        push mushroom_speed_y
        call FallAndLand

        cmp  word [mushroom_y], 192     ; fell into a pit
        jge  mushroom_remove
        mov  ax, [camera_x]
        sub  ax, 48
        cmp  [mushroom_x], ax           ; left far behind
        jge  mushroom_update_done
mushroom_remove:
        mov  word [mushroom_active], 0

mushroom_update_done:
        pop  ax
        ret

; --------------------------------------------------------------------------
; MarioVsMushroom
; Purpose : Mario takes the mushroom: +1000 and Small becomes Super
; Inputs  : mushroom and hero variables
; Outputs : score, hero
; Changes : nothing
; --------------------------------------------------------------------------
MarioVsMushroom:
        push ax

        cmp  word [mushroom_active], 1
        jne  mario_mushroom_done
        mov  ax, [mario_x]
        add  ax, 2
        push ax
        push word [mario_y]
        push word 12
        push word [mario_height]
        mov  ax, [mushroom_x]
        add  ax, 2
        push ax
        push word [mushroom_y]
        push word 12
        push word 16
        call RectanglesOverlap
        cmp  ax, 0
        je   mario_mushroom_done

        mov  word [mushroom_active], 0
        push word 1000
        call AddScore
        call GrowMario

mario_mushroom_done:
        pop  ax
        ret

; --------------------------------------------------------------------------
; UpdatePopupCoin
; Purpose : move the coin that pops out of a "?" block up for 8 frames
; Inputs  : popup_timer, popup_y
; Outputs : popup_timer, popup_y
; Changes : nothing
; --------------------------------------------------------------------------
UpdatePopupCoin:
        cmp  word [popup_timer], 0
        je   popup_done
        dec  word [popup_timer]
        sub  word [popup_y], 3
popup_done:
        ret

; --------------------------------------------------------------------------
; DrawEnemies
; Purpose : draw every enemy that is on the screen
;           (screen x = world x - camera_x, drawn only if -16 < x < 320)
;           goombas flip every 4 frames to look like they walk;
;           koopas face the way they walk
; Inputs  : enemy_table, camera_x, frame_count
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawEnemies:
        push ax
        push bx
        push cx
        push dx
        push si

        mov  si, enemy_table
        mov  cx, 8
draw_enemy_loop:
        cmp  byte [si+1], 0             ; removed
        je   draw_enemy_next
        mov  ax, [si+2]
        sub  ax, [camera_x]             ; screen x
        cmp  ax, -16
        jle  draw_enemy_next
        cmp  ax, 320
        jge  draw_enemy_next

        mov  dx, 0                      ; dx = mirror
        cmp  byte [si], 1
        jne  draw_enemy_koopa
        mov  bx, goomba_flat
        cmp  byte [si+1], 3
        je   draw_enemy_picture
        mov  bx, goomba_walk
        mov  dx, [frame_count]
        shr  dx, 2
        and  dx, 1                      ; mirror on and off every 4 frames
        jmp  draw_enemy_picture
draw_enemy_koopa:
        mov  bx, shell
        cmp  byte [si+1], 4             ; states 4 and 5 are shells
        jae  draw_enemy_picture
        mov  bx, koopa_walk
        mov  dl, [si+8]                 ; picture faces right, mirror if left
draw_enemy_picture:
        push ax
        push word [si+4]
        push bx
        push word 16
        push dx
        call DrawSprite

draw_enemy_next:
        add  si, 16
        loop draw_enemy_loop

        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; DrawItems
; Purpose : draw the mushroom and the popping coin if they are active
; Inputs  : mushroom and popup variables, camera_x
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawItems:
        push ax

        cmp  word [mushroom_active], 1
        jne  draw_items_coin
        mov  ax, [mushroom_x]
        sub  ax, [camera_x]
        push ax
        push word [mushroom_y]
        push mushroom
        push word 16
        push word 0
        call DrawSprite

draw_items_coin:
        cmp  word [popup_timer], 0
        je   draw_items_done
        mov  ax, [popup_x]
        sub  ax, [camera_x]
        push ax
        push word [popup_y]
        push coin_tile
        push word 16
        push word 0
        call DrawSprite

draw_items_done:
        pop  ax
        ret
