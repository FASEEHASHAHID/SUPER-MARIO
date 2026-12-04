; ==========================================================================
; PLAYER.ASM  -  hero movement, physics, collisions, blocks and coins
;                (Modules 9, 10 and 12)
;
; Speeds are 8.8 fixed point: high byte = whole pixels, low byte = 1/256.
; The game runs at 18.2 frames per second (one frame per timer tick), so
; the suggested 30 fps constants of Appendix A.5 were scaled:
;   speeds x 1.65 and accelerations x 2.72 (= 1.65 x 1.65)
;
;   walk acceleration   0057h  (0.34 px/frame per frame)
;   friction            002Bh  (0.17)
;   max walk speed      0279h  (2.47 px/frame)
;   max run speed       041Fh  (4.12)
;   gravity             00AEh  (0.68)
;   jump start speed    F600h  (-10.0, about 4.2 tiles high)
;   jump cut-off speed  FCB4h  (-3.3)
;   max fall speed      0698h  (6.6)
;   stomp bounce        FB0Eh  (-4.9), F800h (-8.0) if Space is held
;
; Mario's hitbox is 12 pixels wide: from x+2 to x+13.
; ==========================================================================

; --------------------------------------------------------------------------
; AddSpeed
; Purpose : add an 8.8 speed to a position that is stored as a pixel
;           word plus a fraction byte. The fraction is added first; its
;           carry goes into the pixel word with ADC.
;           Example: speed FE80h = -1.5 -> whole part FEh (-2), fraction 80h.
; Inputs  : [bp+8] address of the position word,
;           [bp+6] address of the fraction byte, [bp+4] speed (8.8)
; Outputs : the position and fraction in memory are updated
; Changes : nothing
; --------------------------------------------------------------------------
AddSpeed:
        push bp
        mov  bp, sp
        push ax
        push bx
        push si

        mov  ax, [bp+4]
        mov  bl, al                     ; bl = fraction part of the speed
        mov  al, ah                     ; al = whole pixels (signed byte)
        mov  ah, 0
        test al, 0x80                   ; negative?
        jz   add_speed_positive
        mov  ah, 0xFF                   ; extend the sign into AH
add_speed_positive:
        mov  si, [bp+6]
        add  [si], bl                   ; add the fractions, carry = 1 on overflow
        mov  si, [bp+8]                 ; (MOV does not change the carry flag)
        adc  [si], ax                   ; position = position + pixels + carry

        pop  si
        pop  bx
        pop  ax
        pop  bp
        ret  6

; --------------------------------------------------------------------------
; UpdateMario
; Purpose : one frame of hero movement (Section 5.2):
;           left / right with acceleration, run with Shift, friction,
;           jump only from the ground, variable jump height, gravity,
;           then move one axis at a time with tile collision, then
;           collect coins that Mario touches.
; Inputs  : key_state, hero variables
; Outputs : hero variables updated
; Changes : nothing
; --------------------------------------------------------------------------
UpdateMario:
        push ax
        push bx

        mov  ax, [mario_y]
        mov  [mario_previous_y], ax     ; needed for the stomp test

        ; ---------- speed limit: walk, or run if Left Shift is held ----------
        mov  bx, 0x0279                 ; max walk speed
        cmp  byte [key_state + 0x2A], 1
        jne  mario_limit_ready
        mov  bx, 0x041F                 ; max run speed
mario_limit_ready:

        ; ---------- left / right keys ----------
        cmp  byte [key_state + 0x4D], 1 ; right arrow
        je   mario_right_key
        cmp  byte [key_state + 0x4B], 1 ; left arrow
        je   mario_left_key
        jmp  mario_no_key

mario_right_key:
        mov  word [mario_facing_left], 0
        mov  ax, [mario_speed_x]
        cmp  ax, 0
        jge  mario_speed_up_right
        add  ax, 0x0057                 ; moving left: brake (extra step)
mario_speed_up_right:
        add  ax, 0x0057
        cmp  ax, bx                     ; above the limit?
        jle  mario_store_speed_x
        mov  ax, bx
        jmp  mario_store_speed_x

mario_left_key:
        mov  word [mario_facing_left], 1
        mov  ax, [mario_speed_x]
        cmp  ax, 0
        jle  mario_speed_up_left
        sub  ax, 0x0057                 ; moving right: brake (extra step)
