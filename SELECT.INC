; ============================================================
;  SELECT.INC  -  HERO + ENEMY SELECTION MENUS
;
;  Included at the end of BATMAN.ASM (inside the CODE segment).
;  Its variables / tables live in the DATA segment of BATMAN.ASM
;  (block "character / enemy selection").
;
;  FLOW   MAIN MENU -> story + EQUIPMENT monitor -> CharSelect:
;           1) hero menu   (BATMAN / ROBIN)       -> [player_sel]
;           2) enemy menu  (THE JOKER / CATWOMAN / THE PENGUIN) -> [enemy_sel]
;         -> StartGame loads the stage / boss of [enemy_sel] and
;            plays the hero of [player_sel]  -> VICTORY / GAME OVER
;
;  KEYS   LEFT/RIGHT (or UP/DOWN) = choose, ENTER/SPACE = confirm,
;         ESC = back (hero menu: leave the game)
;
;  FILES  SELECT.BIN = 384 palette bytes (slots 64..191) followed by
;         Batman 37x57, Robin 58x114, Catwoman 128x96 and Penguin 128x96 pictures,
;         then the Joker portrait: 48 palette bytes (slots 192..207) + 128x96.
;         Without the portrait the Joker card falls back to his in-game sprite.
;         Without SELECT.BIN the menus still work (names only, Joker
;         picture only).
; ============================================================
CARD_Y      EQU 23              ; top of the two cards
CARD_W      EQU 136             ; hero menu: two cards
CARD_W3     EQU 100             ; enemy menu: three cards (portraits are cropped to the middle 96 columns)
CARD_H      EQU 128
SELBAT_OFS  EQU 0               ; Batman picture inside SELECT.BIN (after the palette)
SELROB_OFS  EQU 2109            ; Robin picture   (58 x 114, already full size)
SELCAT_OFS  EQU 8721            ; Catwoman picture (128 x 96)
SELPEN_OFS  EQU 21009           ; Penguin picture (128 x 96, palette slots 166..181)
SELJOK_OFS  EQU 33297           ; Joker portrait: 48 palette bytes (slots 192..207), then 128 x 96
SEL_BYTES   EQU 45633           ; all pictures together (33297 + 48 + 12288)

; ---- both menus; result in [player_sel] / [enemy_sel], CF = 1 when the player left the game ----
CharSelect proc near
    call SelLoad                ; SELECT.BIN -> palette + pictures
    call UseJokerSprPal         ; the Joker's colors (slots 48..62) for his picture
    call UseRobinPal            ; Robin's colors (slots 16..31)
cf_hero:
    mov byte ptr [sel_mode],0
    call SelMenu                ; 1) hero menu
    jc cf_esc                   ; ESC here = leave the game
    mov byte ptr [sel_mode],1
    call SelMenu                ; 2) enemy menu
    jc cf_hero                  ; ESC here = back to the hero menu
    clc
    ret
cf_esc:
    stc
    ret
CharSelect endp

; ---- SELECT.BIN: palette -> palbuf (slots 64..191), pictures -> the spare 64000-byte buffer ----
SelLoad proc near
    pusha
    mov byte ptr [sel_ok],0
    mov dx,offset fnamesel
    mov ax,3D00h                ; open
    int 21h
    jc sl_x                     ; missing: menus run without the Batman / Robin / Catwoman pictures
    mov bx,ax                   ; file handle
    mov dx,offset palbuf+192    ; slots 64..191
    mov cx,384
    mov ah,3Fh
    int 21h
    push ds
    mov ax,[bufseg2]            ; the option background is not needed any more
    mov ds,ax
    xor dx,dx
    mov cx,SEL_BYTES
    mov ah,3Fh
    int 21h
    pop ds
    mov si,ax                   ; bytes read (an old SELECT.BIN has no Joker portrait)
    mov ah,3Eh                  ; close
    int 21h
    mov ax,[bufseg2]
    mov [selseg],ax
    mov byte ptr [sel_ok],1
    mov byte ptr [seljok_ok],0
    cmp si,SEL_BYTES
    jb sl_x
    mov byte ptr [seljok_ok],1
    push ds                     ; Joker portrait colors -> palbuf slots 192..207
    push es
    push ds
    pop es
    mov di,offset palbuf+192*3
    mov si,SELJOK_OFS
    mov cx,48
    mov ds,ax
    cld
    rep movsb
    pop es
    pop ds
