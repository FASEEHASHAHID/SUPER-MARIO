; ==========================================================================
; GRAPHICS.ASM  -  palette, frame buffer and drawing (Modules 2, 4 and 5)
;
; Everything is drawn into the frame buffer (segment buffer_segment).
; At the end of a frame CopyBufferToScreen moves it to video memory
; (segment A000h) in one block move, so the screen never flickers.
; Offset of pixel (x, y) = y * 320 + x = y * 256 + y * 64 + x.
; ==========================================================================

; --------------------------------------------------------------------------
; SetPalette
; Purpose : load our 18 colours into the VGA palette through the ports
;           3C8h (first colour number) and 3C9h (red, green, blue values).
; Inputs  : none (uses the palette_colours table)
; Outputs : none
; Changes : nothing (all registers saved)
; --------------------------------------------------------------------------
SetPalette:
        push ax
        push cx
        push dx
        push si

        mov  dx, 0x03C8
        mov  al, 0                      ; start writing at colour 0
        out  dx, al
        mov  dx, 0x03C9
        mov  si, palette_colours
        mov  cx, 54                     ; 18 colours x 3 values
next_palette_value:
        mov  al, [si]
        out  dx, al                     ; the VGA moves to the next value itself
        inc  si
        loop next_palette_value

        pop  si
        pop  dx
        pop  cx
        pop  ax
        ret

; --------------------------------------------------------------------------
; ClearBuffer
; Purpose : fill the whole frame buffer with one colour (REP STOSW)
; Inputs  : [bp+4] colour
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
ClearBuffer:
        push bp
        mov  bp, sp
        push ax
        push cx
        push di
        push es

        mov  es, [buffer_segment]
        mov  al, [bp+4]
        mov  ah, al                     ; two pixels of the same colour
        mov  di, 0
        mov  cx, 32000                  ; 32000 words = 64000 pixels
        cld
        rep  stosw

        pop  es
        pop  di
        pop  cx
        pop  ax
        pop  bp
        ret  2

; --------------------------------------------------------------------------
; CopyBufferToScreen
; Purpose : copy the finished frame buffer to video memory (REP MOVSW)
; Inputs  : none
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
CopyBufferToScreen:
        push ax
        push cx
        push si
        push di
        push ds
        push es

        mov  ax, 0xA000
        mov  es, ax                     ; destination: video memory
        mov  ax, [buffer_segment]
        mov  ds, ax                     ; source: frame buffer
        mov  si, 0
        mov  di, 0
        mov  cx, 32000
        cld
        rep  movsw

        pop  es
        pop  ds
        pop  di
        pop  si
        pop  cx
        pop  ax
        ret

; --------------------------------------------------------------------------
; RowStart
; Purpose : work out where a screen row begins: y * 320 = y*256 + y*64
; Inputs  : [bp+4] y
; Outputs : AX = y * 320
; Changes : AX
; --------------------------------------------------------------------------
RowStart:
        push bp
        mov  bp, sp
        push bx

        mov  ax, [bp+4]
        mov  bx, ax
        shl  ax, 8                      ; y * 256
        shl  bx, 6                      ; y * 64
        add  ax, bx

        pop  bx
        pop  bp
        ret  2

; --------------------------------------------------------------------------
; PutPixel
; Purpose : put one pixel into the frame buffer. Pixels outside the
;           screen are ignored.
; Inputs  : [bp+8] x, [bp+6] y, [bp+4] colour
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
PutPixel:
        push bp
        mov  bp, sp
        push ax
        push di
        push es

        cmp  word [bp+8], 320           ; unsigned compare: a negative x
        jae  put_pixel_done             ; looks huge, so it is skipped too
        cmp  word [bp+6], 200
        jae  put_pixel_done

        mov  es, [buffer_segment]
        push word [bp+6]
        call RowStart                   ; AX = y * 320
        mov  di, ax
        add  di, [bp+8]                 ; + x
        mov  al, [bp+4]
        mov  [es:di], al

put_pixel_done:
        pop  es
        pop  di
        pop  ax
        pop  bp
        ret  6