mario_speed_up_left:
        sub  ax, 0x0057
        neg  bx                         ; limit to the left is -limit
        cmp  ax, bx
        jge  mario_store_speed_x
        mov  ax, bx
        jmp  mario_store_speed_x

mario_no_key:                           ; friction slows Mario down to 0
        mov  ax, [mario_speed_x]
        cmp  ax, 0
        je   mario_store_speed_x
        jl   mario_friction_left
        sub  ax, 0x002B
        jge  mario_store_speed_x
        mov  ax, 0
        jmp  mario_store_speed_x
mario_friction_left:
        add  ax, 0x002B
        jle  mario_store_speed_x
        mov  ax, 0

mario_store_speed_x:
        mov  [mario_speed_x], ax

        ; ---------- jump ----------
        cmp  byte [key_state + 0x39], 1 ; space held?
        jne  mario_space_up
        cmp  word [jump_was_held], 1    ; must be a new press
        je   mario_jump_done
        cmp  word [mario_on_ground], 1  ; only from solid ground
        jne  mario_jump_done
        mov  word [mario_speed_y], 0xF600
        mov  word [mario_on_ground], 0
        jmp  mario_jump_done
mario_space_up:                         ; variable jump height
        mov  ax, [mario_speed_y]
        cmp  ax, 0xFCB4                 ; rising faster than the cut-off?
        jge  mario_jump_done
        mov  word [mario_speed_y], 0xFCB4
mario_jump_done:
        mov  al, [key_state + 0x39]
        mov  ah, 0
        mov  [jump_was_held], ax

        ; ---------- gravity ----------
        mov  ax, [mario_speed_y]
        add  ax, 0x00AE
        cmp  ax, 0x0698                 ; max fall speed
        jle  mario_fall_ok
        mov  ax, 0x0698
mario_fall_ok:
        mov  [mario_speed_y], ax

        ; ---------- move one axis at a time ----------
        call MoveMarioHorizontal
        call MoveMarioVertical
        call CollectMapCoins

        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; IsSideBlocked
; Purpose : test three points down one side of a body (top, middle,
;           bottom) to see if any of them is inside a solid tile
; Inputs  : [bp+8] world x of the side, [bp+6] top y, [bp+4] height
; Outputs : AX = 1 if blocked, 0 if free
; Changes : AX
; --------------------------------------------------------------------------
IsSideBlocked:
        push bp
        mov  bp, sp
        push bx

        push word [bp+8]                ; top point
        push word [bp+6]
        call IsSolidAt
        cmp  ax, 1
        je   side_blocked_done

        mov  bx, [bp+4]
        shr  bx, 1
        add  bx, [bp+6]                 ; middle point: top + height / 2
        push word [bp+8]
        push bx
        call IsSolidAt
        cmp  ax, 1
        je   side_blocked_done

        mov  bx, [bp+6]
        add  bx, [bp+4]
        dec  bx                         ; bottom point: top + height - 1
        push word [bp+8]
        push bx
        call IsSolidAt

side_blocked_done:
        pop  bx
        pop  bp
        ret  6

; --------------------------------------------------------------------------
; MoveMarioHorizontal
; Purpose : move Mario by his horizontal speed. If his front side is now
;           inside a wall, put him back against the wall and stop him.
; Inputs  : hero variables
; Outputs : mario_x, mario_x_fraction, mario_speed_x
; Changes : nothing
; --------------------------------------------------------------------------
MoveMarioHorizontal:
        push ax
        push bx

        push mario_x
        push mario_x_fraction
        push word [mario_speed_x]
        call AddSpeed

        mov  ax, [mario_speed_x]
        cmp  ax, 0
        je   horizontal_done
        jl   horizontal_left

        mov  bx, [mario_x]              ; moving right: test x + 13
        add  bx, 13
        push bx
        push word [mario_y]
        push word [mario_height]
        call IsSideBlocked
        cmp  ax, 0
        je   horizontal_done
        and  bx, 0xFFF0                 ; left side of the wall tile
        sub  bx, 14                     ; so that x + 13 is just before it
        mov  [mario_x], bx
        jmp  horizontal_stop

horizontal_left:
        mov  bx, [mario_x]              ; moving left: test x + 2
        add  bx, 2
        push bx
        push word [mario_y]
        push word [mario_height]
        call IsSideBlocked
        cmp  ax, 0
        je   horizontal_done
        and  bx, 0xFFF0                 ; left side of the wall tile
        add  bx, 14                     ; so that x + 2 is just after it
        mov  [mario_x], bx