sl_x:
    popa
    ret
SelLoad endp

; ---- one menu ([sel_mode] 0 = hero, 1 = enemy): fade in, choose, flash, fade out ----
;      CF = 1 when ESC was pressed
SelMenu proc near
    pusha
    mov al,[player_sel]         ; start on the last choice
    cmp byte ptr [sel_mode],0
    je sm_s
    mov al,[enemy_sel]
sm_s:
    mov [sel_cur],al
    mov byte ptr [sel_n],2      ; hero menu: two wide cards
    mov word ptr [card_w],CARD_W
    mov word ptr [card_base],0
    cmp byte ptr [sel_mode],0
    je sm_lay
    mov byte ptr [sel_n],3      ; enemy menu: three narrower cards
    mov word ptr [card_w],CARD_W3
    mov word ptr [card_base],4  ; second row of card_x
sm_lay:
    mov byte ptr [sel_conf],0
    mov word ptr [blink],0
    call SelFlushKeys           ; no old key presses
    call SelDraw
    mov ax,[bufseg]
    call CopyBuf                ; screen is black (faded out) while we draw
    call FadeIn
sm_loop:
    inc word ptr [blink]
    call SelDraw
    call WaitVsync
    mov ax,[bufseg]
    call CopyBuf
    mov ah,1
    int 16h
    jz sm_loop
    xor ah,ah
    int 16h
    cmp ah,1                    ; ESC
    je sm_esc
    cmp ah,4Bh                  ; LEFT
    je sm_l
    cmp ah,48h                  ; UP
    je sm_l
    cmp ah,4Dh                  ; RIGHT
    je sm_r
    cmp ah,50h                  ; DOWN
    je sm_r
    cmp al,13                   ; ENTER
    je sm_ok
    cmp al,' '                  ; SPACE
    je sm_ok
    jmp sm_loop
sm_l:
    cmp byte ptr [sel_cur],0
    je sm_loop
    dec byte ptr [sel_cur]      ; one card to the left
    jmp sm_loop
sm_r:
    mov al,[sel_n]
    dec al                      ; last card
    cmp byte ptr [sel_cur],al
    jae sm_loop
    inc byte ptr [sel_cur]      ; one card to the right
    jmp sm_loop
sm_ok:
    mov al,[sel_cur]
    cmp byte ptr [sel_mode],0
    jne sm_e
    mov [player_sel],al         ; hero menu: BATMAN = 0, ROBIN = 1
    jmp sm_f
sm_e:
    mov [enemy_sel],al          ; enemy menu: THE JOKER = 0, CATWOMAN = 1, THE PENGUIN = 2
sm_f:
    mov byte ptr [sel_conf],1   ; the frame flashes fast for a moment
    mov cx,16
sm_fl:
    push cx
    inc word ptr [blink]
    call SelDraw
    call WaitVsync
    mov ax,[bufseg]
    call CopyBuf
    pop cx
    loop sm_fl
    mov byte ptr [sel_conf],0
    call FadeOut
    clc
    jmp sm_x
sm_esc:
    call FadeOut
    stc
sm_x:
    popa                        ; (POPA does not change the carry flag)
    ret
SelMenu endp

; ---- throw away every key that is waiting ----
SelFlushKeys proc near
    push ax
sfk_l:
    mov ah,1
    int 16h
    jz sfk_x
    xor ah,ah
    int 16h
    jmp sfk_l
sfk_x:
    pop ax
    ret
SelFlushKeys endp

; ---- one complete menu picture into the back buffer ----
SelDraw proc near
    pusha
    mov ax,[bufseg]
    mov [drawseg],ax
    ; highlight color of this frame: slow gold/white blink, fast flash after ENTER
    mov ax,[blink]
    cmp byte ptr [sel_conf],0
    je sd_cn
    test al,1
    jmp sd_cc
sd_cn:
    test al,8
sd_cc:
    mov word ptr [sel_col],2    ; (MOV keeps the flags of TEST)
    jz sd_cd
    mov word ptr [sel_col],1
