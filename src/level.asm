; ==========================================================================
; LEVEL.ASM  -  map lookup, map reset, map drawing and camera
;               (Modules 3 and 6)
;
; The map is 60 columns x 12 rows, one byte per tile, stored row by row.
; Tile (column, row) is at  level_working + row * 60 + column.
; row * 60 is worked out with shifts: row * 64 - row * 4.
; ==========================================================================

; --------------------------------------------------------------------------
; GetMapTile
; Purpose : read a tile from the working map by column and row
; Inputs  : [bp+6] column (0-59), [bp+4] row (0-11)
; Outputs : AX = tile code
; Changes : AX
; --------------------------------------------------------------------------
GetMapTile:
        push bp
        mov  bp, sp
        push bx
        push si

        mov  bx, [bp+4]
        shl  bx, 2                      ; row * 4
        mov  si, [bp+4]
        shl  si, 6                      ; row * 64
        sub  si, bx                     ; row * 60
        add  si, [bp+6]                 ; + column
        mov  al, [level_working + si]
        mov  ah, 0

        pop  si
        pop  bx
        pop  bp
        ret  4

; --------------------------------------------------------------------------
; SetMapTile
; Purpose : change a tile in the working map (the original never changes)
; Inputs  : [bp+8] column, [bp+6] row, [bp+4] new tile code
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
SetMapTile:
        push bp
        mov  bp, sp
        push ax
        push bx
        push si

        mov  bx, [bp+6]
        shl  bx, 2                      ; row * 4
        mov  si, [bp+6]
        shl  si, 6                      ; row * 64
        sub  si, bx                     ; row * 60
        add  si, [bp+8]                 ; + column
        mov  al, [bp+4]
        mov  [level_working + si], al

        pop  si
        pop  bx
        pop  ax
        pop  bp
        ret  6

; --------------------------------------------------------------------------
; GetTile
; Purpose : find the tile under a pixel of the world. All collision and
;           block logic uses this procedure.
;           Above the map or below it (y < 0 or y >= 192) = sky (0).
;           Left of the level or right of it = ground (1), a wall.
; Inputs  : [bp+6] world x in pixels, [bp+4] world y in pixels
; Outputs : AX = tile code
; Changes : AX
; --------------------------------------------------------------------------
GetTile:
        push bp
        mov  bp, sp
        push bx
        push cx

        mov  ax, 0                      ; sky, if y is outside the map
        mov  cx, [bp+4]
        cmp  cx, 0
        jl   get_tile_done
        cmp  cx, 192
        jge  get_tile_done

        mov  ax, 1                      ; wall, if x is outside the level
        mov  bx, [bp+6]
        cmp  bx, 0
        jl   get_tile_done
        cmp  bx, 960
        jge  get_tile_done

        shr  bx, 4                      ; column = x / 16
        shr  cx, 4                      ; row = y / 16
        push bx
        push cx
        call GetMapTile                 ; AX = tile code

get_tile_done:
        pop  cx
        pop  bx
        pop  bp
        ret  4

; --------------------------------------------------------------------------
; IsSolidAt
; Purpose : tell whether the tile under a world pixel is solid.
;           Solid tiles are codes 1 to 10. Sky, coin and pole are not.
; Inputs  : [bp+6] world x, [bp+4] world y
; Outputs : AX = 1 if solid, 0 if not
; Changes : AX
; --------------------------------------------------------------------------
IsSolidAt:
        push bp
        mov  bp, sp

        push word [bp+6]
        push word [bp+4]
        call GetTile
        cmp  ax, 1
        jb   not_solid                  ; 0 = sky
        cmp  ax, 10
        ja   not_solid                  ; 11, 12, 13 = coin and pole
        mov  ax, 1
        jmp  is_solid_done
not_solid:
        mov  ax, 0
is_solid_done:
        pop  bp
        ret  4

; --------------------------------------------------------------------------
; ResetMap
; Purpose : copy the original level over the working level with one
;           block move (REP MOVSB), so blocks, bricks and coins come back
; Inputs  : none
; Outputs : level_working = level_original
; Changes : nothing
; --------------------------------------------------------------------------
ResetMap:
        push cx
        push si
        push di
        push es

        push ds
        pop  es                         ; both maps are in our segment
        mov  si, level_original
        mov  di, level_working
        mov  cx, 720                    ; 60 x 12 bytes
        cld
        rep  movsb

        pop  es
        pop  di
        pop  si
        pop  cx
        ret

; --------------------------------------------------------------------------
; DrawMap
; Purpose : draw the visible part of the map: 20 columns plus one extra
;           partial column. First column = camera_x / 16, and it starts
;           at screen x = -(camera_x mod 16) so the map scrolls one pixel
;           at a time. Row 0 is the HUD and is not drawn.
; Inputs  : camera_x, level_working
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawMap:
        push ax
        push bx
        push cx
        push dx
        push si
        push di

        mov  si, [camera_x]
        shr  si, 4                      ; si = first map column
        mov  dx, [camera_x]
        and  dx, 15                     ; camera_x mod 16 (mask)
        neg  dx                         ; dx = screen x of the first column
        mov  cx, 21                     ; 20 columns + 1 partial column

map_column_loop:
        cmp  si, 60                     ; past the end of the level?
        jae  map_done
        mov  bx, 1                      ; bx = row, start below the HUD
map_row_loop:
        push si
        push bx
        call GetMapTile                 ; AX = tile code
        cmp  ax, 0
        je   map_next_row               ; sky is already there
        mov  di, bx
        shl  di, 4                      ; screen y = row * 16
        push dx
        push di
        push ax
        call DrawTile
map_next_row:
        inc  bx
        cmp  bx, 12
        jb   map_row_loop

        inc  si                         ; next map column
        add  dx, 16                     ; 16 pixels further right
        loop map_column_loop

map_done:
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        ret

; --------------------------------------------------------------------------
; UpdateCamera
; Purpose : the camera rule of Section 5.3, done once per frame after
;           Mario has moved:
;           1. screen_x = mario_x - camera_x
;           2. if screen_x > 160, new camera = mario_x - 160
;           3. the camera never goes past 640 (level width - 320)
;           4. the camera never moves back to the left
;           5. Mario cannot go left of the screen (invisible wall)
;           6. Mario cannot go past the right end of the level (x 944)
; Inputs  : mario_x, camera_x
; Outputs : camera_x, and mario_x / mario_speed_x if Mario hit an edge
; Changes : nothing
; --------------------------------------------------------------------------
UpdateCamera:
        push ax

        mov  ax, [mario_x]
        sub  ax, [camera_x]             ; Mario's screen x
        cmp  ax, 160
        jle  camera_left_wall           ; left of the middle: no scrolling

        mov  ax, [mario_x]
        sub  ax, 160                    ; camera that keeps Mario at x 160
        cmp  ax, 640
        jle  camera_limit_ok
        mov  ax, 640                    ; last camera position
camera_limit_ok:
        cmp  ax, [camera_x]
        jle  camera_left_wall           ; never scroll back
        mov  [camera_x], ax

camera_left_wall:
        mov  ax, [camera_x]
        cmp  [mario_x], ax
        jge  camera_right_end
        mov  [mario_x], ax              ; stop Mario at the left screen edge
        mov  word [mario_speed_x], 0
        mov  byte [mario_x_fraction], 0

camera_right_end:
        cmp  word [mario_x], 944        ; 960 - 16: last position in the level
        jle  camera_done
        mov  word [mario_x], 944
        mov  word [mario_speed_x], 0
        mov  byte [mario_x_fraction], 0

camera_done:
        pop  ax
        ret