horizontal_stop:
        mov  word [mario_speed_x], 0
        mov  byte [mario_x_fraction], 0

horizontal_done:
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; MoveMarioVertical
; Purpose : move Mario by his vertical speed.
;           Falling: if the tile under his feet is solid, put him on top
;           of it (on ground, stomp chain = 0).
;           Rising: if the tile above his head is solid, stop him and
;           trigger the block under the centre of his head.
; Inputs  : hero variables
; Outputs : mario_y, mario_y_fraction, mario_speed_y, mario_on_ground,
;           stomp_chain
; Changes : nothing
; --------------------------------------------------------------------------
MoveMarioVertical:
        push ax
        push bx
        push cx
        push dx

        push mario_y
        push mario_y_fraction
        push word [mario_speed_y]
        call AddSpeed

        mov  word [mario_on_ground], 0
        mov  cx, [mario_x]
        add  cx, 3                      ; cx = left test x
        mov  dx, [mario_x]
        add  dx, 12                     ; dx = right test x

        cmp  word [mario_speed_y], 0
        jl   vertical_rising

        ; ---------- falling (or standing): test just below the feet ----------
        mov  bx, [mario_y]
        add  bx, [mario_height]         ; bx = first pixel below the feet
        push cx
        push bx
        call IsSolidAt
        cmp  ax, 1
        je   vertical_landed
        push dx
        push bx
        call IsSolidAt
        cmp  ax, 1
        jne  vertical_done
vertical_landed:
        and  bx, 0xFFF0                 ; top of the floor tile
        sub  bx, [mario_height]
        mov  [mario_y], bx              ; stand on top of it
        mov  byte [mario_y_fraction], 0
        mov  word [mario_speed_y], 0
        mov  word [mario_on_ground], 1
        mov  word [stomp_chain], 0
        jmp  vertical_done

        ; ---------- rising: test the head ----------
vertical_rising:
        mov  bx, [mario_y]
        push cx
        push bx
        call IsSolidAt
        cmp  ax, 1
        je   vertical_head_hit
        push dx
        push bx
        call IsSolidAt
        cmp  ax, 1
        jne  vertical_done
vertical_head_hit:
        ; the block that reacts is the one under the centre of the head
        mov  ax, [mario_x]
        add  ax, 8
        push ax
        push bx
        call IsSolidAt
        cmp  ax, 1
        jne  vertical_head_stop
        mov  ax, [mario_x]
        add  ax, 8
        shr  ax, 4                      ; column of the block
        mov  cx, bx
        shr  cx, 4                      ; row of the block
        push ax
        push cx
        call HitBlock
vertical_head_stop:
        and  bx, 0xFFF0
        add  bx, 16                     ; just below the block
        mov  [mario_y], bx
        mov  byte [mario_y_fraction], 0
        mov  word [mario_speed_y], 0

vertical_done:
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; HitBlock
; Purpose : a block was hit from below (Section 5.9)
;           brick    : Super Mario breaks it (+50), Small Mario: nothing
;           "?" coin : becomes empty, coin pops out, +200, coins + 1
;           "?" mush : becomes empty, a mushroom appears on top
; Inputs  : [bp+6] column, [bp+4] row
; Outputs : working map changed, score / coins / mushroom
; Changes : nothing
; --------------------------------------------------------------------------
HitBlock:
        push bp
        mov  bp, sp
        push ax
        push bx

        push word [bp+6]
        push word [bp+4]
        call GetMapTile
        cmp  ax, 2
        je   hit_brick
        cmp  ax, 3
        je   hit_coin_block
        cmp  ax, 4
        je   hit_mushroom_block
        jmp  hit_block_done

hit_brick:
        cmp  word [mario_hp], 2         ; only Super Mario breaks bricks
        jne  hit_block_done
        push word [bp+6]
        push word [bp+4]
        push word 0                     ; brick becomes sky
        call SetMapTile
        push word 50
        call AddScore
        jmp  hit_block_done

hit_coin_block:
        push word [bp+6]
        push word [bp+4]
        push word 5                     ; becomes an empty block
        call SetMapTile
        push word 200
        call AddScore
        call AddCoin
        mov  ax, [bp+6]
        shl  ax, 4
        mov  [popup_x], ax              ; coin pops out above the block
        mov  ax, [bp+4]
        shl  ax, 4
        sub  ax, 16
        mov  [popup_y], ax
        mov  word [popup_timer], 8
        jmp  hit_block_done