; --------------------------------------------------------------------------
; FillRect
; Purpose : fill a rectangle with one colour, one row at a time (REP STOSB).
;           The rectangle must be fully on the screen.
; Inputs  : [bp+12] x, [bp+10] y, [bp+8] width, [bp+6] height, [bp+4] colour
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
FillRect:
        push bp
        mov  bp, sp
        push ax
        push bx
        push cx
        push dx
        push di
        push es

        mov  es, [buffer_segment]
        mov  bx, [bp+10]                ; bx = current row y
        mov  dx, [bp+6]                 ; dx = rows left
        cld
fill_next_row:
        push bx
        call RowStart
        mov  di, ax
        add  di, [bp+12]                ; first pixel of this row
        mov  cx, [bp+8]                 ; width
        mov  al, [bp+4]                 ; colour
        rep  stosb
        inc  bx
        dec  dx
        jnz  fill_next_row

        pop  es
        pop  di
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  10

; --------------------------------------------------------------------------
; DrawFrame
; Purpose : draw a 4 pixel thick border (four FillRect calls)
; Inputs  : [bp+12] x, [bp+10] y, [bp+8] width, [bp+6] height, [bp+4] colour
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawFrame:
        push bp
        mov  bp, sp
        push ax
        push bx

        ; top side
        push word [bp+12]
        push word [bp+10]
        push word [bp+8]
        push word 4
        push word [bp+4]
        call FillRect

        ; bottom side: y + height - 4
        mov  ax, [bp+10]
        add  ax, [bp+6]
        sub  ax, 4
        push word [bp+12]
        push ax
        push word [bp+8]
        push word 4
        push word [bp+4]
        call FillRect

        ; left side
        push word [bp+12]
        push word [bp+10]
        push word 4
        push word [bp+6]
        push word [bp+4]
        call FillRect

        ; right side: x + width - 4
        mov  bx, [bp+12]
        add  bx, [bp+8]
        sub  bx, 4
        push bx
        push word [bp+10]
        push word 4
        push word [bp+6]
        push word [bp+4]
        call FillRect

        pop  bx
        pop  ax
        pop  bp
        ret  10

; --------------------------------------------------------------------------
; DrawSprite
; Purpose : draw a 16 pixel wide picture. Colour 0 is transparent.
;           Pixels outside the screen are skipped (clipping on all sides).
;           With mirror = 1 the picture is flipped left to right.
; Inputs  : [bp+12] x (screen, may be negative), [bp+10] y (may be negative)
;           [bp+8] address of the picture, [bp+6] height in rows,
;           [bp+4] mirror (0 = normal, 1 = flipped)
; Local   : [bp-2] step between columns (+1 normal, -1 flipped)
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawSprite:
        push bp
        mov  bp, sp
        sub  sp, 2                      ; room for the local variable
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        push es

        mov  es, [buffer_segment]
        mov  word [bp-2], 1             ; normal: columns go to the right
        cmp  word [bp+4], 0
        je   sprite_step_ready
        mov  word [bp-2], -1            ; mirrored: columns go to the left
sprite_step_ready:
        mov  si, [bp+8]                 ; si = next source pixel
        mov  dx, [bp+10]                ; dx = screen y of this row
        mov  cx, [bp+6]                 ; cx = rows left
        push dx
        call RowStart
        mov  di, ax                     ; di = start of this screen row

sprite_row_loop:
        cmp  dx, 200                    ; row off the screen? (unsigned, so
        jae  sprite_skip_row            ; negative y is skipped as well)

        push cx
        mov  cx, 16                     ; 16 pixels in a row
        mov  bx, [bp+12]                ; bx = screen x of the first pixel
        cmp  word [bp+4], 0
        je   sprite_column_loop
        add  bx, 15                     ; mirrored: first pixel goes on the right

sprite_column_loop:
        mov  al, [si]
        inc  si
        cmp  al, 0                      ; transparent?
        je   sprite_next_column
        cmp  bx, 320                    ; outside left or right edge?
        jae  sprite_next_column
        mov  [es:di+bx], al             ; based-indexed: row start + x
sprite_next_column:
        add  bx, [bp-2]
        loop sprite_column_loop
        pop  cx
        jmp  sprite_row_done

sprite_skip_row:
        add  si, 16                     ; jump over this row of the picture
sprite_row_done:
        inc  dx
        add  di, 320                    ; start of the next screen row
        loop sprite_row_loop

        pop  es
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        mov  sp, bp                     ; remove the local variable
        pop  bp
        ret  10