sd_cd:
    RECTF 0,0,320,200,4         ; navy backdrop
    RECTF 0,0,320,21,0          ; title strip
    RECTF 0,21,320,2,2          ; gold line
    RECTF 0,151,320,1,2         ; gold line above the info strip
    RECTF 0,152,320,48,0        ; info strip
    ; ---- title ----
    mov word ptr [txt_sc],2
    mov word ptr [txt_col],2
    mov si,offset sSelHero
    cmp byte ptr [sel_mode],0
    je sd_t
    mov si,offset sSelFoe
sd_t:
    mov bx,3
    call SelCenter
    ; ---- the two cards ----
    mov byte ptr [sel_pos],0
sd_card:
    mov bl,[sel_pos]
    xor bh,bh
    shl bx,1
    add bx,[card_base]          ; two-card row or three-card row
    mov ax,[card_x+bx]
    mov [sel_cx],ax             ; card x
    mov bx,CARD_Y
    mov cx,[card_w]
    mov dx,CARD_H
    mov si,5                    ; card panel
    call FillRect
    mov ax,[sel_cx]
    inc ax
    mov bx,CARD_Y+CARD_H-14     ; floor strip
    mov cx,[card_w]
    sub cx,2
    mov dx,13
    mov si,4
    call FillRect
    mov al,[sel_mode]           ; picture id: 0 Batman, 1 Robin, 2 Joker, 3 Catwoman, 4 Penguin
    shl al,1
    add al,[sel_pos]
    call SelArt
    mov al,[sel_pos]
    cmp al,[sel_cur]
    jne sd_dim
    mov ax,[sel_cx]             ; highlighted: thick blinking frame
    mov si,[sel_col]
    call SelFrame3
    jmp sd_next
sd_dim:
    mov ax,[sel_cx]             ; not highlighted: dimmed + thin frame
    call SelDim
    mov ax,[sel_cx]
    mov si,11
    call SelFrame1
sd_next:
    inc byte ptr [sel_pos]
    mov al,[sel_n]
    cmp byte ptr [sel_pos],al
    jb sd_card
    ; ---- name + description of the highlighted card ----
    mov al,[sel_mode]
    shl al,1
    add al,[sel_cur]
    xor ah,ah
    mov bx,ax
    shl bx,1                    ; word index into the tables
    mov word ptr [txt_sc],2
    mov ax,[sel_col]
    mov [txt_col],ax
    mov si,[sel_name+bx]
    push bx
    mov bx,155
    call SelCenter
    pop bx
    mov word ptr [txt_sc],1
    mov word ptr [txt_col],1
    mov si,[sel_d1+bx]
    push bx
    mov bx,173
    call SelCenter
    pop bx
    mov word ptr [txt_col],3
    mov si,[sel_d2+bx]
    mov bx,182
    call SelCenter
    mov word ptr [txt_col],13
    mov si,offset sSelHint
    mov bx,191
    call SelCenter
    mov word ptr [drawseg],0A000h
    popa
    ret
SelDraw endp

; ---- text centered on the screen: SI = string, BX = y, [txt_sc] / [txt_col] set ----
SelCenter proc near
    pusha
    mov di,si
    xor cx,cx
sce_l:
    cmp byte ptr [di],0
    je sce_d
    inc di
    inc cx
    jmp sce_l
sce_d:                          ; cx = number of letters
    mov ax,cx
    mov dx,[txt_sc]
    shl dx,3                    ; 8 pixels per letter x scale
    mul dx                      ; ax = width of the text
    mov dx,320
    sub dx,ax
    shr dx,1
    mov [txt_x],dx
    mov [txt_y],bx
    call DrawStr
    popa
    ret
SelCenter endp