hit_mushroom_block:
        push word [bp+6]
        push word [bp+4]
        push word 5                     ; becomes an empty block
        call SetMapTile
        mov  ax, [bp+6]
        shl  ax, 4                      ; x of the block
        mov  bx, [bp+4]
        shl  bx, 4
        sub  bx, 16                     ; on top of the block
        push ax
        push bx
        call SpawnMushroom

hit_block_done:
        pop  bx
        pop  ax
        pop  bp
        ret  4

; --------------------------------------------------------------------------
; CollectCoinAt
; Purpose : if the tile under a world pixel is a coin, take it:
;           tile becomes sky, +200 points, coins + 1
; Inputs  : [bp+6] world x, [bp+4] world y
; Outputs : working map, score, coins
; Changes : nothing
; --------------------------------------------------------------------------
CollectCoinAt:
        push bp
        mov  bp, sp
        push ax
        push bx
        push cx

        push word [bp+6]
        push word [bp+4]
        call GetTile
        cmp  ax, 11                     ; coin tile?
        jne  collect_coin_done
        mov  bx, [bp+6]
        shr  bx, 4                      ; column
        mov  cx, [bp+4]
        shr  cx, 4                      ; row
        push bx
        push cx
        push word 0
        call SetMapTile
        push word 200
        call AddScore
        call AddCoin

collect_coin_done:
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  4

; --------------------------------------------------------------------------
; CollectMapCoins
; Purpose : test six points of Mario's hitbox (left and right side at the
;           top, middle and bottom) for coin tiles
; Inputs  : hero variables
; Outputs : coins collected
; Changes : nothing
; --------------------------------------------------------------------------
CollectMapCoins:
        push ax
        push bx
        push cx
        push dx

        mov  ax, [mario_x]
        add  ax, 3                      ; ax = left x
        mov  bx, [mario_x]
        add  bx, 12                     ; bx = right x
        mov  cx, [mario_y]              ; cx = top y
        mov  dx, [mario_height]
        shr  dx, 1
        add  dx, cx                     ; dx = middle y

        push ax
        push cx
        call CollectCoinAt
        push bx
        push cx
        call CollectCoinAt
        push ax
        push dx
        call CollectCoinAt
        push bx
        push dx
        call CollectCoinAt

        add  cx, [mario_height]
        dec  cx                         ; cx = bottom y
        push ax
        push cx
        call CollectCoinAt
        push bx
        push cx
        call CollectCoinAt

        pop  dx
        pop  cx
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; HurtMario
; Purpose : Mario touched an enemy without stomping it (Section 5.7)
;           invulnerable : nothing happens
;           Super (HP 2) : becomes Small (HP 1), feet stay in place,
;                          blinks for 2 seconds (36 frames)
;           Small (HP 1) : dies
; Inputs  : hero variables
; Outputs : hero variables, maybe the DYING state
; Changes : nothing
; --------------------------------------------------------------------------
HurtMario:
        cmp  word [invulnerable_timer], 0
        jne  hurt_done
        cmp  word [mario_hp], 2
        jne  hurt_dies
        mov  word [mario_hp], 1
        mov  word [mario_height], 16
        add  word [mario_y], 16         ; y_top = y_feet - new height
        mov  word [invulnerable_timer], 36
        jmp  hurt_done
hurt_dies:
        push word 1                     ; 1 = jump up first
        call StartDeath
hurt_done:
        ret

; --------------------------------------------------------------------------
; StartDeath
; Purpose : Mario dies: switch to the DYING state. For an enemy or the
;           clock he first hops up; in a pit he just keeps falling.
; Inputs  : [bp+4] 1 = hop up first, 0 = no hop (pit)
; Outputs : game_state = 3, hero speed
; Changes : nothing
; --------------------------------------------------------------------------
StartDeath:
        push bp
        mov  bp, sp

        mov  word [game_state], 3       ; DYING
        mov  word [state_timer], 27     ; at least 1.5 seconds of animation
        mov  word [mario_speed_x], 0
        mov  word [mario_speed_y], 0
        cmp  word [bp+4], 1
        jne  start_death_done
        mov  word [mario_speed_y], 0xF800   ; hop up about 48 pixels
start_death_done:
        pop  bp
        ret  2