; --------------------------------------------------------------------------
; DrawTile
; Purpose : draw one map tile (a 16 x 16 picture) at a screen position
; Inputs  : [bp+8] screen x, [bp+6] screen y, [bp+4] tile code
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawTile:
        push bp
        mov  bp, sp
        push bx

        mov  bx, [bp+4]
        cmp  bx, 0                      ; sky: nothing to draw
        je   draw_tile_done
        shl  bx, 1                      ; word table
        push word [bp+8]
        push word [bp+6]
        push word [tile_pictures + bx]
        push word 16
        push word 0
        call DrawSprite

draw_tile_done:
        pop  bx
        pop  bp
        ret  6

; --------------------------------------------------------------------------
; DrawChar
; Purpose : draw one character with the BIOS 8x8 font. Each font byte is
;           one row; we shift the bits out to the left and draw a pixel
;           for every 1 bit. The character must be fully on the screen.
; Inputs  : [bp+10] x, [bp+8] y, [bp+6] character code, [bp+4] colour
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawChar:
        push bp
        mov  bp, sp
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        push es

        mov  si, [bp+6]
        shl  si, 3                      ; 8 bytes per character
        add  si, [font_offset]
        mov  dx, [bp+8]                 ; dx = y of the current row
        mov  cx, 8                      ; 8 rows

char_row_loop:
        push dx
        call RowStart
        mov  di, ax
        add  di, [bp+10]                ; di = first pixel of this row
        mov  es, [font_segment]
        mov  ah, [es:si]                ; ah = bit pattern of this row
        inc  si
        mov  es, [buffer_segment]
        mov  al, [bp+4]                 ; al = colour
        mov  bx, 0                      ; bx = pixel number in the row
char_bit_loop:
        shl  ah, 1                      ; next bit goes into the carry flag
        jnc  char_next_bit
        mov  [es:di+bx], al
char_next_bit:
        inc  bx
        cmp  bx, 8
        jb   char_bit_loop
        inc  dx
        loop char_row_loop

        pop  es
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  8

; --------------------------------------------------------------------------
; DrawText
; Purpose : draw a string that ends with 0, 8 pixels per character
; Inputs  : [bp+10] x, [bp+8] y, [bp+6] address of the string, [bp+4] colour
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawText:
        push bp
        mov  bp, sp
        push ax
        push bx
        push si

        mov  si, [bp+6]
        mov  bx, [bp+10]
text_next_char:
        mov  al, [si]
        cmp  al, 0                      ; end of the string?
        je   text_done
        mov  ah, 0
        push bx
        push word [bp+8]
        push ax
        push word [bp+4]
        call DrawChar
        add  bx, 8
        inc  si
        jmp  text_next_char

text_done:
        pop  si
        pop  bx
        pop  ax
        pop  bp
        ret  8

; --------------------------------------------------------------------------
; DrawNumber
; Purpose : draw a 32-bit number in decimal with a fixed number of digits
;           (zero padded). The number is divided by 10 again and again; the
;           remainders are pushed on the stack and popped in reverse order.
;           The 32-bit division is done in two steps (high word first) so
;           the DIV result never overflows.
; Inputs  : [bp+14] x, [bp+12] y, [bp+10] low word, [bp+8] high word,
;           [bp+6] number of digits, [bp+4] colour
; Outputs : none
; Changes : nothing
; --------------------------------------------------------------------------
DrawNumber:
        push bp
        mov  bp, sp
        push ax
        push bx
        push cx
        push dx
        push si

        mov  ax, [bp+10]                ; low word
        mov  dx, [bp+8]                 ; high word
        mov  bx, 10
        mov  cx, [bp+6]
number_divide_loop:
        push ax                         ; keep the low word
        mov  ax, dx
        mov  dx, 0
        div  bx                         ; high word / 10
        mov  si, ax                     ; si = new high word
        pop  ax                         ; DX (remainder) : AX (low word)
        div  bx                         ; AX = new low word, DX = digit
        push dx                         ; save the digit
        mov  dx, si
        loop number_divide_loop

        mov  cx, [bp+6]
        mov  bx, [bp+14]                ; x of the first digit
number_print_loop:
        pop  ax                         ; digits come back in reverse order
        add  ax, '0'                    ; digit -> ASCII character
        push bx
        push word [bp+12]
        push ax
        push word [bp+4]
        call DrawChar
        add  bx, 8
        loop number_print_loop

        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  12