; ---- picture of card AL (0 Batman, 1 Robin, 2 Joker, 3 Catwoman, 4 Penguin) at the card x [sel_cx] ----
SelArt proc near
    pusha
    mov word ptr [pic_skip],0   ; (MOV keeps AL and the flags)
    cmp al,2
    je sar_joker
    cmp al,3
    je sar_cat
    cmp al,4
    je sar_peng
    cmp byte ptr [sel_ok],0     ; Batman / Robin need SELECT.BIN
    je sar_x
    or al,al
    jnz sar_rob
    mov word ptr [pic_off],SELBAT_OFS
    mov ax,[selseg]
    mov [pic_seg],ax
    mov word ptr [pic_w],37
    mov word ptr [pic_h],57
    mov ax,[sel_cx]
    add ax,(CARD_W-74)/2        ; doubled picture: 74 x 114, feet on the floor strip
    mov [pic_x],ax
    mov word ptr [pic_y],CARD_Y+CARD_H-114-6
    call SelBlit2
    jmp sar_x
sar_rob:                        ; Robin: full-size picture (58 x 114), drawn 1:1
    mov word ptr [pic_off],SELROB_OFS
    mov ax,[selseg]
    mov [pic_seg],ax
    mov word ptr [pic_w],58
    mov word ptr [pic_h],114
    mov ax,[sel_cx]
    add ax,(CARD_W-58)/2
    mov [pic_x],ax
    mov word ptr [pic_y],CARD_Y+CARD_H-114-6
    call SelBlit1
    jmp sar_x
sar_joker:
    cmp byte ptr [seljok_ok],0  ; the new portrait (128 x 96, middle 96 columns) when SELECT.BIN has it
    je sar_jspr
    mov word ptr [pic_off],SELJOK_OFS+48+16
    jmp sar_wide
sar_jspr:                        ; fallback: his own in-game sprite, doubled (64 x 120)
    mov [pic_seg],ds
    mov word ptr [pic_off],offset jok_spr
    mov word ptr [pic_w],JOK_W
    mov word ptr [pic_h],JOK_H
    mov ax,[sel_cx]
    add ax,(CARD_W3-JOK_W*2)/2  ; (the Joker is on the three-card enemy menu)
    mov [pic_x],ax
    mov word ptr [pic_y],CARD_Y+CARD_H-JOK_H*2-4
    call SelBlit2
    jmp sar_x
sar_cat:                         ; enemy2.png portrait, 128 x 96: the middle 96 columns fit the narrow card
    cmp byte ptr [sel_ok],0
    je sar_x
    mov word ptr [pic_off],SELCAT_OFS+16
    jmp sar_wide
sar_peng:                        ; the Penguin portrait, 128 x 96: also the middle 96 columns
    cmp byte ptr [sel_ok],0
    je sar_x
    mov word ptr [pic_off],SELPEN_OFS+16
sar_wide:
    mov ax,[selseg]
    mov [pic_seg],ax
    mov word ptr [pic_w],96
    mov word ptr [pic_h],96
    mov word ptr [pic_skip],32  ; the 32 columns that are cut off (16 on each side)
    mov ax,[sel_cx]
    add ax,(CARD_W3-96)/2
    mov [pic_x],ax
    mov word ptr [pic_y],CARD_Y+(CARD_H-96)/2
    call SelBlit1
sar_x:
    popa
    ret
SelArt endp

; ---- picture 1:1 into [drawseg]: [pic_seg]:[pic_off], [pic_w] x [pic_h] at [pic_x],[pic_y]; 0 = transparent ----
SelBlit1 proc near
    pusha
    push ds
    push es
    cld
    mov es,[drawseg]
    mov ax,[pic_y]
    mov di,ax
    shl di,6
    shl ax,8
    add di,ax
    add di,[pic_x]              ; di = y*320 + x
    mov si,[pic_off]
    mov dx,[pic_h]
    mov bx,[pic_w]
    mov bp,[pic_skip]           ; source columns left out at the end of every row
    mov ds,[pic_seg]            ; from here on DS = the picture (no variables)
b1_row:
    mov cx,bx
    push di
b1_px:
    lodsb
    or al,al
    jz b1_sk
    mov es:[di],al
b1_sk:
    inc di
    loop b1_px
    pop di
    add si,bp
    add di,320
    dec dx
    jnz b1_row
    pop es
    pop ds
    popa
    ret
SelBlit1 endp

; ---- the same picture DOUBLED (every pixel becomes 2 x 2) ----
SelBlit2 proc near
    pusha
    push ds
    push es
    cld
    mov es,[drawseg]
    mov ax,[pic_y]
    mov di,ax
    shl di,6
    shl ax,8
    add di,ax
    add di,[pic_x]
    mov si,[pic_off]
    mov dx,[pic_h]
    mov bx,[pic_w]
    mov ds,[pic_seg]            ; from here on DS = the picture (no variables)