; --------------------------------------------------------------------------
; BounceMario
; Purpose : bounce up after a stomp, higher if Space is held
; Inputs  : key_state
; Outputs : mario_speed_y, mario_on_ground
; Changes : nothing
; --------------------------------------------------------------------------
BounceMario:
        mov  word [mario_speed_y], 0xFB0E
        cmp  byte [key_state + 0x39], 1
        jne  bounce_done
        mov  word [mario_speed_y], 0xF800
bounce_done:
        mov  word [mario_on_ground], 0
        ret

; --------------------------------------------------------------------------
; GrowMario
; Purpose : Small Mario becomes Super Mario (HP 2), feet stay in place
; Inputs  : hero variables
; Outputs : mario_hp, mario_height, mario_y
; Changes : nothing
; --------------------------------------------------------------------------
GrowMario:
        cmp  word [mario_hp], 2         ; already Super: nothing to change
        je   grow_done
        mov  word [mario_hp], 2
        mov  word [mario_height], 32
        sub  word [mario_y], 16         ; y_top = y_feet - new height
grow_done:
        ret

; --------------------------------------------------------------------------
; CheckFlagPole
; Purpose : if Mario touches the pole (tile 12 or 13) give points by the
;           row of his feet and start the win sequence (Section 5.11)
;           rows 2-3: 5000, 4: 2000, 5: 800, 6-7: 400, 8 and lower: 100
; Inputs  : hero variables
; Outputs : score, game_state = 5 when touched
; Changes : nothing
; --------------------------------------------------------------------------
CheckFlagPole:
        push ax
        push bx
        push cx

        mov  bx, [mario_x]
        add  bx, 14                     ; just right of the hitbox
        push bx
        call IsPoleOnSide
        cmp  ax, 1
        je   flag_touched
        mov  bx, [mario_x]
        add  bx, 1                      ; just left of the hitbox
        push bx
        call IsPoleOnSide
        cmp  ax, 1
        jne  flag_done

flag_touched:
        mov  cx, [mario_y]
        add  cx, [mario_height]
        dec  cx
        shr  cx, 4                      ; cx = row of Mario's feet
        mov  ax, 5000
        cmp  cx, 3
        jle  flag_give_points
        mov  ax, 2000
        cmp  cx, 4
        je   flag_give_points
        mov  ax, 800
        cmp  cx, 5
        je   flag_give_points
        mov  ax, 400
        cmp  cx, 7
        jle  flag_give_points
        mov  ax, 100
flag_give_points:
        push ax
        call AddScore

        mov  word [game_state], 5       ; WIN SEQUENCE
        mov  word [win_phase], 0
        mov  word [mario_x], 922        ; hold the pole (pole is at x 935)
        mov  word [mario_facing_left], 0
        mov  word [mario_speed_x], 0
        mov  word [mario_speed_y], 0
        mov  word [invulnerable_timer], 0

flag_done:
        pop  cx
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; IsPoleOnSide
; Purpose : test the top, middle and bottom of one side of Mario for a
;           pole tile (12 or 13)
; Inputs  : [bp+4] world x of the side to test
; Outputs : AX = 1 if a pole tile is there, 0 if not
; Changes : AX
; --------------------------------------------------------------------------
IsPoleOnSide:
        push bp
        mov  bp, sp
        push cx

        push word [bp+4]
        push word [mario_y]             ; top
        call IsPoleAt
        cmp  ax, 1
        je   pole_side_done

        mov  cx, [mario_height]
        shr  cx, 1
        add  cx, [mario_y]              ; middle
        push word [bp+4]
        push cx
        call IsPoleAt
        cmp  ax, 1
        je   pole_side_done

        mov  cx, [mario_y]
        add  cx, [mario_height]
        dec  cx                         ; bottom
        push word [bp+4]
        push cx
        call IsPoleAt

pole_side_done:
        pop  cx
        pop  bp
        ret  2

; --------------------------------------------------------------------------
; IsPoleAt
; Purpose : tell whether the tile under a world pixel is a pole tile
; Inputs  : [bp+6] world x, [bp+4] world y
; Outputs : AX = 1 if the tile is 12 or 13, 0 if not
; Changes : AX
; --------------------------------------------------------------------------
IsPoleAt:
        push bp
        mov  bp, sp

        push word [bp+6]
        push word [bp+4]
        call GetTile
        cmp  ax, 12
        jb   not_pole
        cmp  ax, 13
        ja   not_pole
        mov  ax, 1
        jmp  is_pole_done
not_pole:
        mov  ax, 0
is_pole_done:
        pop  bp
        ret  4