b2_row:
    mov bp,di                   ; start of the first screen row of this pair
    push si                     ; start of the source row
    mov cx,bx
b2_a:
    lodsb
    or al,al
    jz b2_a1
    mov es:[di],al
    mov es:[di+1],al
b2_a1:
    add di,2
    loop b2_a
    pop si                      ; the same source row once more
    lea di,[bp+320]             ; ... one screen row lower
    mov cx,bx
b2_b:
    lodsb
    or al,al
    jz b2_b1
    mov es:[di],al
    mov es:[di+1],al
b2_b1:
    add di,2
    loop b2_b
    lea di,[bp+640]             ; next pair of screen rows
    dec dx
    jnz b2_row
    pop es
    pop ds
    popa
    ret
SelBlit2 endp

; ---- frame around the card at x = AX: SI = color, 3 pixels thick ----
SelFrame3 proc near
    pusha
    mov di,si
    mov bx,CARD_Y
    mov cx,[card_w]
    mov dx,CARD_H
    call Bevel
    inc ax
    inc bx
    sub cx,2
    sub dx,2
    call Bevel
    inc ax
    inc bx
    sub cx,2
    sub dx,2
    call Bevel
    popa
    ret
SelFrame3 endp

; ---- frame around the card at x = AX: SI = color, 1 pixel ----
SelFrame1 proc near
    pusha
    mov di,si
    mov bx,CARD_Y
    mov cx,[card_w]
    mov dx,CARD_H
    call Bevel
    popa
    ret
SelFrame1 endp

; ---- dim the card at x = AX: every second pixel black (checkerboard) ----
SelDim proc near
    pusha
    push es
    mov es,[drawseg]
    mov bx,CARD_Y+1
    mov di,bx
    shl di,6
    shl bx,8
    add di,bx
    add di,ax
    inc di                      ; di = first pixel inside the frame
    mov dx,CARD_H-2             ; rows
    xor al,al                   ; black
sdm_row:
    push di
    test dl,1
    jz sdm_e
    inc di                      ; odd rows start one pixel later
sdm_e:
    mov cx,[card_w]
    sub cx,2
    shr cx,1
sdm_px:
    mov es:[di],al
    add di,2
    loop sdm_px
    pop di
    add di,320
    dec dx
    jnz sdm_row
    pop es
    popa
    ret
SelDim endp

; ============================================================
;  THE CHOSEN HERO INSIDE THE GAME
;  Batman = the sprites exactly as loaded.  Robin = the same sprites
;  run through rob_map (Batman's colors -> Robin's red / black / yellow
;  colors in palette slots 16..31), so punch, jump kick, batarang, bomb,
;  roll / crawl, jump and the K.O. fall all show Robin.
; ============================================================

; ---- Robin's 16 colors into the working palette (slots 16..31) ----
UseRobinPal proc near
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset rob_pal
    mov di,offset palbuf+48
    mov cx,48
    rep movsb
    pop es
    pop di
    pop si
    pop cx
    ret
UseRobinPal endp

; ---- recolor CX bytes at ES:DI through rob_map (0 stays 0 = transparent) ----
RemapRun proc near
    push ax
    push bx
    push cx
    push di
    mov bx,offset rob_map
rm_l:
    mov al,es:[di]
    xlat
    mov es:[di],al
    inc di
    loop rm_l
    pop di
    pop cx
    pop bx
    pop ax
    ret
RemapRun endp

; ---- called by StartGame after the pictures are loaded: Robin chosen -> recolor everything of the hero ----
ApplyHero proc near
    cmp byte ptr [player_sel],1
    jne ah_x
    pusha
    push es
    call UseRobinPal
    call LoadRobinAtlas         ; ROBIN.BIN (Robin frames from the video): idle + run replace Batman's
    jnc ah_nat                  ; loaded: spr_tab 0..14 now point at them
    mov ax,[atlseg]             ; no ROBIN.BIN: recolor Batman's atlas instead, rows 0..139 complete ...
    mov es,ax
    xor di,di
    mov cx,140*320
    call RemapRun
    mov di,140*320              ; ... rows 140..194: only the first 236 columns (the HUD flag keeps its colors)
    mov bx,55
ah_row:
    mov cx,236
    call RemapRun
    add di,320
    dec bx
    jnz ah_row
ah_nat:
    call LoadRobinAtlas2        ; ROBIN2.BIN: Robin's own punch, throw pose and jump kick (video frames), already in Robin's colors
    jnc ah_n2                   ; loaded: no recolor of this atlas
    mov ax,[atlseg2]            ; no ROBIN2.BIN: recolor Batman's punch + jump kick atlas
    mov es,ax
    xor di,di
    mov cx,ATLAS2_BYTES
    call RemapRun
ah_n2:
    cmp word ptr [crawl_seg],0  ; roll / crawl pictures (only when CRAWL.BIN was loaded)
    je ah_nc
    mov ax,[crawl_seg]
    mov es,ax
    xor di,di
    mov cx,CR_BYTES
    call RemapRun
ah_nc:
    cmp word ptr [jump_seg],0   ; jump pictures (only when JUMP.BIN was loaded)
    je ah_nj
    mov ax,[jump_seg]
    mov es,ax
    xor di,di
    mov cx,JP_BYTES
    call RemapRun
ah_nj:
    call RobinFlag
    pop es
    popa
ah_x:
    ret
ApplyHero endp

; ---- ROBIN.BIN (62400 bytes = a complete sprite atlas) -> atlseg, then rob_tab -> spr_tab 0..14; CF = 1 if missing ----
LoadRobinAtlas proc near
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov dx,offset fnamerob
    mov ax,3D00h                ; open
    int 21h
    jc lr_no
    mov bx,ax                   ; file handle
    push ds
    mov ax,[atlseg]
    mov ds,ax
    xor dx,dx
    mov cx,ATLAS_BYTES
    mov ah,3Fh                  ; read
    int 21h
    pop ds
    mov ah,3Eh                  ; close
    int 21h
    push ds
    pop es
    cld
    mov si,offset rob_tab
    mov di,offset spr_tab
    mov cx,15*6                 ; 15 sprites x 6 words
    rep movsw
    clc
    jmp lr_x
lr_no:
    stc
lr_x:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
LoadRobinAtlas endp

; ---- ROBIN2.BIN (ATLAS2_BYTES = 45120 bytes, same layout as Batman's punch / kick atlas) -> atlseg2; CF = 1 if missing ----
;      Same sprite cells as Batman's (spr_tab 16..29 stay as they are); the K.O. frames inside are already recolored.
LoadRobinAtlas2 proc near
    push ax
    push bx
    push cx
    push dx
    mov dx,offset fnamerob2
    mov ax,3D00h                ; open
    int 21h
    jc lr2_no
    mov bx,ax                   ; file handle
    push ds
    mov ax,[atlseg2]
    mov ds,ax
    xor dx,dx
    mov cx,ATLAS2_BYTES
    mov ah,3Fh                  ; read
    int 21h
    pop ds
    jc lr2_bad
    cmp ax,ATLAS2_BYTES         ; short file = broken
    jne lr2_bad
    mov ah,3Eh                  ; close
    int 21h
    clc
    jmp lr2_x
lr2_bad:
    mov ah,3Eh
    int 21h
lr2_no:
    stc
lr2_x:
    pop dx
    pop cx
    pop bx
    pop ax
    ret
LoadRobinAtlas2 endp

; ---- HUD flag: write ROBIN over the BATMAN letters (the flag sits at atlas x 236, y 140) ----
RobinFlag proc near
    pusha
    push word ptr [drawseg]
    mov ax,[atlseg]
    mov [drawseg],ax            ; draw into the atlas
    RECTF 258,148,46,11,114     ; panel color behind the letters
    mov word ptr [txt_sc],1
    mov word ptr [txt_col],64   ; the light gray of the old letters
    mov word ptr [txt_x],261
    mov word ptr [txt_y],149
    mov si,offset lRobin
    call DrawStr
    pop word ptr [drawseg]
    popa
    ret
RobinFlag endp
