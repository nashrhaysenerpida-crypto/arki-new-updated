; ============================================================
;  BATMAN.ASM  -  THE ADVENTURES OF BATMAN & ROBIN
;  PHASE 0 : Title screen + OPTION MODE + Batcave cutscene
;  STEP 2  : scrolling street + Batman run (A/S or arrows, ESC)
;  STEP 3  : 1v1 DUEL vs THE JOKER, best of 3 rounds (walk right to start it)
;            the Joker FIRES A GUN (muzzle flash + bullet + gunshot sound); when
;            Batman is shot down he flies back, tumbles and lies on the ground
;            the Joker is HARD TO KILL: lots of health (more every round), super
;            armor, dashes back from Batman's blows, and he switches weapons
;            (pistol / tommy gun burst / shotgun blast / lobbed BOMB) - own sounds
;  X key   : Batman ROLLS forward and then CRAWLS (hold X) - pistol and tommy gun
;            bullets fly over him while he crawls (sprites: CRAWL.BIN, optional)
;  JOKER JUMPS: when Batman swings at him (or throws a batarang) he may leap away or over Batman
;            and land in a new place (he can not be hurt in the air)
;  SPACE   : Batman JUMPS (move with the arrows, L = batarang, K = bomb in the air;
;            sprites: JUMP.BIN, optional)
;  MENUS   : after the Equipment monitor -> hero menu (Batman / Robin) -> enemy menu
;            (The Joker / Catwoman) -> the chosen boss's stage -> battle -> VICTORY / GAME OVER
;            (SELECT.INC + SELECT.BIN; ROBIN = Batman's sprites recolored at start-up)
;  TASM 5.1  |  VGA mode 13h (320x200, 256 colors)
;
;  Needs in the same folder:  ALFRED.INC  (assembled in)
;                             TITLE.BIN   (loaded at run time)
;                             SFX.BIN     (voices + gun sounds, Sound Blaster; optional)
;                             CRAWL.BIN   (roll + crawl pictures for the X key; optional)
;                             JUMP.BIN    (jump pictures for the SPACE key; optional)
;
;  Title:  UP/DOWN = choose, ENTER/SPACE = select, ESC = quit
;  Option: UP/DOWN = choose, LEFT/RIGHT/ENTER = change, ESC = back
;  Cutscene: plays by itself (each page moves on after AUTO_DELAY frames)
;            ENTER = skip to the last conversation -> Equipment page, ESC = skip all
; ============================================================
.286
.MODEL SMALL
.STACK 200h
JUMPS

; ---------------- monitor / speaker ids -------------------
M_BLACK   EQU 0
M_HARLEY  EQU 1
M_JOKER   EQU 2
M_PARK    EQU 3
M_PARKH   EQU 4
M_STATIC  EQU 5
M_EQUIP   EQU 6

S_NONE    EQU 0
S_ALFRED  EQU 1
S_BRUCE   EQU 2
S_HARLEY  EQU 3
S_JOKER   EQU 4
S_BATMAN  EQU 5

; ---------------- cutscene auto-play ----------------------
AUTO_DELAY EQU 110          ; vsync frames (~1.5 s) a finished page stays before the next one

; ---------------- title slide-in speed (slow motion) ------
SLIDE_STEP  EQU 1           ; rows moved per step
SLIDE_DELAY EQU 2           ; vsync frames per step (bigger = slower)

; ---------------- macros ----------------------------------
; filled rectangle: x, y, width, height, color
RECTF MACRO px,py,pw,ph,pc
    mov ax,px
    mov bx,py
    mov cx,pw
    mov dx,ph
    mov si,pc
    call FillRect
ENDM

; filled triangle (apex up): center x, top y, height, slope shift, color
TRIANG MACRO px,py,ph,psh,pc
    mov ax,px
    mov bx,py
    mov cx,ph
    mov dx,psh
    mov si,pc
    call TriUp
ENDM

; beveled frame: x, y, w, h, light color, dark color
BEVEL MACRO px,py,pw,ph,pl,pd
    mov ax,px
    mov bx,py
    mov cx,pw
    mov dx,ph
    mov si,pl
    mov di,pd
    call Bevel
ENDM

; small screw / rivet
RIVET MACRO px,py
    RECTF px,py,3,3,12
    RECTF px,py,2,2,46
ENDM

; round glossy lamp: x, y, color
LAMP MACRO px,py,pc
    RECTF px,py+1,8,6,12
    RECTF px+1,py,6,8,12
    RECTF px+1,py+1,6,6,pc
    RECTF px+2,py+2,2,2,1
ENDM

; clipped rectangle relative to jsx (used for the knocked-out Batman)
KRECT MACRO px,py,pw,ph,pc
    mov ax,[jsx]
    add ax,px
    mov bx,py
    mov cx,pw
    mov dx,ph
    mov si,pc
    call ClipRect
ENDM

; ============================================================
.DATA
; ============================================================
bufseg    dw 0              ; off-screen buffer segment (title picture)
drawseg   dw 0A000h         ; where the draw routines write
font_seg  dw 0              ; ROM 8x8 font pointer
font_off  dw 0
txt_x     dw 0
txt_y     dw 0
txt_sc    dw 1              ; text scale
txt_col   dw 1              ; text color
glyph     db 8 dup(0)
g_row     dw 0
g_col     dw 0
g_bits    db 0
t_cx      dw 0              ; triangle variables
t_y       dw 0
t_h       dw 0
t_sh      dw 0
t_col     dw 0
t_r       dw 0
c_dy      dw 0              ; circle variable
lp        dw 0              ; general loop counter
bv_x      dw 0              ; bevel variables
bv_y      dw 0
bv_w      dw 0
bv_h      dw 0
bv_l      dw 0
bv_d      dw 0
seed      dw 1234h
blink     dw 0
curmon    db 0FFh           ; monitor currently shown
skipf     db 0              ; 1 = skip cutscene
fastf     db 0              ; 1 = show text instantly
jumpf     db 0              ; 1 = ENTER pressed: jump to the last conversation
canjmp    db 0              ; 1 = ENTER may still skip (not yet at the last conversation)
spk       db 0
noise_tab db 0,12,3,1       ; static colors

; ---------------- palette (R,G,B 0..63) -------------------
palA label byte             ; colors 0..15
    db  0, 0, 0             ; 0  black
    db 63,63,63             ; 1  white
    db 60,46, 6             ; 2  gold
    db 44,44,48             ; 3  light gray
    db  6, 8,24             ; 4  navy background
    db 10,14,36             ; 5  navy mid
    db 14,20,52             ; 6  navy light line
    db 28,18,16             ; 7  brown frame
    db 40,28,26             ; 8  brown light
    db  4,26, 8             ; 9  green light
    db 50,22, 8             ; 10 orange light
    db 14,14,18             ; 11 speaker gray
    db  8, 8,12             ; 12 dark gray
    db 44,44,60             ; 13 lavender (text)
    db 52, 6, 8             ; 14 red
    db 60,50,38             ; 15 skin
palB label byte             ; colors 32..47
    db 34,10,40             ; 32 purple suit
    db 10,44,10             ; 33 green hair
    db  8, 0, 0             ; 34 sky 1
    db 16, 1, 1             ; 35 sky 2
    db 24, 2, 2             ; 36 sky 3
    db 32, 3, 3             ; 37 sky 4
    db 14,16,40             ; 38 fence blue
    db 50,50,52             ; 39 spotlight
    db 12, 3,16             ; 40 stage floor
    db 14,12,34             ; 41 batman cowl
    db 30,22, 8             ; 42 tan background
    db 24,10,30             ; 43 purple background
    db  3, 4,15             ; 44 deep navy (top of console)
    db 16, 9, 8             ; 45 dark brown (panel shadow)
    db 52,44,40             ; 46 metal highlight
    db 20,26,56             ; 47 blue edge glow
    INCLUDE ALFRED.INC      ; palC (colors 48..63) + alf_img bitmap
    INCLUDE BRUCE.INC       ; palE (colors 64..79 in the cutscene) + bruce_img
    INCLUDE HARLEY.INC      ; palF (colors 80..95 in the cutscene) + harley_img
    INCLUDE JOKER.INC       ; palG (colors 96..111) + joker_img
palH        db 48 dup(0)        ; JOKERTV.BIN: palette (colors 112..127)
jokertv_img db 10912 dup(0)     ; JOKERTV.BIN: bitmap 124x88 (must stay right after palH)
    INCLUDE BATPORT.INC     ; palI (colors 128..143) + batman_img
    INCLUDE EQUIP.INC       ; palJ (colors 144..159) + equip_img
    INCLUDE STAGE.INC       ; sprite table + constants (colors 64..255 from STAGE.BIN)
    INCLUDE JOKSPR.INC      ; Joker duel sprite (palette slots 48..58)
    INCLUDE PENFLY.INC      ; Penguin umbrella ride + chopper: canopy, fire, flash, rotor tables
palbuf    db 256*3 dup(0)   ; working palette (colors 0..255)

; ---------------- strings ---------------------------------
sT1    db "the adventures of",0
sT2    db "BATMAN & ROBIN",0
sStart db "GAME START",0
sPh1   db "PHASE 1 - GAMEPLAY GOES HERE",0
sPh2   db "PRESS ANY KEY TO EXIT",0
msgmem db "Not enough memory.$"
fname   db "TITLE.BIN",0
fname2  db "OPTION.BIN",0
fname3  db "AMUSED.BIN",0
msgfile db "TITLE.BIN, OPTION.BIN or AMUSED.BIN not found.$"
fname5   db "STAGE.BIN",0
msgstage db "STAGE.BIN not found or not enough memory.$"
fname6   db "JOKERTV.BIN",0
msgjtv   db "JOKERTV.BIN not found.$"
gamepal  db 576 dup(0)          ; palette of STAGE.BIN (colors 64..255)
stseg    dw 5 dup(0)            ; 5 street screens (64000 bytes each)
atlseg   dw 0                   ; sprite atlas segment
atlseg2  dw 0                   ; second atlas (punch, jump kick)
a2flag   db 0
ofs_y    dw 0                   ; extra lift for Batman (jump)
jofs     dw 0
act      db 0                   ; 0 none, 1 punch, 2 jump kick, 3 batarang, 4 bomb
act_t    dw 0
k_j      db 0
k_k      db 0                   ; W = jump kick
thr_cd   dw 0                   ; frames to wait before the next batarang in the air
k_d      db 0                   ; L = batarang (ITEM)
MAXBAR   EQU 8                  ; how many batarangs can be in the air at once
MAXBUL   EQU 8                  ; how many of the Joker's projectiles can be in the air at once
MAXFL    EQU 8                  ; Penguin chopper: fires on screen at once
CR_W     EQU 92                 ; CRAWL.BIN: every picture is 92 x 48, 0 = transparent
CR_H     EQU 48
CR_N     EQU 10                 ; 10 pictures: 0-7 roll forward, 8-9 crawling
CR_BYTES EQU CR_N*CR_W*CR_H     ; 44160
CR_PARAS EQU (CR_BYTES+15)/16
JP_W     EQU 64                 ; JUMP.BIN: every picture is 64 x 64, 0 = transparent
JP_H     EQU 64
JP_AX    EQU 36                 ; JUMP.BIN: column of his body inside every picture
JP_N     EQU 7                  ; 7 pictures: take-off, rise, rise, apex, fall, fall, landing
JP_BYTES EQU JP_N*JP_W*JP_H     ; 28672
JP_PARAS EQU (JP_BYTES+15)/16
bar_on   dw MAXBAR dup(0)       ; batarang slot in the air? (one word per slot)
bar_dir  dw MAXBAR dup(0)
bar_x    dw MAXBAR dup(0)       ; world x of its left edge
bar_y    dw MAXBAR dup(0)       ; screen y of its top edge
bar_t    dw MAXBAR dup(0)
k_i      db 0                   ; K = bomb
k_x      db 0                   ; X = roll / crawl
k_sp     db 0                   ; SPACE = jump
bomb_cd  dw 0                   ; frames to wait before the next bomb
MAXBOMB  EQU 5                  ; bombs on screen at once: slots 0-2 = Batman's, 3-4 = the Joker's
BATBOMB  EQU 3                  ; slots Batman may use
bomb_st  dw MAXBOMB dup(0)      ; 0 free, 1 flying, 2 fuse burning, 3 exploding
bomb_x   dw MAXBOMB dup(0)      ; world x of its left edge
bomb_y   dw MAXBOMB dup(0)      ; screen y of its top edge
bomb_vx  dw MAXBOMB dup(0)      ; sideways speed (negative = left)
bomb_vy  dw MAXBOMB dup(0)      ; up/down speed (negative = up)
bomb_t   dw MAXBOMB dup(0)      ; frame counter of the current state
blt_cx   dw 0                   ; explosion drawing variables
blt_cy   dw 0
blt_r    dw 0
blt_col  dw 0
bomb_img  db 0,0,0,0,14,0,0     ; 7x7 bomb, red spark
          db 0,0,0,2,2,0,0
          db 0,0,12,12,12,0,0
          db 0,12,3,12,12,12,0
          db 0,12,3,12,12,12,0
          db 0,12,12,12,12,12,0
          db 0,0,12,12,12,0,0
bomb_img2 db 0,0,0,0,1,0,0      ; same bomb, white spark (blink)
          db 0,0,0,2,2,0,0
          db 0,0,12,12,12,0,0
          db 0,12,3,12,12,12,0
          db 0,12,3,12,12,12,0
          db 0,12,12,12,12,12,0
          db 0,0,12,12,12,0,0
bar_img  db 3,0,0,3,0,3,0,0,3
         db 3,3,12,3,1,3,12,3,3
         db 0,3,12,12,12,12,12,3,0
         db 0,0,3,12,12,12,3,0,0
         db 0,0,0,3,0,3,0,0,0
bar_img2 db 0,0,0,3,0,3,0,0,0
         db 0,0,3,12,12,12,3,0,0
         db 0,3,12,12,12,12,12,3,0
         db 3,3,12,3,1,3,12,3,3
         db 3,0,0,3,0,3,0,0,3
; Robin's weapon (from the gameplay video): a spinning green ball (palette slots 18 / 21 green, 16 spark), 2 pictures that alternate
bar_rimg  db 0,0,21,21,21,21,21,0,0
          db 0,21,18,18,16,21,18,21,0
          db 0,21,18,21,18,18,18,21,0
          db 0,21,18,18,21,18,21,21,0
          db 0,0,21,21,21,21,21,0,0
bar_rimg2 db 0,0,21,21,21,21,21,0,0
          db 0,21,21,18,18,18,21,21,0
          db 0,21,18,18,21,18,16,21,0
          db 0,21,21,18,18,21,18,21,0
          db 0,0,21,21,21,21,21,0,0
cam_x    dw 0                   ; camera (world x of the left screen edge)
wx       dw 0                   ; Batman world x
hp       dw 0                   ; health bar height
; ---- duel vs the Joker ----
fight_on db 0                   ; 1 = the duel has started
fphase   db 0                   ; 0 intro, 1 fighting, 2 round over, 3 match over
f_timer  dw 0                   ; frames left in the current phase
fight_len dw 0                  ; banner switches to FIGHT! when f_timer drops to this (set in ResetRound)
; ---- voice clips (Sound Blaster) ----
fnamesfx db "SFX.BIN",0
fnamecr  db "CRAWL.BIN",0
crawl_seg dw 0                  ; segment of the crawl pictures (0 = CRAWL.BIN not loaded: X does nothing)
fnamejp  db "JUMP.BIN",0
jump_seg dw 0                   ; segment of the jump pictures (0 = JUMP.BIN not loaded: SPACE does nothing)
sp_lock  db 0                   ; 1 = SPACE was used for a jump and is still held (no bunny hopping)
ju_tab   db 3,8,13,18,22,27     ; jump picture n is shown while act_t < ju_tab[n] (last picture: the rest)
sfx_ok   db 0                   ; 1 = Sound Blaster found and SFX.BIN loaded
sfx_on   db 0                   ; 1 = a clip is playing
sfx_pend db 0                   ; 1 = play the ROUND n voice on the next intro frame
sfx_end  dw 0                   ; BIOS tick when the playing clip ends
sfx_alloc dw 0                  ; DOS block of the DMA buffer
dma_seg  dw 0                   ; segment of the buffer (never crosses a 64K page)
sfx_tc   db 0                   ; DSP time constant of the clip being played
sfx_tk   dw 0                   ; length of the clip in BIOS ticks
win_seq  db 0                   ; 1 = VICTORY music playing, then the YOU WIN voice follows
sfx_tab  dw 85 dup(0)           ; 17 clips x 5 words: offset lo, offset hi, length, time constant, ticks
f_round  db 1                   ; round 1..3
bwins    db 0                   ; rounds won by Batman
ewins    db 0                   ; rounds won by the Joker
f_result db 0                   ; 1 = Batman won the match, 2 = Joker won
fcam     dw 0                   ; camera is locked here during the duel
frozen   db 0                   ; 1 = Batman cannot be controlled this frame
fexit    db 0                   ; 1 = leave the game
e_x      dw 0                   ; Joker world x (centre)
e_hp     dw 0                   ; Joker health (this round)
e_maxhp  dw 0                   ; his health at the start of the round (the bar is e_hp / e_maxhp)
e_weap   db 0                   ; weapon in his hand: 0 pistol, 1 tommy gun, 2 shotgun
e_burst  dw 0                   ; tommy gun: bullets still to come in this burst
e_bgap   dw 0                   ; tommy gun: frames until the next bullet of the burst
e_hits   db 0                   ; hits taken since he last staggered (super armor)
e_hf     dw 0                   ; frames of white flash after a hit
e_dcd    dw 0                   ; frames before he may dash back again
e_fl     dw 0                   ; frames of muzzle flash left
e_dir    db 1                   ; 0 = Joker faces right, 1 = faces left
e_st     db 0                   ; 0 walk/idle, 1 wind-up, 2 strike, 3 hurt, 4 KO, 5 dash back, 6 jump
e_tm     dw 0                   ; frames in the current state
e_wait     dw 0                   ; frames before he may attack again
e_walk   dw 0                   ; walk animation counter
e_jy     dw 0                   ; Joker jump: height above the ground
e_jvx    dw 0                   ; Joker jump: sideways speed (negative = left)
binv     dw 0                   ; Batman blink / invulnerable frames after a hit
kick_hit db 0                   ; this kick already hit
jsx      dw 0                   ; screen x of the figure being drawn
js_y     dw 0                   ; Joker sprite drawing variables
js_sx    dw 0
js_w     dw 0
js_h     dw 0
js_flip  db 0
js_flash db 0                   ; 0 = normal colors, else every pixel in this color
js_off   dw 0
bul_on   dw MAXBUL dup(0)       ; 0 = free slot, else 1 pistol bullet, 2 tommy gun bullet, 3 shotgun blast
bul_dir  dw MAXBUL dup(0)       ; 0 = flies right, 1 = flies left
bul_x    dw MAXBUL dup(0)       ; world x of its head
bul_life dw MAXBUL dup(0)       ; frames it can still fly (the shotgun blast has a short range)
; ---- the Joker's weapons / difficulty tables (0 = pistol, 1 = tommy gun, 2 = shotgun, 3 = bomb;
;      for Catwoman slot 3 is her WHIP LASH: bdmg[3] is its damage, there is no bomb) ----
jhp      dw 37,37,37            ; his health in round 1, 2, 3  (original size = TUBE_H = 37)
wrange   dw 140,160,90,150       ; distance he stops at and shoots from
wwind    dw 8,7,10,9            ; wind-up frames before the shot (was 14,12,18,16: much quicker now)
wstrike  dw 14,10,8,8           ; frames the strike lasts (was 8,16,10,10; the tommy gun burst still fits: 3 bullets 4 frames apart)
bspd     dw 9,12,8              ; projectile speed, pixels per frame
bdmg     dw 4,3,8,6             ; damage to Batman: pistol, tommy, shotgun, bomb (NORMAL; HARD adds 2 per hit)
wpick    db 0,0,1,3, 0,1,2,3, 1,2,3,3   ; weapon draw: 4 entries per round (round 1, 2, 3)
wpickc   db 1,3,1,3, 1,2,3,3, 1,2,3,3   ; the same draw for Catwoman: no weapon 0 (the old WHIP bullet), only CLAWS, KICK and LASH
sPistol  db "PISTOL",0
sTommy   db "TOMMY GUN",0
sShotgun db "SHOTGUN",0
sBomb    db "BOMB",0
wname    dw offset sPistol,offset sTommy,offset sShotgun,offset sBomb
sWhip    db "WHIP",0            ; stage 2: names of her attacks (same 4 slots as the weapons)
sClaws   db "CLAWS",0
sKick    db "KICK",0
sLash    db "LASH",0            ; slot 3 = her whip lash (this used to be a lobbed smoke bomb)
wname2   dw offset sWhip,offset sClaws,offset sKick,offset sLash
sPGun    db "UMBRELLA GUN",0    ; the Penguin: names of his attacks (same 4 slots as the weapons)
sPJab    db "UMBRELLA JAB",0    ; slot 1 = close-range jab (her claws)
sPBlast  db "UMBRELLA BLAST",0  ; slot 2 = shot from the umbrella (her kick)
sPLunge  db "UMBRELLA LUNGE",0  ; slot 3 = long thrust (her whip lash)
wname3   dw offset sPGun,offset sPJab,offset sPBlast,offset sPLunge
bk_t     dw 0                   ; frames since Batman was shot down
sFight   db "FIGHT!",0
sKO      db "K.O.",0
sRoundN  db "ROUND 1",0
sYouWin  db "YOU WIN",0
sGameOv  db "GAME OVER",0
anim_f   db 0
anim_t   db 0
moving   db 0
k_left   db 0
k_right  db 0
k_a      db 0
k_s      db 0
; ---- PLAYER 2 (plays the enemy): arrows + , . / ; ----
p2_on    db 1                   ; 1 = a second human plays the enemy (F2 = back to the CPU and again)
p2_f2    db 0                   ; F2 is still held (no flicker)
p2_l     db 0                   ; LEFT arrow
p2_r     db 0                   ; RIGHT arrow
p2_u     db 0                   ; UP arrow    = jump (Penguin: umbrella ride)
p2_d     db 0                   ; DOWN arrow  = dash back (Penguin on the umbrella: dive now)
p2_a     db 4 dup(0)            ; the four attack keys:  ,  .  /  ;
p2_cc    dw 0                   ; frames before the chopper may fire again (Penguin, key ;)
P2_CD    EQU 14                 ; frames the enemy rests between two attacks when a human plays him
P2_CHOP  EQU 40                 ; frames between two chopper salvos
; attack key -> attack slot (0 pistol, 1 tommy gun / claws / jab, 2 shotgun / kick / blast, 3 bomb / lash / lunge, 4 chopper, 0FFh nothing)
;           key1 key2 key3 key4
p2_map   db 0,1,2,3             ; THE JOKER : pistol, tommy gun, shotgun, bomb
         db 1,2,3,0FFh          ; CATWOMAN  : claws, kick, whip lash, -
         db 1,2,3,4             ; THE PENGUIN: umbrella jab, umbrella blast, lunge, chopper salvo
sP2tag   db "2P",0
sCPUtag  db "CPU",0
k_esc    db 0
old9_off dw 0
old9_seg dw 0
bat_dir  db 0                   ; 0 = facing right, 1 = facing left
score    dw 0
scorestr db "00000",0
sp_w     dw 0
sp_h     dw 0
bufseg2  dw 0                   ; off-screen buffer for the option background
titlepal db 576 dup(0)          ; palette of TITLE.BIN  (colors 64..255)
optpal   db 576 dup(0)          ; palette of OPTION.BIN (colors 64..255)

; ---------------- title menu + option mode ----------------
sOption  db "OPTION",0
sOpTitle db "OPTION MODE",0
sOpLevel db "LEVEL",0
sOpCtrl  db "CONTROL",0
sOpMusic db "MUSIC",0
sOpSound db "SOUND MODE",0
sOpExit  db "START TO EXIT",0
sOpHint  db "UP/DOWN:SELECT  LEFT/RIGHT:CHANGE",0
sNormal  db "NORMAL",0
sHard    db "HARD",0
sOn      db "ON",0
sOff     db "OFF",0
sStereo  db "STEREO",0
sMono    db "MONO",0
cBack    db "BACK",0
cFwd     db "FORWARD",0
cJump    db "JUMP",0
cPunch   db "PUNCH",0
cItem    db "ITEM",0
cGuard   db "GUARD",0
kBack    db "A",0
kFwd     db "S",0
kJump    db "SPACE",0
kPunch   db "J",0
kItem    db "D",0
kGuard   db "K",0
menusel  db 0
optsel   db 0
opt_level  db 0                 ; 0 = NORMAL, 1 = HARD
opt_music  db 1                 ; 0 = OFF, 1 = ON
opt_sound  db 1                 ; 0 = MONO, 1 = STEREO
oplab   dw offset sOpLevel,offset sOpMusic,offset sOpSound
row_y   dw 30,128,142,160
lvl_tab dw offset sNormal,offset sHard
mus_tab dw offset sOff,offset sOn
snd_tab dw offset sMono,offset sStereo
ctl_tab dw offset cBack,offset kBack
        dw offset cFwd,offset kFwd
        dw offset cJump,offset kJump
        dw offset cPunch,offset kPunch
        dw offset cItem,offset kItem
        dw offset cGuard,offset kGuard

lAlfred db "ALFRED",0
lBruce  db "BRUCE W.",0
lHarley db "HARLEY.Q",0
lJoker  db "THE JOKER",0
lBatman db "BATMAN",0
lCat    db "CATWOMAN",0
lPeng   db "THE PENGUIN",0
e_name  dw offset lJoker        ; name shown above the enemy health bar (changes in stage 2)
enemy_no db 1                   ; 1 = the Joker, 2 = stage 2 enemy
fnamest2 db "STAGE2.BIN",0      ; stage 2 background (320 x 200, colors 64..255 of STAGE.BIN)
fnamecat db "ENEMY2.BIN",0      ; enemy 2 pictures: 33 palette bytes + 8 pictures of 80 x 64
fnamepeng db "ENEMY3.BIN",0     ; the PENGUIN: same layout as ENEMY2.BIN (33 palette bytes + 8 pictures of 80 x 64 + 6 of 144 x 64)
cat_fname dw offset fnamecat    ; file that LoadCat reads: ENEMY2.BIN (Catwoman) or ENEMY3.BIN (the Penguin)
cat_on   db 0                   ; 1 = ENEMY2.BIN loaded and enemy 2 is on screen
cat_pose dw 0                   ; picture to draw: 0 stand, 1 walk, 2 wind-up, 3 attack, 4 hurt, 5 dash, 6 jump, 7 down,
                                ;   8 whip wind-up, 9 whip lash, 10 whip fully out, 11 claws out (wind-up), 12 claw slash, 13 lunge
                                ;   (poses 8..13 are 144 x 64)
cat_whip db 0                   ; 1 = ENEMY2.BIN also held her 3 whip pictures (they live in street screen 4)
cat_pal  db 33 dup(0)           ; her 11 colors (palette slots 48..58)
fnamepbg db "PENBG.BIN",0         ; the Penguin's own background (320 x 200, own colors in slots 64..)
pbg_pal  db 145 dup(0)          ; color count + up to 48 colors
fnamepfly db "PENFLY.BIN",0     ; the Penguin's flying pictures + the chopper (optional: without it he just jumps)
pen_on   db 0                   ; 1 = fighting the Penguin (umbrella ride + chopper are active)
pen_fly  db 0                   ; 1 = PENFLY.BIN loaded
pen_pal  db 15 dup(0)           ; chopper colors (palette slots 59..63)
p_cd     dw 0                   ; frames before the next umbrella ride
pf_f     dw 0                   ; flying picture being drawn
ss_seg   dw 0                   ; DrawSegSpr: segment, offset, size of the picture
ss_off   dw 0
ss_w     dw 0
ss_h     dw 0
ch_st    db 0                   ; chopper: 0 away, 1 flying over
ch_t     dw 0                   ; frames until the next pass
ch_x     dw 0                   ; screen x of its middle
ch_dir   db 0                   ; 0 flies right, 1 flies left
ch_fire  dw 0                   ; frames until the next shot
ch_fl    dw 0                   ; frames of muzzle flash left
ch_fx    dw 0                   ; muzzle flash position
ch_fy    dw 0
ch_n     dw 0                   ; frame counter (rotor flicker, bobbing)
ch_tg    db 0                   ; which pod fires next
fl_on    dw MAXFL dup(0)        ; 0 free, 1 falling, 2 burning on the floor
fl_x     dw MAXFL dup(0)        ; world x of its middle
fl_y     dw MAXFL dup(0)        ; screen y of its top
fl_vx    dw MAXFL dup(0)        ; missile speed sideways (pixels per frame)
fl_vy    dw MAXFL dup(0)        ; missile speed downwards
fl_ty    dw MAXFL dup(0)        ; missile kind: 0 aimed, 1 straight down, 2 spread, 3 heavy
ex_r     dw 0                   ; explosion radius being drawn
ex_cx    dw 0                   ; explosion middle column (screen)
ch_wx    dw 0                   ; world x of the pod that just fired
mis_col  db 1,3,12,10,2         ; missile: white head, grey body, orange / gold exhaust
exp_col  db 14,10,2             ; explosion: red, orange, gold
fl_t     dw MAXFL dup(0)        ; frames in the current state
; ---------------- character / enemy selection (see SELECT.INC) ----------------
fnamerob   db "ROBIN.BIN",0      ; Robin idle + run frames (a sprite atlas like the one in STAGE.BIN)
fnamerob2  db "ROBIN2.BIN",0     ; Robin punch / throw pose / jump kick pictures (45120 bytes, same cells as Batman's atlas 2)
fnamesel   db "SELECT.BIN",0   ; 384 palette bytes (slots 64..191) + Batman (37x57), Robin (58x114), Catwoman (128x96) + Penguin (128x96) pictures
player_sel db 0                 ; hero the player chose: 0 = BATMAN, 1 = ROBIN
enemy_sel  db 0                 ; boss the player chose: 0 = THE JOKER, 1 = CATWOMAN, 2 = THE PENGUIN
sel_mode   db 0                 ; menu on screen: 0 = hero, 1 = enemy
sel_cur    db 0                 ; highlighted card (0 = left, 1 = middle / right)
sel_n      db 2                 ; number of cards on screen: hero menu 2, enemy menu 3
card_w     dw 136               ; width of one card: hero menu 136, enemy menu 100
card_base  dw 0                 ; byte offset into card_x: 0 = the two-card row, 4 = the three-card row
pic_skip   dw 0                 ; source bytes to skip after every row of SelBlit1 (cropped pictures)
sel_pos    db 0                 ; card being drawn
sel_conf   db 0                 ; 1 = ENTER pressed (fast flash)
sel_ok     db 0                 ; 1 = SELECT.BIN loaded
seljok_ok  db 0                 ; 1 = SELECT.BIN also has the Joker portrait
sel_cx     dw 0                 ; screen x of the card being drawn
sel_col    dw 2                 ; highlight color of this frame
selseg     dw 0                 ; segment of the portraits (re-uses bufseg2)
pic_x      dw 0                 ; picture blit variables
pic_y      dw 0
pic_w      dw 0
pic_h      dw 0
pic_seg    dw 0
pic_off    dw 0
card_x     dw 14,170               ; two cards
           dw 6,110,214            ; three cards
lRobin     db "ROBIN",0
sSelHero   db "CHOOSE YOUR HERO",0
sSelFoe    db "CHOOSE YOUR ENEMY",0
sSelHint   db "ARROWS:CHOOSE  ENTER:OK  ESC:BACK",0
sdB1 db "THE DARK KNIGHT OF GOTHAM CITY",0
sdB2 db "PUNCH, KICK, BATARANG AND BOMB",0
sdR1 db "THE BOY WONDER",0
sdR2 db "PUNCH, DIVE KICK AND BATARANG",0
sdJ1 db "THE CLOWN PRINCE OF CRIME",0
sdJ2 db "PISTOL, TOMMY GUN, SHOTGUN, BOMB",0
sdC1 db "THE CAT BURGLAR OF GOTHAM CITY",0
sdC2 db "FAST: CLAWS, KICK AND WHIP LASH",0
sdP1 db "THE GENTLEMAN OF CRIME",0
sdP2 db "UMBRELLA GUN, JAB, BLAST AND LUNGE",0
sel_name dw offset lBatman,offset lRobin,offset lJoker,offset lCat,offset lPeng
sel_d1   dw offset sdB1,offset sdR1,offset sdJ1,offset sdC1,offset sdP1
sel_d2   dw offset sdB2,offset sdR2,offset sdJ2,offset sdC2,offset sdP2
; Robin: Batman's palette index -> Robin's index (colors 16..31 = rob_pal); 0 stays 0
rob_map label byte
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 16,16,16,25,25,25,25,25,25,25,25,17,25,25,25,25
    db 25,16,16,17,25,25,27,17,27,17,17,27,27,27,27,16
    db 16,16,16,16,16,25,16,27,27,17,17,17,17,17,17,27
    db 27,29,17,17,17,17,17,17,17,17,17,17,27,17,17,17
    db 17,16,16,16,16,16,16,16,16,16,27,27,27,16,27,16
    db 17,17,17,17,29,29,29,29,29,29,29,29,29,31,29,17
    db 17,17,17,17,17,17,17,17,17,17,17,17,17,17,17,17
    db 17,17,17,17,17,17,17,17,16,16,16,16,16,16,31,31
    db 29,29,31,31,31,31,31,31,31,31,17,17,17,17,17,31
    db 31,31,31,31,29,31,31,31,31,31,31,31,31,29,29,31
    db 31,31,31,31,31,31,31,31,31,31,29,29,29,29,29,31
    db 31,29,31,31,31,31,31,31,31,31,31,31,31,31,31,31
rob_pal label byte
    db 31,18, 5     ; slot 16
    db  9,13, 6     ; slot 17
    db  1,17, 3     ; slot 18
    db  1,17, 4     ; slot 19
    db  1,17, 3     ; slot 20
    db  1,10, 3     ; slot 21
    db  1, 9, 3     ; slot 22
    db  1, 9, 3     ; slot 23
    db  1,14, 2     ; slot 24
    db 34, 4, 2     ; slot 25
    db 20, 1, 1     ; slot 26
    db 13, 4, 2     ; slot 27
    db  3, 8, 4     ; slot 28
    db  4, 5, 5     ; slot 29
    db  1, 3, 3     ; slot 30
    db  2, 2, 4     ; slot 31
; Robin sprite table (atlas x, atlas y, w, h, anchor x, screen y): idle + 14 run frames, copied over spr_tab 0..14 when ROBIN.BIN is found
rob_tab label word
    dw 0,0,49,64,23,116
    dw 50,0,64,66,33,109
    dw 50,0,64,66,33,109
    dw 115,0,65,67,32,108
    dw 115,0,65,67,32,108
    dw 181,0,66,70,33,110
    dw 181,0,66,70,33,110
    dw 248,0,66,67,33,113
    dw 248,0,66,67,33,113
    dw 0,71,48,68,22,112
    dw 0,71,48,68,22,112
    dw 49,71,66,66,33,109
    dw 49,71,66,66,33,109
    dw 116,71,66,69,32,111
    dw 116,71,66,69,32,111
; label offset, label x  (indexed by speaker id - 1)
spk_tab dw offset lAlfred,21
        dw offset lBruce,13
        dw offset lHarley,13
        dw offset lJoker,9
        dw offset lBatman,21

tEmpty db 0
t1a  db "Master Bruce,",0
t1b  db "we've picked up",0
t2a  db "a suspicious",0
t2b  db "sounding broadcast.",0
t3a  db "Okay. Put it on",0
t3b  db "the monitor.",0
t4a  db "Hello, hello. This is",0
t4b  db "The Joker Channel.",0
t5a  db "And now for an urgent",0
t5b  db "message from",0
t6a  db "The Joker himself.",0
t6b  db "Here...he...is...",0
t7a  db "Are you watching,",0
t7b  db "Batman? I've prepared",0
t8a  db "Gotham City Amusement",0
t8b  db "Park just for all",0
t9a  db "those good little boys",0
t9b  db "and girls of Gotham City.",0
t10a db "Tomorrow is a real",0
t10b db "'scream' if you know",0
t11a db "what I mean.",0
t11b db "Ha Ha Ha Ha!",0
t12a db "Well, everyone, thanks",0
t12b db "for watching",0
t13a db "The Joker Channel. See",0
t13b db "you next time. Bye.",0
t14a db "Master Bruce, this is",0
t14b db "undoubtedly a trap of",0
t15a db "some kind.",0
t16a db "I know, Alfred. But",0
t16b db "I still have to go.",0
t17a db "Quickly! Prepare the",0
t17b db "equipment!",0
t18a db "Of course,",0
t18b db "Master Bruce.",0

; ---------------- story script ----------------------------
; record = monitor, speaker, auto-frames (0 = wait key), line1, line2
script label byte
    db M_BLACK,S_ALFRED
    dw 0,offset t1a,offset t1b
    db M_BLACK,S_ALFRED
    dw 0,offset t2a,offset t2b
    db M_BLACK,S_BRUCE
    dw 0,offset t3a,offset t3b
    db M_HARLEY,S_HARLEY
    dw 0,offset t4a,offset t4b
    db M_HARLEY,S_HARLEY
    dw 0,offset t5a,offset t5b
    db M_HARLEY,S_HARLEY
    dw 0,offset t6a,offset t6b
    db M_JOKER,S_JOKER
    dw 0,offset t7a,offset t7b
    db M_JOKER,S_JOKER
    dw 0,offset t8a,offset t8b
    db M_JOKER,S_JOKER
    dw 0,offset t9a,offset t9b
    db M_JOKER,S_JOKER
    dw 0,offset t10a,offset t10b
    db M_JOKER,S_JOKER
    dw 0,offset t11a,offset t11b
    db M_PARK,S_NONE                    ; amusement park image (auto)
    dw 80,offset tEmpty,offset tEmpty
    db M_PARKH,S_HARLEY
    dw 0,offset t12a,offset t12b
    db M_PARKH,S_HARLEY
    dw 0,offset t13a,offset t13b
    db M_STATIC,S_NONE                  ; TV static (auto)
    dw 60,offset tEmpty,offset tEmpty
    db M_BLACK,S_ALFRED
    dw 0,offset t14a,offset t14b
    db M_BLACK,S_ALFRED
    dw 0,offset t15a,offset tEmpty
    db M_BLACK,S_BATMAN
    dw 0,offset t16a,offset t16b
    db M_BLACK,S_BATMAN
    dw 0,offset t17a,offset t17b
script_final label byte                 ; ENTER jumps here (last conversation)
    db M_BLACK,S_ALFRED
    dw 0,offset t18a,offset t18b
    db M_EQUIP,S_NONE                   ; equipment on the monitor (auto)
    dw 200,offset tEmpty,offset tEmpty
    db 0FFh                             ; end of script       ; end of script

; ============================================================
.CODE
; ============================================================
start:
    mov ax,@data
    mov ds,ax

    ; shrink our memory block, then allocate a 64000-byte buffer
    mov ax,ss                   ; size of our program image, worked out by the program itself
    mov bx,sp                   ; (the old fixed 0F40h became too small when code was added)
    add bx,15
    shr bx,4
    add bx,ax                   ; end of the stack = end of the image (paragraph)
    mov ax,es                   ; ES = PSP at program start
    sub bx,ax                   ; bx = image size in paragraphs
    inc bx                      ; 1 paragraph of safety
    mov ah,4Ah
    int 21h
    mov bx,0FA0h                ; 4000 paragraphs = 64000 bytes
    mov ah,48h
    int 21h
    jc no_mem
    mov [bufseg],ax
    mov bx,0FA0h                ; second 64000-byte buffer (option background)
    mov ah,48h
    int 21h
    jc no_mem
    mov [bufseg2],ax

    ; pointer to the ROM 8x8 font
    mov ax,1130h
    mov bh,3
    int 10h
    mov [font_seg],es
    mov [font_off],bp

    call LoadJokerTv            ; JOKERTV.BIN -> palH + jokertv_img

    mov ax,13h                  ; VGA mode 13h
    int 10h

    call InitPal
    mov al,32
    call SetPal

    mov dx,offset fname2        ; OPTION.BIN -> second buffer
    mov si,offset optpal
    mov ax,[bufseg2]
    call LoadBin

    ; ---------- 1) TITLE SCREEN ----------
    call DrawTitle              ; loads TITLE.BIN into the buffer
    call SlideTitle             ; slide up from the bottom to center
    mov word ptr [drawseg],0A000h
    mov word ptr [blink],0
    mov byte ptr [menusel],0

title_wait:
    inc word ptr [blink]
    call DrawMenu
    call WaitVsync
    mov ah,1
    int 16h
    jz title_wait
    xor ah,ah
    int 16h
    cmp ah,1                    ; ESC = quit
    je quit
    cmp ah,48h                  ; UP
    je t_flip
    cmp ah,50h                  ; DOWN
    je t_flip
    cmp al,13                   ; ENTER
    je t_enter
    cmp al,' '                  ; SPACE
    je t_enter
    jmp title_wait
t_flip:
    xor byte ptr [menusel],1
    jmp title_wait
t_enter:
    cmp byte ptr [menusel],0
    je t_go
    call OptionMode
    jmp title_wait

    ; ---------- 2) STORY CUTSCENE ----------
t_go:
    call FadeOut
    call ShowAmused             ; "Amused to Death" card, then the story
    call UseBrucePal
    call UseHarleyPal
    call UseJokerPal            ; new
    call UseJokerTvPal
    call UseBatmanPal
    call UseEquipPal            ; new
    mov word ptr [drawseg],0A000h
    RECTF 0,0,320,200,0
    call DrawConsole
    mov byte ptr [curmon],0FFh
    mov byte ptr [skipf],0
    call FadeIn
    mov byte ptr [jumpf],0
    call FlushKeys              ; ignore the ENTER that left the title / amused card

    mov di,offset script
cs_loop:
    cmp byte ptr [di],0FFh
    je cs_done
    mov byte ptr [canjmp],0     ; ENTER may skip only before the last conversation
    cmp di,offset script_final
    jae cs_nj
    mov byte ptr [canjmp],1
cs_nj:
    mov al,[di]                 ; monitor id
    cmp al,[curmon]
    je cs_same
    mov [curmon],al
    call DrawMonitor
cs_same:
    mov al,[di+1]               ; speaker id
    call DrawPortrait
    RECTF 86,148,226,48,0       ; clear text box
    mov cx,[di+2]               ; auto frames?
    or cx,cx
    jz cs_type
    call AutoWait
    jmp cs_chk
cs_type:
    mov bx,[di+4]
    mov dx,[di+6]
    call TypeLines
    cmp byte ptr [skipf],1
    je cs_done
    cmp byte ptr [jumpf],0
    jne cs_chk                  ; ENTER already pressed: no delay
    call PageDelay              ; auto-advance after a short pause
cs_chk:
    cmp byte ptr [skipf],1
    je cs_done
    cmp byte ptr [jumpf],0
    je cs_next
    mov byte ptr [jumpf],0      ; ENTER: jump straight to the last conversation
    mov di,offset script_final
    jmp cs_loop
cs_next:
    add di,8
    jmp cs_loop

cs_done:
    call FadeOut
    call FlushKeys              ; queued ENTERs must not reach the hero menu
    mov word ptr [drawseg],0A000h
    RECTF 0,0,320,200,0
    call CharSelect             ; NEW: hero menu -> enemy menu (SELECT.INC)
    jc quit                     ; ESC in the hero menu = leave the game
    call StartGame              ; plays [player_sel] against [enemy_sel]

quit:
    mov ax,3                    ; back to text mode
    int 10h
    mov ax,4C00h
    int 21h

no_mem:
    mov dx,offset msgmem
    mov ah,9
    int 21h
    mov ax,4C01h
    int 21h

; ============================================================
;  STARTGAME - Phase 1: scrolling street, Batman runs
;  A / S or LEFT / RIGHT = move, J = punch, W = jump kick, L = batarang (also in the air), K = bomb, ESC = leave
;  Needs STAGE.BIN + STAGE.INC (street 1600x200 + sprite atlas)
; ============================================================
SPEED     EQU 8                 ; pixels per frame (bigger = faster)
WORLD_W   EQU 1600
START_WX  EQU 70                ; Batman starts here (world x)
CAM_LEAD  EQU 140               ; camera starts moving when Batman passes this screen x
CAM_MAX   EQU WORLD_W-320
MIN_SX    EQU 30                ; Batman cannot walk left of this screen x
MAX_WX    EQU WORLD_W-30
ANIM_RATE EQU 1                 ; frames per animation step (bigger = slower)
PUNCH_LEN EQU 14                ; frames the punch lasts
CR_ROLLF  EQU 8                 ; X: frames of the forward roll (8 pictures x 2 frames)
CR_RSPD   EQU 8                 ; X: pixels per frame while he rolls
CR_SPD    EQU 8                 ; X: pixels per frame while he crawls (hold X + arrow / A / S)  (was 2 = slow motion)
CR_ANIM   EQU 2                 ; X: frames per crawl picture (was 8 = slow motion, smaller = faster legs; 96 must divide by it)
JU_LEN    EQU 18                ; SPACE: frames of one jump (bigger = floatier)
JU_HGT    EQU 56                ; SPACE: jump height in pixels
JU_H4     EQU JU_HGT*4
JU_SPEED  EQU 5                 ; SPACE: pixels per frame sideways in the air (arrow / A / S)
JK_LEN    EQU 12                ; frames the jump kick lasts
JK_H4     EQU 80                ; 4 x jump height (20 pixels)
JK_SPEED  EQU 8                 ; pixels per frame while jump kicking (8 x 12 frames = about 96 pixels in total)
THROW_LEN EQU 6                ; frames of the throwing pose
BOMB_VX    EQU 5                ; bomb sideways pixels per frame
BOMB_GROUND EQU 172             ; screen y where the bomb lands (top edge)
BOMB_CD    EQU 6                ; frames between bombs while holding K
FUSE_LEN   EQU 12               ; frames the fuse burns after landing
BLAST_LEN  EQU 8                ; frames the explosion lasts
AIR_CD    EQU 3                 ; frames between batarangs while holding L in the air
BAR_SPEED EQU 8                 ; batarang pixels per frame
BAR_LIFE  EQU 40                ; batarang flies this many frames at most

; ---- duel settings ----
FIGHT_WX    EQU 700             ; the duel starts when Batman walks past this world x
STAGE2_CAM  EQU 640             ; stage 2: camera x = street screen 2 exactly (STAGE2.BIN goes there)
CAT_W       EQU 80              ; ENEMY2.BIN: every picture is 80 x 64, 0 = transparent
CAT_H       EQU 64
CAT_ANCH    EQU 40              ; column of her body inside every picture
CAT_BYTES   EQU 8*CAT_W*CAT_H   ; 40960 (the pictures live in street screen 3, which stage 2 does not use)
WHIP_W      EQU 144             ; her 3 whip pictures (after the 8 above in ENEMY2.BIN) are 144 x 64, 0 = transparent
WHIP_ANCH   EQU 108             ; column of her body inside a whip picture (the whip trails out to the left)
WHIP_BYTES  EQU 3*WHIP_W*CAT_H  ; 27648 (they live in street screen 4, which stage 2 does not use either)
WHIP_REACH  EQU 100             ; the lash hits Batman when he is this close (x) and in front of her
WHIP_RANGE  EQU 88              ; she walks up to this distance before she starts the wind-up
WHIP_HITF   EQU 3               ; strike frame where the whip is fully out and the lash lands
WHIP_WIND   EQU 4               ; her whip wind-up frames (the shared table says 16)
WHIP_STRIKE EQU 5               ; her whip strike frames (the shared table says 10)
CAT_QUICK   EQU 10             ; she rests this many frames less than the Joker between attacks / weapon changes
EXTRA_BYTES EQU 6*WHIP_W*CAT_H  ; 55296: the 3 whip pictures + the 3 claw pictures (same 144 x 64 size, same anchor), poses 8..13
CLAW_REACH  EQU 52              ; her claw slash hits Batman when he is this close (x) and in front of her
CLAW_RANGE  EQU 44              ; she walks right up to this distance before she starts the claw wind-up
CLAW_HITF   EQU 1               ; strike frame where the slash lands
CLAW_FOLLOW EQU 3               ; strike frame where the slash picture gives way to the lunge picture
CLAW_WIND   EQU 3               ; her claw wind-up frames (the shared table says 12 for the tommy gun)
CLAW_STRIKE EQU 5               ; her claw strike frames (the shared table says 16)
WHIP_JUMP   EQU 10              ; Batman in the air this high is safe: the whip passes under him
; ---- the Penguin's UMBRELLA RIDE and the CHOPPER (pictures in PENFLY.BIN, tables in PENFLY.INC) ----
PF_W        EQU 64              ; PENFLY.BIN: 5 flying Penguin pictures of 64 x 64 (palette 48..58), 0 = transparent
PF_H        EQU 64
PF_N        EQU 5
PF_BYTES    EQU PF_N*PF_W*PF_H  ; 20480 (they live at the end of street screen 3, behind the 8 normal pictures)
CH_W        EQU 112             ; then the chopper picture 112 x 56 (palette 49 + 59..63)
CH_H        EQU 56
CH_BYTES    EQU CH_W*CH_H       ; 6272 (end of street screen 4, behind the whip and claw pictures)
RIDE_ALT    EQU 66              ; flying height above the ground
RIDE_RISE   EQU 14              ; frames he takes to lift off
RIDE_GLIDE  EQU 110             ; frames he sweeps over the arena on his umbrella (nothing can hurt him)
DIVE_LEN    EQU 14              ; frames of the dive onto Batman
RIDE_CD     EQU 80              ; frames before he may ride the umbrella again
PEN_WIND    EQU 3               ; Penguin: wind-up frames before an attack (the shared table says 7..10)
PEN_STRIKE  EQU 8               ; Penguin: strike frames
PEN_SPEED   EQU 5               ; Penguin: walking speed
MIS_Y       EQU 168             ; missiles blow up when they reach this row (the floor)
EXPL_LEN    EQU 14              ; frames an explosion lasts
MIS_REACH   EQU 14              ; Batman standing this close (x) to an explosion is hurt (heavy missile: +10)
RIDE_LANDR  EQU 36              ; the dive hurts Batman when he is this close (x) and not jumping
CH_SPD      EQU 3               ; chopper pixels per frame
CH_LEFT     EQU 50              ; it turns round here ...
CH_RIGHT    EQU 270             ; ... and here (it patrols over the arena until the Penguin is down)
CH_RATE     EQU 20              ; frames between its missile salvos
CH_Y        EQU 40              ; chopper top row
FL_AIR      EQU 14              ; frames a fire ball needs to drop from the pod to the floor
FL_Y        EQU 168             ; top row of a fire burning on the floor
FL_LIFE     EQU 190             ; frames a fire burns
FL_REACH    EQU 10              ; Batman standing this close (x) to a fire burns
ARENA_L     EQU 30              ; arena limits, screen x
ARENA_R     EQU 290
PUNCH_DMG   EQU 4               ; damage to the Joker (his health = TUBE_H = 37)
KICK_DMG    EQU 7
BAR_DMG     EQU 3
BOMB_DMG    EQU 8
PUNCH_REACH EQU 62
KICK_REACH  EQU 72
BOMB_REACH  EQU 46
KO_LEN      EQU 100             ; frames the K.O. banner stays (no sound card)
KO_GAP      EQU 20              ; with sound: pause after the K.O. voice (smaller = shorter)
ROUND_LEN   EQU 24              ; frames the "ROUND n" banner stays (smaller = shorter)
FIGHT_LEN   EQU 16              ; frames the "FIGHT!" banner stays (smaller = shorter)
SND_GAP     EQU 6               ; with sound: frames to linger after each voice clip
SB_BASE     EQU 220h            ; Sound Blaster base port (DOSBox default)
SFX_BUF     EQU 14032           ; biggest voice clip in SFX.BIN, rounded up to 16
SFX_PARAS   EQU SFX_BUF/16
FACE_GAP    EQU 90              ; round start: Joker stands this far in front of Batman (face to face)
FACE_BX     EQU 120             ; round 2/3: Batman's screen x at the start of the round
E_SPEED     EQU 3               ; Joker walking speed
CAT_SPEED   EQU 5               ; Catwoman walks faster
E_RANGE     EQU 140             ; he stops and shoots from this distance
E_WIND      EQU 14              ; wind-up frames (the warning)
E_STRIKE    EQU 8               ; strike frames
E_HURT      EQU 12              ; stagger frames
E_CD        EQU 22              ; base pause between attacks (+ random 0..31)
E_REACH     EQU 66              ; distance his punch can hit
E_DMG       EQU 4               ; damage to Batman (NORMAL)
E_DMG_HARD  EQU 6               ; damage to Batman (HARD)
BINV_LEN    EQU 30              ; Batman can not be hit again for this many frames
BUL_SPEED   EQU 9               ; bullet pixels per frame
BUL_HIT     EQU 14              ; bullet hits Batman when this close (x)
BUL_OFS     EQU 22              ; muzzle distance from the Joker's centre
BUL_Y       EQU 139             ; bullet screen y (gun height: 180-JOK_H+GUN_ROW-1)
FLASH_LEN   EQU 6               ; frames the muzzle flash is shown
; ---- hard-to-kill Joker (his health per round is in the jhp table) ----
ARM_HITS    EQU 3               ; super armor: a blow only makes him stagger on every 3rd hit
DODGE_LEN   EQU 8               ; frames of his dash back (nothing can hurt him meanwhile)
DODGE_SPD   EQU 7               ; pixels per frame of that dash
DODGE_CD    EQU 70              ; frames before he may dash back again
JD_LEN      EQU 22              ; Joker jump: frames in the air (bigger = floatier)
JD_HGT      EQU 48              ; Joker jump: height in pixels
JD_H4       EQU JD_HGT*4
JD_SPD      EQU 5               ; Joker jump: pixels per frame sideways (5 x 22 = about 110 pixels)
JD_CD       EQU 45              ; frames before he may jump again
BURST_GAP   EQU 3               ; tommy gun: frames between the bullets of one burst
SHOT_LIFE   EQU 13              ; shotgun blast: frames it flies (short range)
BAR_W       EQU 111             ; width of his health bar in pixels
JB_AIR      EQU 16              ; frames his bomb is in the air (it is thrown to land on Batman)
JB_Y        EQU 126             ; screen y where his bomb leaves his hand
JB_JUMP     EQU 12              ; Batman jumping this high is safe from the blast
DK_HOLD     EQU 5               ; frames each death pose is shown
DK_EDGE     EQU 70              ; keeps the flying Batman on screen

StartGame proc near
    ; free the option background buffer to make room
    mov ax,[bufseg2]
    mov es,ax
    mov ah,49h
    int 21h
    call SoundInit              ; Sound Blaster + SFX.BIN first, before the big pictures use the memory
    call LoadStage
    jc sg_nofile
    call LoadCrawl              ; roll / crawl pictures (silently skipped when missing)
    call LoadJump               ; jump pictures (silently skipped when missing)
    call UseGamePal
    call UseJokerSprPal         ; palette slots 48.. for the Joker sprite
    call ApplyHero              ; Robin chosen: recolor all hero sprites + HUD name (SELECT.INC)
    mov word ptr [drawseg],0A000h
    mov word ptr [cam_x],FIGHT_WX-CAM_LEAD   ; skip the street run: start right at the Joker's arena
    mov word ptr [wx],FIGHT_WX
    mov byte ptr [bat_dir],0
    mov byte ptr [anim_f],0
    mov byte ptr [anim_t],0
    mov word ptr [score],0
    mov word ptr [hp],TUBE_H
    mov byte ptr [k_left],0
    mov byte ptr [k_right],0
    mov byte ptr [k_a],0
    mov byte ptr [k_s],0
    mov byte ptr [p2_l],0
    mov byte ptr [p2_r],0
    mov byte ptr [p2_u],0
    mov byte ptr [p2_d],0
    mov word ptr [p2_a],0
    mov word ptr [p2_a+2],0
    mov word ptr [p2_cc],0
    mov byte ptr [p2_f2],0
    mov byte ptr [k_esc],0
    mov byte ptr [k_j],0
    mov byte ptr [k_k],0
    mov word ptr [thr_cd],0
    mov byte ptr [k_d],0
    push si
    xor si,si
sg_clr:
    mov word ptr [bar_on+si],0
    add si,2
    cmp si,MAXBAR*2
    jb sg_clr
    pop si
    push si
    xor si,si
sg_clb:
    mov word ptr [bomb_st+si],0
    add si,2
    cmp si,MAXBOMB*2
    jb sg_clb
    pop si
    mov byte ptr [k_i],0
    mov byte ptr [k_x],0
    mov byte ptr [k_sp],0
    mov byte ptr [sp_lock],0
    mov byte ptr [fight_on],0
    mov byte ptr [enemy_no],1   ; every new game starts against the Joker
    mov byte ptr [cat_on],0
    mov byte ptr [pen_on],0
    mov byte ptr [pen_fly],0
    mov byte ptr [cat_whip],0
    mov word ptr [e_name],offset lJoker
    mov word ptr [cat_fname],offset fnamecat
    mov byte ptr [f_result],0
    mov byte ptr [win_seq],0
    call ClearBullets
    mov word ptr [bk_t],0
    mov byte ptr [fphase],0
    mov byte ptr [fexit],0
    mov byte ptr [frozen],0
    mov word ptr [binv],0
    mov word ptr [bomb_cd],0
    mov byte ptr [act],0
    mov word ptr [act_t],0
    mov word ptr [jofs],0
    mov word ptr [ofs_y],0
    call InstallKbd
    call FightTick              ; start the duel now, so ROUND 1 and the enemy show from the first frame
    cmp byte ptr [enemy_sel],0  ; Catwoman (1) or the Penguin (2) chosen: stage 2 + that boss fight
    je sg_foe
    call StartStage2
    xor al,al                   ; screen is still black: keep her colors dark until FadeIn
    call SetPal
sg_foe:
    call RenderGame
    mov ax,[bufseg]
    call CopyBuf
    call FadeIn
sg_loop:
    cmp byte ptr [k_esc],0
    jne sg_exit
    call FightTick              ; starts / runs the duel against the Joker
    cmp byte ptr [fexit],0
    jne sg_exit
    cmp byte ptr [frozen],0
    jne sg_frz
    cmp byte ptr [act],0
    jne sg_act
    cmp byte ptr [k_j],0
    je sg_nj
    mov byte ptr [act],1
    mov word ptr [act_t],0
    jmp sg_act
sg_nj:
    cmp byte ptr [k_k],0
    je sg_nk
    mov byte ptr [act],2
    mov word ptr [act_t],0
    jmp sg_act
sg_nk:
    cmp byte ptr [k_d],0
    je sg_ni
    mov byte ptr [act],3
    mov word ptr [act_t],0
    jmp sg_act
sg_ni:
    cmp byte ptr [k_i],0        ; K = throw a bomb with the hand
    je sg_nx
    mov byte ptr [act],4
    mov word ptr [act_t],0
    jmp sg_act
sg_nx:
    cmp byte ptr [k_x],0        ; X = roll forward, then crawl while X is held
    je sg_nsp
    cmp word ptr [crawl_seg],0  ; CRAWL.BIN was loaded?
    je sg_nsp
    mov byte ptr [act],5
    mov word ptr [act_t],0
    jmp sg_act
sg_nsp:
    cmp byte ptr [k_sp],0       ; SPACE = jump
    jne sg_sp1
    mov byte ptr [sp_lock],0    ; SPACE is up: the next press may jump
    jmp sg_noact
sg_sp1:
    cmp byte ptr [sp_lock],0    ; still the same press: no bunny hopping
    jne sg_noact
    cmp word ptr [jump_seg],0   ; JUMP.BIN was loaded?
    je sg_noact
    mov byte ptr [sp_lock],1
    mov byte ptr [act],6
    mov word ptr [act_t],0
sg_act:
    call DoAction
    jmp sg_cam
sg_noact:
    mov byte ptr [moving],0
    ; ---- right ----
    mov al,[k_right]
    or al,[k_s]
    jz sg_chkl
    mov byte ptr [bat_dir],0
    mov byte ptr [moving],1
    mov ax,[wx]
    add ax,SPEED
    cmp ax,MAX_WX
    jbe sg_rok
    mov ax,MAX_WX
sg_rok:
    mov [wx],ax
    jmp sg_cam
sg_frz:                         ; intro / KO banner: Batman stands still
    mov byte ptr [moving],0
    jmp sg_cam
    ; ---- left ----
sg_chkl:
    mov al,[k_left]
    or al,[k_a]
    jz sg_cam
    mov byte ptr [bat_dir],1
    mov byte ptr [moving],1
    mov ax,[wx]
    sub ax,SPEED
    mov bx,MIN_SX               ; left limit = start of the street
    cmp ax,bx
    jge sg_lok
    mov ax,bx
sg_lok:
    mov [wx],ax
    ; ---- camera follows Batman both ways ----
sg_cam:
    cmp byte ptr [fight_on],0
    je sg_cnorm
    call ArenaClamp             ; duel: camera locked, Batman stays in the arena
    jmp sg_cset
sg_cnorm:
    mov ax,[wx]
    sub ax,CAM_LEAD
    jge sg_c1
    xor ax,ax
sg_c1:
    cmp ax,CAM_MAX
    jbe sg_cset
    mov ax,CAM_MAX
sg_cset:
    mov [cam_x],ax
sg_noscr:
    ; ---- run animation ----
    cmp byte ptr [moving],0
    jne sg_anim
    mov byte ptr [anim_f],0
    mov byte ptr [anim_t],0
    jmp sg_draw
sg_anim:
    inc byte ptr [anim_t]
    cmp byte ptr [anim_t],ANIM_RATE
    jb sg_draw
    mov byte ptr [anim_t],0
    inc byte ptr [anim_f]
    cmp byte ptr [anim_f],NRUN
    jb sg_draw
    mov byte ptr [anim_f],0
sg_draw:
    call UpdateBarang
    call UpdateBombs
    call RenderGame
    call WaitVsync
    mov ax,[bufseg]
    call CopyBuf
    jmp sg_loop
sg_exit:
    call RestoreKbd
    call FadeOut
    ret
sg_nofile:
    mov ax,3
    int 10h
    mov dx,offset msgstage
    mov ah,9
    int 21h
    mov ax,4C01h
    int 21h
StartGame endp

; ---- allocate buffers and read STAGE.BIN (carry set = failed) ----
; file: 576 palette bytes, 5 x 64000 street (5 screens side by side),
;       then the 62400-byte sprite atlas (320 wide)
LoadStage proc near
    push ax
    push bx
    push cx
    push dx
    push si
    xor si,si
ls_al:
    mov bx,0FA0h                ; 64000 bytes
    mov ah,48h
    int 21h
    jc ls_fail
    mov [stseg+si],ax
    add si,2
    cmp si,10
    jb ls_al
    mov bx,3901                 ; atlas
    mov ah,48h
    int 21h
    jc ls_fail
    mov [atlseg],ax
    mov bx,ATLAS2_PARAS
    mov ah,48h
    int 21h
    jc ls_fail
    mov [atlseg2],ax
    mov dx,offset fname5
    mov ax,3D00h
    int 21h
    jc ls_fail
    mov bx,ax                   ; file handle
    mov dx,offset gamepal
    mov cx,576
    mov ah,3Fh
    int 21h
    xor si,si
ls_rd:
    push ds
    mov ax,[stseg+si]
    mov ds,ax
    xor dx,dx
    mov cx,64000
    mov ah,3Fh
    int 21h
    pop ds
    add si,2
    cmp si,10
    jb ls_rd
    push ds
    mov ax,[atlseg]
    mov ds,ax
    xor dx,dx
    mov cx,62400
    mov ah,3Fh
    int 21h
    pop ds
    push ds
    mov ax,[atlseg2]
    mov ds,ax
    xor dx,dx
    mov cx,ATLAS2_BYTES
    mov ah,3Fh
    int 21h
    pop ds
    mov ah,3Eh                  ; close
    int 21h
    clc
    jmp ls_x
ls_fail:
    stc
ls_x:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
LoadStage endp

; ---- stage colors (64..255) into the working palette ----
UseGamePal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset gamepal
    mov di,offset palbuf+192
    mov cx,288
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseGamePal endp

; ---- keyboard: our own INT 9 so held keys work ----
InstallKbd proc near
    push ax
    push bx
    push dx
    push ds
    push es
    mov ax,3509h
    int 21h
    mov [old9_off],bx
    mov [old9_seg],es
    push cs
    pop ds
    mov dx,offset KbdISR
    mov ax,2509h
    int 21h
    pop es
    pop ds
    pop dx
    pop bx
    pop ax
    ret
InstallKbd endp

RestoreKbd proc near
    push ax
    push dx
    push ds
    mov dx,[old9_off]
    mov ax,[old9_seg]
    mov ds,ax
    mov ax,2509h
    int 21h
    pop ds
    pop dx
    pop ax
    ret
RestoreKbd endp

KbdISR proc far
    push ax
    push bx
    push ds
    mov ax,@data
    mov ds,ax
    in al,60h
    mov bl,al
    and bl,7Fh                  ; scan code
    mov ah,1                    ; 1 = key down
    test al,80h
    jz kb_set
    xor ah,ah                   ; 0 = key released
kb_set:
    cmp bl,4Bh                  ; LEFT arrow  = player 2 walks left
    jne kb_1
    mov [p2_l],ah
kb_1:
    cmp bl,4Dh                  ; RIGHT arrow = player 2 walks right
    jne kb_2
    mov [p2_r],ah
kb_2:
    cmp bl,1Eh                  ; A = back
    jne kb_3
    mov [k_a],ah
kb_3:
    cmp bl,1Fh                  ; S = forward
    jne kb_4
    mov [k_s],ah
kb_4:
    cmp bl,01h
    jne kb_5
    mov [k_esc],ah
kb_5:
    cmp bl,24h                  ; J = punch
    jne kb_6
    mov [k_j],ah
kb_6:
    cmp bl,11h                  ; W = crawl (Batman) / dive kick (Robin cannot crawl)
    jne kb_7
    cmp byte ptr [player_sel],1
    je kb_6r
    mov [k_x],ah
    jmp kb_7
kb_6r:
    mov [k_k],ah
kb_7:
    cmp bl,17h                  ; I = jump kick (Batman) / dive kick (Robin)
    jne kb_7b
    mov [k_k],ah
kb_7b:
    cmp bl,26h                  ; L = batarang
    jne kb_8
    mov [k_d],ah
kb_8:
    cmp bl,25h                  ; K = bomb
    jne kb_9
    cmp byte ptr [player_sel],1 ; Robin has no bomb: the key is ignored
    je kb_9
    mov [k_i],ah
kb_9:
    cmp bl,39h                  ; SPACE = jump
    jne kb_10
    mov [k_sp],ah
kb_10:
    cmp bl,48h                  ; UP arrow    = player 2 jump / umbrella ride
    jne kb_p1
    mov [p2_u],ah
kb_p1:
    cmp bl,50h                  ; DOWN arrow  = player 2 dash back
    jne kb_p2
    mov [p2_d],ah
kb_p2:
    cmp bl,33h                  ; ,  = player 2 attack 1
    jne kb_p3
    mov [p2_a],ah
kb_p3:
    cmp bl,34h                  ; .  = player 2 attack 2
    jne kb_p4
    mov [p2_a+1],ah
kb_p4:
    cmp bl,35h                  ; /  = player 2 attack 3
    jne kb_p5
    mov [p2_a+2],ah
kb_p5:
    cmp bl,27h                  ; ;  = player 2 attack 4
    jne kb_p6
    mov [p2_a+3],ah
kb_p6:
    cmp bl,3Ch                  ; F2 = the enemy is played by a human / by the CPU
    jne kb_11
    or ah,ah
    jz kb_f2u
    cmp byte ptr [p2_f2],0
    jne kb_11
    mov byte ptr [p2_f2],1
    xor byte ptr [p2_on],1
    jmp kb_11
kb_f2u:
    mov byte ptr [p2_f2],0
kb_11:
    mov al,20h                  ; end of interrupt
    out 20h,al
    pop ds
    pop bx
    pop ax
    iret
KbdISR endp

; ---- batarang: let go, fly, draw ----
SpawnBarang proc near
    push ax
    push si
    xor si,si
spb_find:
    cmp word ptr [bar_on+si],0  ; look for a free slot
    je spb_got
    add si,2
    cmp si,MAXBAR*2
    jb spb_find
    jmp spb_x                   ; all slots busy
spb_got:
    mov al,10                   ; batarang sound
    call PlaySfx
    mov ax,[wx]
    cmp byte ptr [bat_dir],0
    jne spb_l
    add ax,30
    jmp spb_s
spb_l:
    sub ax,38
spb_s:
    mov [bar_x+si],ax
    mov ax,136                  ; hand height, minus the jump lift
    sub ax,[jofs]
    mov [bar_y+si],ax
    mov al,[bat_dir]
    xor ah,ah
    mov [bar_dir+si],ax
    mov word ptr [bar_t+si],0
    mov word ptr [bar_on+si],1
spb_x:
    pop si
    pop ax
    ret
SpawnBarang endp

UpdateBarang proc near
    push ax
    push si
    xor si,si
ub_next:
    cmp word ptr [bar_on+si],0
    je ub_skip
    mov ax,[bar_x+si]
    cmp word ptr [bar_dir+si],0
    jne ub_l
    add ax,BAR_SPEED
    jmp ub_s
ub_l:
    sub ax,BAR_SPEED
ub_s:
    mov [bar_x+si],ax
    inc word ptr [bar_t+si]
    cmp word ptr [bar_t+si],BAR_LIFE
    jae ub_off
    sub ax,[cam_x]
    cmp ax,320                  ; unsigned compare: also catches negative
    jb ub_skip
ub_off:
    mov word ptr [bar_on+si],0
ub_skip:
    add si,2
    cmp si,MAXBAR*2
    jb ub_next
    pop si
    pop ax
    ret
UpdateBarang endp

DrawBarang proc near
    push si
    xor si,si
dbl_next:
    cmp word ptr [bar_on+si],0
    je dbl_skip
    call DrawOneBarang
dbl_skip:
    add si,2
    cmp si,MAXBAR*2
    jb dbl_next
    pop si
    ret
DrawBarang endp

DrawOneBarang proc near         ; SI = slot number x 2
    pusha
    push es
    mov ax,[bufseg]
    mov es,ax
    mov bx,[bar_x+si]
    sub bx,[cam_x]              ; bx = screen x of the left edge
    mov dx,[bar_y+si]
    mov di,dx
    shl di,6
    shl dx,8
    add di,dx                   ; di = y*320
    mov cx,[bar_t+si]
    mov si,offset bar_img
    cmp byte ptr [player_sel],1 ; Robin throws his own green ball
    jne db_n1
    mov si,offset bar_rimg
db_n1:
    test cx,2                   ; spin: swap the two pictures
    jz db_a
    mov si,offset bar_img2
    cmp byte ptr [player_sel],1
    jne db_a
    mov si,offset bar_rimg2
db_a:
    mov dx,5                    ; rows
db_row:
    push bx
    push di
    mov cx,9
db_col:
    lodsb
    or al,al
    jz db_skip
    cmp bx,320
    jae db_skip
    mov es:[di+bx],al
db_skip:
    inc bx
    loop db_col
    pop di
    pop bx
    add di,320
    dec dx
    jnz db_row
    pop es
    popa
    ret
DrawOneBarang endp

; ---- bomb: throw it in an arc, fuse, explode ----
SpawnBomb proc near
    push ax
    push si
    xor si,si
sbm_find:
    cmp word ptr [bomb_st+si],0 ; look for a free slot
    je sbm_got
    add si,2
    cmp si,BATBOMB*2
    jb sbm_find
    jmp sbm_x                   ; all slots busy
sbm_got:
    mov al,11                   ; bomb throw sound
    call PlaySfx
    mov ax,[wx]
    cmp byte ptr [bat_dir],0
    jne sbm_l
    add ax,30
    mov word ptr [bomb_vx+si],BOMB_VX
    jmp sbm_s
sbm_l:
    sub ax,38
    mov word ptr [bomb_vx+si],-BOMB_VX
sbm_s:
    mov [bomb_x+si],ax
    mov ax,130                  ; hand height, minus the jump lift
    sub ax,[jofs]
    mov [bomb_y+si],ax
    mov word ptr [bomb_vy+si],-5
    mov word ptr [bomb_t+si],0
    mov word ptr [bomb_st+si],1
sbm_x:
    pop si
    pop ax
    ret
SpawnBomb endp

UpdateBombs proc near
    push ax
    push si
    xor si,si
ubm_next:
    mov ax,[bomb_st+si]
    or ax,ax
    jz ubm_skip
    cmp ax,1
    je ubm_fly
    cmp ax,2
    je ubm_fuse
    inc word ptr [bomb_t+si]    ; state 3: explosion
    cmp word ptr [bomb_t+si],BLAST_LEN
    jb ubm_skip
    mov word ptr [bomb_st+si],0
    jmp ubm_skip
ubm_fuse:
    inc word ptr [bomb_t+si]
    cmp word ptr [bomb_t+si],FUSE_LEN
    jb ubm_skip
    mov word ptr [bomb_st+si],3
    mov word ptr [bomb_t+si],0
    mov al,12                   ; the bomb blows up
    call PlaySfx
    jmp ubm_skip
ubm_fly:
    mov ax,[bomb_x+si]
    add ax,[bomb_vx+si]
    mov [bomb_x+si],ax
    inc word ptr [bomb_vy+si]   ; gravity
    mov ax,[bomb_y+si]
    add ax,[bomb_vy+si]
    cmp ax,BOMB_GROUND
    jl ubm_air
    mov ax,BOMB_GROUND          ; landed
    mov word ptr [bomb_st+si],2
    mov word ptr [bomb_t+si],0
ubm_air:
    mov [bomb_y+si],ax
ubm_skip:
    add si,2
    cmp si,MAXBOMB*2
    jb ubm_next
    pop si
    pop ax
    ret
UpdateBombs endp

DrawBombs proc near
    pusha
    xor si,si
dbb_next:
    cmp word ptr [bomb_st+si],0
    je dbb_skip
    call DrawOneBomb
dbb_skip:
    add si,2
    cmp si,MAXBOMB*2
    jb dbb_next
    popa
    ret
DrawBombs endp

DrawOneBomb proc near           ; SI = slot number x 2
    pusha
    push es
    mov bx,[bomb_x+si]
    sub bx,[cam_x]              ; bx = screen x of the left edge
    mov dx,[bomb_y+si]
    cmp word ptr [bomb_st+si],3
    je dob_blast
    mov ax,[bufseg]
    mov es,ax
    mov di,dx
    shl di,6
    shl dx,8
    add di,dx                   ; di = y*320
    mov ax,[bomb_st+si]
    mov cx,[bomb_t+si]
    mov si,offset bomb_img
    cmp ax,2                    ; the spark blinks while the fuse burns
    jne dob_a
    test cx,2
    jz dob_a
    mov si,offset bomb_img2
dob_a:
    mov dx,7                    ; rows
dob_row:
    push bx
    push di
    mov cx,7
dob_col:
    lodsb
    or al,al
    jz dob_skip
    cmp bx,320
    jae dob_skip
    mov es:[di+bx],al
dob_skip:
    inc bx
    loop dob_col
    pop di
    pop bx
    add di,320
    dec dx
    jnz dob_row
    jmp dob_x
dob_blast:                      ; explosion: 4 layers, growing every frame
    add bx,3                    ; bx = centre x
    sub dx,8                    ; dx = centre y
    mov ax,[bomb_t+si]
    shl ax,2
    add ax,6
    mov bp,ax                   ; bp = radius
    mov ax,bp                   ; red outside
    mov di,14
    call BlastShape
    mov ax,bp                   ; orange = 3/4
    mov cx,ax
    shr cx,2
    sub ax,cx
    mov di,10
    call BlastShape
    mov ax,bp                   ; gold = 1/2
    shr ax,1
    mov di,2
    call BlastShape
    mov ax,bp                   ; white core = 1/4
    shr ax,2
    mov di,1
    call BlastShape
dob_x:
    pop es
    popa
    ret
DrawOneBomb endp

; ---- one explosion layer: BX = centre x, DX = centre y, AX = radius, DI = color ----
BlastShape proc near
    pusha
    mov [blt_cx],bx
    mov [blt_cy],dx
    mov [blt_r],ax
    mov [blt_col],di
    mov ax,[blt_cx]             ; wide box
    sub ax,[blt_r]
    mov bx,[blt_r]
    shr bx,1
    neg bx
    add bx,[blt_cy]
    mov cx,[blt_r]
    shl cx,1
    mov dx,[blt_r]
    mov si,[blt_col]
    call ClipRect
    mov ax,[blt_r]              ; tall box
    shr ax,1
    neg ax
    add ax,[blt_cx]
    mov bx,[blt_cy]
    sub bx,[blt_r]
    mov cx,[blt_r]
    mov dx,[blt_r]
    shl dx,1
    mov si,[blt_col]
    call ClipRect
    mov ax,[blt_r]              ; middle box (rounds the corners)
    mov dx,ax
    shr ax,1
    shr dx,2
    add ax,dx                   ; ax = 3/4 of the radius
    mov dx,ax
    mov cx,ax
    shl cx,1
    mov bx,[blt_cy]
    sub bx,dx
    mov ax,[blt_cx]
    sub ax,dx
    shl dx,1
    mov si,[blt_col]
    call ClipRect
    popa
    ret
BlastShape endp

; ---- FillRect that stays inside the screen: AX = x, BX = y, CX = w, DX = h, SI = color ----
ClipRect proc near
    pusha
    cmp ax,0
    jge cr_a
    add cx,ax                   ; cut off the part left of the screen
    xor ax,ax
cr_a:
    cmp bx,0
    jge cr_b
    add dx,bx                   ; cut off the part above the screen
    xor bx,bx
cr_b:
    cmp cx,0
    jle cr_x
    cmp dx,0
    jle cr_x
    mov di,320
    sub di,ax
    jle cr_x
    cmp cx,di
    jle cr_c
    mov cx,di                   ; cut off the part right of the screen
cr_c:
    mov di,200
    sub di,bx
    jle cr_x
    cmp dx,di
    jle cr_d
    mov dx,di                   ; cut off the part below the screen
cr_d:
    call FillRect
cr_x:
    popa
    ret
ClipRect endp

; ---- punch / jump kick state ----
DoAction proc near
    push ax
    push bx
    push dx
    mov byte ptr [moving],0
    cmp byte ptr [act],6
    je ju_go
    cmp byte ptr [act],5
    je cr_go
    cmp byte ptr [act],4
    je bt_go
    cmp byte ptr [act],3
    je dt_go
    cmp byte ptr [act],2
    je dj_go
    cmp word ptr [act_t],0      ; punch: swish + thump on the first frame
    jne pu_n
    mov al,4
    call PlaySfx
pu_n:
    inc word ptr [act_t]        ; punch: stand still, count frames
    cmp word ptr [act_t],PUNCH_LEN
    jb da_ret
    mov byte ptr [act],0
    mov word ptr [act_t],0
    jmp da_ret
bt_go:
    cmp word ptr [act_t],0      ; bomb throw: let go of the bomb right away
    jne bt_n
    call SpawnBomb
bt_n:
    inc word ptr [act_t]
    cmp word ptr [act_t],THROW_LEN
    jb da_ret
    mov byte ptr [act],0
    mov word ptr [act_t],0
    jmp da_ret
dt_go:
    cmp word ptr [act_t],0      ; throw: let go of the batarang right away
    jne dt_n
    call SpawnBarang
dt_n:
    inc word ptr [act_t]
    cmp word ptr [act_t],THROW_LEN
    jb da_ret
    mov byte ptr [act],0
    mov word ptr [act_t],0
    jmp da_ret
dj_go:
    mov ax,[act_t]
    or ax,ax
    jnz dj_s1
    mov al,6                    ; take-off: JUMP
    call PlaySfx
    jmp dj_snd
dj_s1:
    cmp ax,5
    jne dj_snd
    mov al,5                    ; leg out: KICK
    call PlaySfx
dj_snd:
    cmp word ptr [thr_cd],0     ; L in the air = throw a batarang
    je dj_cdok
    dec word ptr [thr_cd]
    jmp dj_nothrow
dj_cdok:
    cmp byte ptr [k_d],0
    je dj_nothrow
    call SpawnBarang
    mov word ptr [thr_cd],AIR_CD
dj_nothrow:
    cmp word ptr [bomb_cd],0    ; K in the air = throw a bomb
    je dj_bok
    dec word ptr [bomb_cd]
    jmp dj_nobomb
dj_bok:
    cmp byte ptr [k_i],0
    je dj_nobomb
    call SpawnBomb
    mov word ptr [bomb_cd],BOMB_CD
dj_nobomb:
    mov ax,[wx]                 ; jump kick: fly forward
    cmp byte ptr [bat_dir],0
    jne dj_left
    add ax,JK_SPEED
    cmp ax,MAX_WX
    jbe dj_set
    mov ax,MAX_WX
    jmp dj_set
dj_left:
    sub ax,JK_SPEED
    cmp ax,MIN_SX
    jge dj_set
    mov ax,MIN_SX
dj_set:
    mov [wx],ax
    mov ax,[act_t]              ; height = 4*H*t*(L-t) / (L*L)
    mov bx,JK_LEN
    sub bx,ax
    mul bx
    mov bx,JK_H4
    mul bx
    mov bx,JK_LEN*JK_LEN
    xor dx,dx
    div bx
    mov [jofs],ax
    inc word ptr [act_t]
    cmp word ptr [act_t],JK_LEN
    jb da_ret
    mov byte ptr [act],0
    mov word ptr [act_t],0
    mov word ptr [jofs],0
    jmp da_ret
cr_go:                          ; X: roll forward (act_t 0..CR_ROLLF-1), then crawl while X is held
    cmp word ptr [act_t],0
    jne cr_nt
    mov al,[k_left]             ; turn to the arrow that is held
    or al,[k_a]
    jz cr_t1
    mov byte ptr [bat_dir],1
    jmp cr_snd
cr_t1:
    mov al,[k_right]
    or al,[k_s]
    jz cr_snd
    mov byte ptr [bat_dir],0
cr_snd:
    mov al,6                    ; whoosh
    call PlaySfx
cr_nt:
    cmp word ptr [act_t],CR_ROLLF
    jae cr_crawl
    mov bx,CR_RSPD              ; rolling: he shoots forward
    call CrawlStep
    inc word ptr [act_t]
    jmp da_ret
cr_crawl:
    cmp byte ptr [k_x],0        ; X let go: stand up
    je cr_end
    mov al,[k_left]
    or al,[k_a]
    jz cr_c1
    mov byte ptr [bat_dir],1    ; crawl left
    mov bx,CR_SPD
    call CrawlStep
    jmp cr_inc
cr_c1:
    mov al,[k_right]
    or al,[k_s]
    jz cr_inc
    mov byte ptr [bat_dir],0    ; crawl right
    mov bx,CR_SPD
    call CrawlStep
cr_inc:
    inc word ptr [act_t]
    cmp word ptr [act_t],CR_ROLLF+96
    jb da_ret
    mov word ptr [act_t],CR_ROLLF   ; (keeps the crawl picture counter small)
    jmp da_ret
cr_end:
    mov byte ptr [act],0
    mov word ptr [act_t],0
    jmp da_ret
ju_go:                          ; SPACE: jump (act_t 0..JU_LEN-1), arrows move, L / K throw in the air
    cmp byte ptr [k_sp],0
    jne ju_k
    mov byte ptr [sp_lock],0    ; SPACE let go: a new press may jump again after landing
ju_k:
    cmp word ptr [act_t],0
    jne ju_nt
    mov al,6                    ; take-off whoosh
    call PlaySfx
ju_nt:
    mov al,[k_left]
    or al,[k_a]
    jz ju_r
    mov byte ptr [bat_dir],1    ; steer left in the air
    mov bx,JU_SPEED
    call CrawlStep
    jmp ju_thr
ju_r:
    mov al,[k_right]
    or al,[k_s]
    jz ju_thr
    mov byte ptr [bat_dir],0    ; steer right in the air
    mov bx,JU_SPEED
    call CrawlStep
ju_thr:
    cmp word ptr [thr_cd],0     ; L in the air = throw a batarang
    je ju_c1
    dec word ptr [thr_cd]
    jmp ju_nobar
ju_c1:
    cmp byte ptr [k_d],0
    je ju_nobar
    call SpawnBarang
    mov word ptr [thr_cd],AIR_CD
ju_nobar:
    cmp word ptr [bomb_cd],0    ; K in the air = throw a bomb
    je ju_c2
    dec word ptr [bomb_cd]
    jmp ju_nobomb
ju_c2:
    cmp byte ptr [k_i],0
    je ju_nobomb
    call SpawnBomb
    mov word ptr [bomb_cd],BOMB_CD
ju_nobomb:
    mov ax,[act_t]              ; height = 4*H*t*(L-t) / (L*L)
    mov bx,JU_LEN
    sub bx,ax
    mul bx
    mov bx,JU_H4
    mul bx
    mov bx,JU_LEN*JU_LEN
    xor dx,dx
    div bx
    mov [jofs],ax
    inc word ptr [act_t]
    cmp word ptr [act_t],JU_LEN
    jb da_ret
    mov byte ptr [act],0
    mov word ptr [act_t],0
    mov word ptr [jofs],0
da_ret:
    pop dx
    pop bx
    pop ax
    ret
DoAction endp

; ---- BX pixels forward in the direction Batman faces (same limits as walking) ----
CrawlStep proc near
    push ax
    mov ax,[wx]
    cmp byte ptr [bat_dir],0
    jne cst_l
    add ax,bx
    cmp ax,MAX_WX
    jbe cst_set
    mov ax,MAX_WX
    jmp cst_set
cst_l:
    sub ax,bx
    cmp ax,MIN_SX
    jge cst_set
    mov ax,MIN_SX
cst_set:
    mov [wx],ax
    pop ax
    ret
CrawlStep endp

; ---- read CRAWL.BIN into its own memory block (crawl_seg stays 0 if anything fails) ----
LoadCrawl proc near
    pusha
    push es
    mov word ptr [crawl_seg],0
    mov bx,CR_PARAS
    mov ah,48h
    int 21h
    jc lc_x                     ; not enough memory: X does nothing
    mov [crawl_seg],ax
    mov dx,offset fnamecr
    mov ax,3D00h
    int 21h
    jc lc_free
    mov bx,ax                   ; file handle
    push ds
    mov ax,[crawl_seg]
    mov ds,ax
    xor dx,dx
    mov cx,CR_BYTES
    mov ah,3Fh
    int 21h
    pop ds
    pushf
    push ax
    mov ah,3Eh                  ; close the file
    int 21h
    pop ax
    popf
    jc lc_free
    cmp ax,CR_BYTES
    je lc_x
lc_free:
    mov ax,[crawl_seg]
    mov es,ax
    mov ah,49h
    int 21h
    mov word ptr [crawl_seg],0
lc_x:
    pop es
    popa
    ret
LoadCrawl endp

; ---- read JUMP.BIN into its own memory block (jump_seg stays 0 if anything fails) ----
LoadJump proc near
    pusha
    push es
    mov word ptr [jump_seg],0
    mov bx,JP_PARAS
    mov ah,48h
    int 21h
    jc lj_x                     ; not enough memory: SPACE does nothing
    mov [jump_seg],ax
    mov dx,offset fnamejp
    mov ax,3D00h
    int 21h
    jc lj_free
    mov bx,ax                   ; file handle
    push ds
    mov ax,[jump_seg]
    mov ds,ax
    xor dx,dx
    mov cx,JP_BYTES
    mov ah,3Fh
    int 21h
    pop ds
    pushf
    push ax
    mov ah,3Eh                  ; close the file
    int 21h
    pop ax
    popf
    jc lj_free
    cmp ax,JP_BYTES
    je lj_x
lj_free:
    mov ax,[jump_seg]
    mov es,ax
    mov ah,49h
    int 21h
    mov word ptr [jump_seg],0
lj_x:
    pop es
    popa
    ret
LoadJump endp

; ---- Batman jumping: AX = his screen x, DL = 1 when he faces left;
;      the picture follows act_t, the lift is [jofs] ----
DrawJump proc near
    pusha
    xor bx,bx
    mov cx,[act_t]
dju_f:
    cmp bx,6
    jae dju_d
    mov si,bx
    cmp cl,[ju_tab+si]
    jb dju_d
    inc bx
    jmp dju_f
dju_d:                          ; bx = picture 0..6
    mov cx,ax
    sub cx,JP_AX                ; left edge of the picture when he faces right
    mov byte ptr [js_flip],0
    or dl,dl
    jz dju_p
    mov byte ptr [js_flip],1    ; facing left: mirrored, first pixel at the right edge
    add cx,JP_AX                ; (the body column lands on his x again)
    add cx,JP_AX
dju_p:
    mov [js_sx],cx
    mov ax,180-JP_H             ; feet on the ground line ...
    sub ax,[jofs]               ; ... minus the height of the jump
    mov [js_y],ax
    mov ax,bx
    call DrawJumpSpr
    popa
    ret
DrawJump endp

; ---- paint picture AX of JUMP.BIN into the back buffer
;      [js_sx] = screen x of the first pixel of each row, [js_y] = top row, [js_flip] ----
DrawJumpSpr proc near
    pusha
    push ds
    push es
    cld
    mov bx,JP_W*JP_H
    mul bx                      ; ax = offset of the picture
    mov si,ax
    mov bx,[js_sx]
    mov dx,[js_y]
    mov di,dx
    shl di,6
    shl dx,8
    add di,dx                   ; di = y*320
    mov bp,1
    cmp byte ptr [js_flip],0
    je djs_go
    mov bp,-1
djs_go:
    mov ax,[bufseg]
    mov es,ax
    mov ds,[jump_seg]           ; from here on DS = the pictures (no variables)
    mov dx,JP_H
djs_row:
    push bx
    push di
    mov cx,JP_W
djs_px:
    lodsb
    or al,al
    jz djs_skip
    cmp bx,320
    jae djs_skip                ; off screen (also catches negative x)
    mov es:[di+bx],al
djs_skip:
    add bx,bp
    loop djs_px
    pop di
    pop bx
    add di,320
    dec dx
    jnz djs_row
    pop es
    pop ds
    popa
    ret
DrawJumpSpr endp

; ---- Batman rolling / crawling: AX = his screen x, DL = 1 when he faces left ----
DrawCrawl proc near
    pusha
    mov bx,[act_t]
    cmp bx,CR_ROLLF
    jae dcr_c
    nop                         ; roll: 1 frame per picture (pictures 0-7)
    jmp dcr_f
dcr_c:
    sub bx,CR_ROLLF             ; crawl: a new picture every CR_ANIM frames
    push ax                     ; (AX = screen x and DL = facing must survive the division)
    push dx
    mov ax,bx
    xor dx,dx
    mov cx,CR_ANIM
    div cx
    mov bx,ax
    pop dx
    pop ax
    and bx,1
    add bx,8                    ; crawl: pictures 8 / 9
dcr_f:
    mov cx,ax
    sub cx,CR_W/2               ; left edge of the picture when he faces right
    mov byte ptr [js_flip],0
    or dl,dl
    jz dcr_p
    mov byte ptr [js_flip],1    ; facing left: mirrored, first pixel at the right edge
    add cx,CR_W-1
dcr_p:
    mov [js_sx],cx
    mov word ptr [js_y],180-CR_H    ; bottom of the picture on the ground line
    mov ax,bx
    call DrawCrawlSpr
    popa
    ret
DrawCrawl endp

; ---- paint picture AX of CRAWL.BIN into the back buffer
;      [js_sx] = screen x of the first pixel of each row, [js_y] = top row, [js_flip] ----
DrawCrawlSpr proc near
    pusha
    push ds
    push es
    cld
    mov bx,CR_W*CR_H
    mul bx                      ; ax = offset of the picture
    mov si,ax
    mov bx,[js_sx]
    mov dx,[js_y]
    mov di,dx
    shl di,6
    shl dx,8
    add di,dx                   ; di = y*320
    mov bp,1
    cmp byte ptr [js_flip],0
    je dcs_go
    mov bp,-1
dcs_go:
    mov ax,[bufseg]
    mov es,ax
    mov ds,[crawl_seg]          ; from here on DS = the pictures (no variables)
    mov dx,CR_H
dcs_row:
    push bx
    push di
    mov cx,CR_W
dcs_px:
    lodsb
    or al,al
    jz dcs_skip
    cmp bx,320
    jae dcs_skip                ; off screen (also catches negative x)
    mov es:[di+bx],al
dcs_skip:
    add bx,bp
    loop dcs_px
    pop di
    pop bx
    add di,320
    dec dx
    jnz dcs_row
    pop es
    pop ds
    popa
    ret
DrawCrawlSpr endp

; ---- which sprite for the current punch / jump kick frame (BX) ----
ActionSprite proc near
    push ax
    mov ax,[act_t]
    cmp byte ptr [act],4
    je as_th
    cmp byte ptr [act],3
    je as_th
    cmp byte ptr [act],2
    je as_jk
    mov bx,SPR_PUNCHW
    cmp ax,4
    jb as_x
    cmp ax,11
    jae as_x
    mov bx,SPR_PUNCH
    jmp as_x
as_th:
    mov bx,SPR_PUNCH            ; throwing pose = arm out, shown at once
    cmp ax,5
    jb as_x
    mov bx,SPR_PUNCHW
    jmp as_x
as_jk:
    mov bx,SPR_JK1              ; crouch, wind-up (frames 0-1)
    cmp ax,2
    jb as_x
    mov bx,SPR_JK2              ; chamber: knee up, leaning back (frames 2-3)
    cmp ax,4
    jb as_x
    mov bx,SPR_JK3              ; the kick, leg fully out (frames 4-8)
    cmp ax,9
    jb as_x
    mov bx,SPR_KICK4            ; leg pulled back (frames 9-10)
    cmp ax,11
    jb as_x
    mov bx,SPR_KICK5            ; landing crouch (frame 11)
as_x:
    pop ax
    ret
ActionSprite endp

; ---- build one frame in the back buffer (bufseg) ----
RenderGame proc near
    pusha
    call BuildStreet
    mov ax,[bufseg]
    mov [drawseg],ax            ; text / rectangles go to the back buffer
    mov ax,[wx]
    sub ax,[cam_x]              ; Batman's screen x
    xor bx,bx                   ; idle
    cmp byte ptr [act],0
    jne rg_act
    cmp byte ptr [moving],0
    je rg_spr
    mov bl,[anim_f]
    inc bx                      ; run sprites start at index 1
    jmp rg_spr
rg_act:
    call ActionSprite           ; bx = punch / jump kick pose
rg_spr:
    mov dl,[bat_dir]
    mov cx,[jofs]
    mov [ofs_y],cx
    cmp byte ptr [fight_on],0
    je rg_draw
    cmp word ptr [hp],0
    jne rg_alive
    call DrawBatKO              ; Batman lost the round
    jmp rg_after
rg_alive:
    test byte ptr [binv],2      ; blink while he is protected after a hit
    jnz rg_after
rg_draw:
    cmp byte ptr [act],6        ; SPACE: jumping picture from JUMP.BIN
    jne rg_atj
    call DrawJump
    jmp rg_after
rg_atj:
    cmp byte ptr [act],5        ; X: rolling / crawling picture from CRAWL.BIN
    jne rg_atl
    call DrawCrawl
    jmp rg_after
rg_atl:
    call DrawAtlasSpr
rg_after:
    mov word ptr [ofs_y],0
    call DrawBarang
    call DrawBombs
    call DrawFight              ; Joker, his health bar, round marks, banners
    call DrawHud
    mov word ptr [drawseg],0A000h
    popa
    ret
RenderGame endp

; ---- copy the visible 320 columns of the street into the back buffer ----
BuildStreet proc near
    pusha
    push ds
    push es
    cld
    mov ax,[bufseg]
    mov es,ax
    mov ax,[cam_x]
    xor dx,dx
    mov cx,320
    div cx                      ; ax = screen number, dx = offset inside it
    shl ax,1
    mov bx,ax
    push word ptr [stseg+bx+2]  ; next screen (only used when dx <> 0)
    mov ax,[stseg+bx]
    mov ds,ax
    mov bp,320
    sub bp,dx                   ; bp = bytes taken from the first screen
    mov si,dx
    xor di,di
    mov ax,200
bs_a:
    mov cx,bp
    rep movsb
    add si,dx
    add di,dx
    dec ax
    jnz bs_a
    pop ax                      ; segment of the next screen
    or dx,dx
    jz bs_done
    mov ds,ax
    xor si,si
    mov di,bp
    mov ax,200
bs_b:
    mov cx,dx
    rep movsb                   ; copy the left part of the next screen
    add si,bp                   ; next source row
    add di,bp                   ; next dest row, past the part already filled
    dec ax
    jnz bs_b
bs_done:
    pop es
    pop ds
    popa
    ret
BuildStreet endp

; ---- atlas sprite into the back buffer ----
;      AX = anchor screen x, BX = sprite number, DL = 1 to mirror
;      (transparent color 0, clipped left/right)
DrawAtlasSpr proc near
    pusha
    push ds
    push es
    cld
    push ax                     ; anchor x
    push dx                     ; flip flag in dl
    mov ax,bx
    mov cx,12                   ; 6 words per sprite
    mul cx
    mov bx,ax                   ; bx = table offset
    mov byte ptr [a2flag],0
    cmp bx,16*12                ; sprites 16 and up live in atlas 2
    jb da_f
    mov byte ptr [a2flag],1
da_f:
    pop dx
    pop ax
    mov cx,[spr_tab+bx+8]       ; anchor inside the sprite
    or dl,dl
    jz da_nf
    mov cx,[spr_tab+bx+4]
    dec cx
    sub cx,[spr_tab+bx+8]       ; w-1-anchor when mirrored
da_nf:
    sub ax,cx                   ; ax = left edge on screen
    mov bp,1
    or dl,dl
    jz da_s
    mov bp,-1                   ; mirrored: write right to left
    add ax,[spr_tab+bx+4]
    dec ax
da_s:                           ; ax = screen x of the first column drawn
    mov dx,[spr_tab+bx+10]      ; screen y
    sub dx,[ofs_y]
    mov di,dx
    shl di,6
    shl dx,8
    add di,dx
    add di,ax                   ; di = y*320 + x
    mov dx,[spr_tab+bx+2]       ; atlas y
    mov si,dx
    shl si,6
    shl dx,8
    add si,dx
    add si,[spr_tab+bx+0]       ; si = atlas y*320 + atlas x
    mov dx,[spr_tab+bx+6]       ; rows
    mov cx,[spr_tab+bx+4]       ; width (< 256)
    mov bx,ax                   ; bx = current screen x
    mov ah,cl                   ; ah = width
    push ax
    mov ax,[bufseg]
    mov es,ax
    mov ax,[atlseg]
    cmp byte ptr [a2flag],0
    je da_sg
    mov ax,[atlseg2]
da_sg:
    mov ds,ax
    pop ax
da_row:
    push di
    push bx
    mov cl,ah
da_px:
    lodsb
    or al,al
    jz da_skip
    cmp bx,320
    jae da_skip                 ; off screen (also catches negative x)
    mov es:[di],al
da_skip:
    add di,bp
    add bx,bp
    dec cl
    jnz da_px
    pop bx
    pop di
    add di,320
    mov cl,ah
    sub si,cx                   ; back to the start of this atlas row
    add si,320                  ; next atlas row
    dec dx
    jnz da_row
    pop es
    pop ds
    popa
    ret
DrawAtlasSpr endp

; ---- HUD: BATMAN flag, orange health bar, 5-digit score ----
DrawHud proc near
    pusha
    mov ax,HUD_X
    mov bx,SPR_HUD
    xor dl,dl
    call DrawAtlasSpr
    mov dx,[hp]                 ; health bar: fills from the bottom
    or dx,dx
    jz dh_noh
    mov bx,TUBE_Y+TUBE_H
    sub bx,dx
    mov ax,TUBE_X
    mov cx,TUBE_W
    mov si,HEALTH_COL
    call FillRect
dh_noh:
    call DrawScore
    popa
    ret
DrawHud endp

; ---- 5-digit score under the BATMAN name ----
DrawScore proc near
    pusha
    mov ax,[score]
    mov bx,10
    mov di,4
scr_l:
    xor dx,dx
    div bx
    add dl,'0'
    mov [scorestr+di],dl
    dec di
    jns scr_l
    mov word ptr [txt_sc],1
    mov word ptr [txt_col],1
    mov word ptr [txt_x],31
    mov word ptr [txt_y],30
    mov si,offset scorestr
    call DrawStr
    popa
    ret
DrawScore endp

; ============================================================
;  VOICE CLIPS  -  Sound Blaster 8-bit DMA (SFX.BIN)
;  clips: 0-2 = ROUND 1..3, 3 = FIGHT!, 4 = PUNCH, 5 = KICK, 6 = JUMP,
;         7 = K.O., 8 = VICTORY music, 9 = YOU LOSE, 10 = BATARANG, 11 = BOMB throw, 12 = EXPLOSION,
;         13 = YOU WIN voice (plays right after the VICTORY music),
;         14 = JOKER PISTOL shot, 15 = JOKER TOMMY GUN bullet, 16 = JOKER SHOTGUN blast
; ============================================================

; ---- AL = byte for the DSP ----
DspWrite proc near
    push dx
    push ax
    mov dx,SB_BASE+0Ch
dw_w:
    in al,dx
    test al,80h
    jnz dw_w
    pop ax
    out dx,al
    pop dx
    ret
DspWrite endp

; ---- find the Sound Blaster, get a DMA buffer, read the clip table (170 bytes) ----
SoundInit proc near
    pusha
    push es
    mov byte ptr [sfx_ok],0
    mov dx,SB_BASE+6            ; reset the DSP
    mov al,1
    out dx,al
    mov cx,60
si_d:
    in al,dx
    loop si_d
    xor al,al
    out dx,al
    mov cx,0FFFFh
si_w:
    mov dx,SB_BASE+0Eh          ; wait for the answer
    in al,dx
    test al,80h
    jnz si_r
    loop si_w
    jmp si_x                    ; no Sound Blaster
si_r:
    mov dx,SB_BASE+0Ah
    in al,dx
    cmp al,0AAh
    jne si_x
    mov bx,SFX_PARAS            ; try the exact size first (saves memory for JUMP.BIN)
    mov ah,48h
    int 21h
    jc si_x
    mov [sfx_alloc],ax
    mov bx,ax
    mov cl,4
    shl bx,cl                   ; offset inside its 64K page
    add bx,SFX_BUF-1
    jnc si_ok                   ; fits in this page
    mov es,ax                   ; crosses a 64K border: give it back, take twice the size
    mov ah,49h
    int 21h
    mov bx,SFX_PARAS*2
    mov ah,48h
    int 21h
    jc si_x
    mov [sfx_alloc],ax
    mov bx,ax
    mov cl,4
    shl bx,cl
    add bx,SFX_BUF-1
    jnc si_ok
    mov cl,12                   ; no: start at the next 64K boundary
    shr ax,cl
    inc ax
    shl ax,cl
si_ok:
    mov [dma_seg],ax
    mov dx,offset fnamesfx      ; clip table = first 170 bytes of SFX.BIN
    mov ax,3D00h
    int 21h
    jc si_free
    mov bx,ax
    mov dx,offset sfx_tab
    mov cx,170
    mov ah,3Fh
    int 21h
    mov ah,3Eh
    int 21h
    mov al,0D1h                 ; speaker on
    call DspWrite
    mov byte ptr [sfx_ok],1
    jmp si_x
si_free:
    mov ax,[sfx_alloc]
    mov es,ax
    mov ah,49h
    int 21h
si_x:
    pop es
    popa
    ret
SoundInit endp

; ---- AL = clip number: load it and start the DMA (does not wait) ----
PlaySfx proc near
    cmp byte ptr [sfx_ok],0
    jne ps_go
    ret
ps_go:
    pusha
    push es
    xor ah,ah
    mov bx,ax
    shl bx,1
    shl bx,1
    add bx,ax
    shl bx,1                    ; BX = clip * 10
    mov al,0D0h                 ; halt the clip that is still playing
    call DspWrite
    mov bp,[sfx_tab+bx+4]       ; BP = length
    mov ax,[sfx_tab+bx+6]
    mov [sfx_tc],al             ; this clip's sample rate
    mov ax,[sfx_tab+bx+8]
    mov [sfx_tk],ax             ; this clip's length in ticks
    push word ptr [sfx_tab+bx+2]
    push word ptr [sfx_tab+bx]
    mov dx,offset fnamesfx
    mov ax,3D00h
    int 21h
    pop dx                      ; offset (low)
    pop cx                      ; offset (high)
    jc ps_x
    mov bx,ax                   ; file handle
    mov ax,4200h                ; seek to the clip
    int 21h
    push ds
    mov ds,[dma_seg]
    xor dx,dx
    mov cx,bp
    mov ah,3Fh
    int 21h
    pop ds
    mov ah,3Eh
    int 21h
    ; ---- program DMA channel 1 ----
    mov ax,[dma_seg]
    mov bx,ax
    mov cl,12
    shr bx,cl                   ; BL = page
    mov cl,4
    shl ax,cl                   ; AX = offset in the page
    mov si,ax
    mov al,5                    ; mask channel 1
    out 0Ah,al
    xor al,al                   ; clear the flip-flop
    out 0Ch,al
    mov al,49h                  ; single transfer, memory -> card, channel 1
    out 0Bh,al
    mov ax,si
    out 02h,al
    mov al,ah
    out 02h,al
    mov al,bl
    out 83h,al
    mov ax,bp
    dec ax                      ; AX = length - 1
    mov si,ax
    out 03h,al
    mov al,ah
    out 03h,al
    mov al,1                    ; unmask channel 1
    out 0Ah,al
    mov dx,SB_BASE+0Eh          ; acknowledge an old interrupt
    in al,dx
    ; ---- tell the DSP ----
    mov al,40h
    call DspWrite
    mov al,[sfx_tc]
    call DspWrite
    mov al,14h                  ; 8-bit single-cycle DMA output
    call DspWrite
    mov ax,si
    call DspWrite
    mov ax,si
    mov al,ah
    call DspWrite
    ; ---- remember when it ends (BIOS tick, 18.2 per second) ----
    mov ax,[sfx_tk]
    mov bx,40h
    mov es,bx
    add ax,es:[6Ch]
    mov [sfx_end],ax
    mov byte ptr [sfx_on],1
ps_x:
    pop es
    popa
    ret
PlaySfx endp

; ---- carry set while a voice clip is still playing ----
SfxBusy proc near
    push ax
    push es
    cmp byte ptr [sfx_on],0
    je sb_no
    mov ax,40h
    mov es,ax
    mov ax,es:[6Ch]
    sub ax,[sfx_end]
    jns sb_fin
    pop es
    pop ax
    stc
    ret
sb_fin:
    mov byte ptr [sfx_on],0
sb_no:
    pop es
    pop ax
    clc
    ret
SfxBusy endp

; ============================================================

;  DUEL vs THE JOKER  -  best of 3 rounds
; ============================================================

; ---- keep Batman inside the arena; returns AX = locked camera x ----
ArenaClamp proc near
    push bx
    mov bx,[fcam]
    mov ax,[wx]
    add bx,ARENA_L
    cmp ax,bx
    jge ac_1
    mov ax,bx
ac_1:
    mov bx,[fcam]
    add bx,ARENA_R
    cmp ax,bx
    jle ac_2
    mov ax,bx
ac_2:
    mov [wx],ax
    mov ax,[fcam]
    pop bx
    ret
ArenaClamp endp

; ---- new round: full health, fighters back to their corners ----
ResetRound proc near
    push ax
    push bx
    push si
    mov word ptr [hp],TUBE_H
    mov bl,[f_round]            ; the Joker is tougher every round (jhp table)
    xor bh,bh
    dec bx
    shl bx,1
    mov ax,[jhp+bx]
    mov [e_hp],ax
    mov [e_maxhp],ax
    cmp byte ptr [f_round],1
    je rr_nowx                  ; round 1: Batman stays where he is
    mov ax,[fcam]
    add ax,FACE_BX              ; rounds 2/3: Batman steps to his mark
    mov [wx],ax
rr_nowx:
    mov ax,[wx]                 ; the Joker starts right in front of Batman,
    add ax,FACE_GAP             ; so they face each other - no run needed
    mov bx,[fcam]
    add bx,ARENA_R
    cmp ax,bx
    jle rr_ej
    mov ax,bx
rr_ej:
    mov [e_x],ax
    mov byte ptr [bat_dir],0
    mov byte ptr [e_dir],1
    mov byte ptr [e_st],0
    mov word ptr [e_tm],0
    mov word ptr [e_wait],40
    mov word ptr [e_walk],0
    mov word ptr [binv],0
    mov byte ptr [kick_hit],0
    call ClearBullets
    call PenReset               ; Penguin: chopper away, fires out
    mov byte ptr [e_hits],0
    mov word ptr [e_hf],0
    mov word ptr [e_dcd],0
    mov word ptr [e_burst],0
    mov word ptr [e_fl],0
    call PickWeapon             ; which weapon he starts the round with
    mov word ptr [bk_t],0
    mov byte ptr [act],0
    mov word ptr [act_t],0
    mov word ptr [jofs],0
    mov byte ptr [moving],0
    mov byte ptr [fphase],0
    mov byte ptr [sfx_pend],1   ; play the ROUND n voice when the intro starts
    mov ax,ROUND_LEN            ; no sound card: fixed banner times
    mov bx,FIGHT_LEN
    cmp byte ptr [sfx_ok],0
    je rr_tm
    mov ax,SND_GAP              ; sound: the voice sets the time, then a short pause
    mov bx,SND_GAP
rr_tm:
    mov [fight_len],bx
    add ax,bx
    mov [f_timer],ax
    xor si,si
rr_b:
    mov word ptr [bar_on+si],0
    add si,2
    cmp si,MAXBAR*2
    jb rr_b
    xor si,si
rr_m:
    mov word ptr [bomb_st+si],0
    add si,2
    cmp si,MAXBOMB*2
    jb rr_m
    pop si
    pop bx
    pop ax
    ret
ResetRound endp

; ---- read STAGE2.BIN into street screen 2 (if the file is missing the old street stays) ----
LoadStage2 proc near
    push ax
    push bx
    push cx
    push dx
    mov dx,offset fnamest2
    mov ax,3D00h
    int 21h
    jc ls2_x
    mov bx,ax                   ; file handle
    push ds
    mov ax,[stseg+4]            ; street screen 2 (the Joker street is not needed any more)
    mov ds,ax
    xor dx,dx
    mov cx,64000
    mov ah,3Fh
    int 21h
    pop ds
    mov ah,3Eh                  ; close
    int 21h
ls2_x:
    pop dx
    pop cx
    pop bx
    pop ax
    ret
LoadStage2 endp

; ---- read ENEMY2.BIN: 33 palette bytes, then the pictures into street screen 3 ----
LoadCat proc near
    push ax
    push bx
    push cx
    push dx
    mov byte ptr [cat_on],0
    mov byte ptr [cat_whip],0
    mov dx,[cat_fname]          ; ENEMY2.BIN or ENEMY3.BIN
    mov ax,3D00h
    int 21h
    jc lcat_x
    mov bx,ax                   ; file handle
    mov dx,offset cat_pal
    mov cx,33
    mov ah,3Fh
    int 21h
    push ds
    mov ax,[stseg+6]            ; street screen 3
    mov ds,ax
    xor dx,dx
    mov cx,CAT_BYTES
    mov ah,3Fh
    int 21h
    pop ds
    push ds
    mov ax,[stseg+8]            ; street screen 4: her whip pictures follow in the same file
    mov ds,ax
    xor dx,dx
    mov cx,EXTRA_BYTES
    mov ah,3Fh
    int 21h
    pop ds
    cmp ax,EXTRA_BYTES          ; an old ENEMY2.BIN (without the whip and claw pictures): she uses her normal attack picture
    jne lcat_nw
    mov byte ptr [cat_whip],1
lcat_nw:
    mov ah,3Eh                  ; close
    int 21h
    mov byte ptr [cat_on],1
    call UseCatPal
lcat_x:
    pop dx
    pop cx
    pop bx
    pop ax
    ret
LoadCat endp

; ---- her 11 colors into palette slots 48..58 (working palette + the screen now) ----
UseCatPal proc near
    push ax
    push cx
    push dx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset cat_pal
    mov di,offset palbuf+144
    mov cx,33
    rep movsb
    mov si,offset cat_pal
    mov dx,3C8h
    mov al,48
    out dx,al
    inc dx
    mov cx,33
    rep outsb
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop ax
    ret
UseCatPal endp

; ---- which of her pictures to show: cat_pose from the enemy state ----
CatPose proc near
    push ax
    xor ax,ax                   ; 0 = stand
    cmp byte ptr [e_st],0
    jne cp_1
    test word ptr [e_walk],8    ; walking: second picture every few frames
    jz cp_x
    mov ax,1
    jmp cp_x
cp_1:
    cmp byte ptr [e_st],1
    jne cp_2
    mov ax,2                    ; wind-up
    cmp byte ptr [cat_whip],0
    je cp_x
    cmp byte ptr [e_weap],3
    jne cp_c1
    mov ax,8                    ; whip lash coming: she cocks her arm, whip curled at her belt
    jmp cp_x
cp_c1:
    cmp byte ptr [e_weap],1
    jne cp_x
    mov ax,11                   ; claws: arm drawn back, claws out
    jmp cp_x
cp_2:
    cmp byte ptr [e_st],2
    jne cp_3
    mov ax,3                    ; attack
    cmp byte ptr [cat_whip],0
    je cp_x
    cmp byte ptr [e_weap],3
    jne cp_c2
    mov ax,9                    ; whip swinging out ...
    cmp word ptr [e_tm],WHIP_HITF
    jb cp_x
    mov ax,10                   ; ... and fully out: this is the frame it hits
    jmp cp_x
cp_c2:
    cmp byte ptr [e_weap],1
    jne cp_x
    mov ax,12                   ; claws: the slash
    cmp word ptr [e_tm],CLAW_FOLLOW
    jb cp_x
    mov ax,13                   ; ... then she lunges through
    jmp cp_x
cp_3:
    cmp byte ptr [e_st],3
    jne cp_5
    mov ax,4                    ; hurt
    jmp cp_x
cp_5:
    cmp byte ptr [e_st],5
    jne cp_6
    mov ax,5                    ; dash back
    jmp cp_x
cp_6:
    cmp byte ptr [e_st],8
    je cp_6b
    cmp byte ptr [e_st],6
    jne cp_x
cp_6b:
    mov ax,6                    ; jump (also the umbrella ride when PENFLY.BIN is missing)
cp_x:
    mov [cat_pose],ax
    pop ax
    ret
CatPose endp

; ---- paint picture [cat_pose] of ENEMY2.BIN into the back buffer
;      [js_sx] = screen x of the first pixel of each row, [js_y] = top row,
;      [js_flip] = 1 to run right to left, [js_flash] = silhouette color (0 = real colors) ----
DrawCatSpr proc near
    cmp word ptr [cat_pose],8
    jb dcat_std
    jmp DrawWhipSpr             ; pictures 8..10 are the wide whip pictures
dcat_std:
    pusha
    push ds
    push es
    cld
    mov ax,[cat_pose]
    mov bx,CAT_W*CAT_H
    mul bx                      ; ax = offset of the picture
    mov si,ax
    mov bx,[js_sx]
    mov dx,[js_y]
    mov di,dx
    shl di,6
    shl dx,8
    add di,dx                   ; di = y*320
    mov bp,1
    cmp byte ptr [js_flip],0
    je dcat_go
    mov bp,-1
dcat_go:
    mov ax,[bufseg]
    mov es,ax
    mov ah,[js_flash]           ; ah = silhouette color
    mov ds,[stseg+6]            ; from here on DS = the pictures (no variables)
    mov dx,CAT_H
dcat_row:
    push bx
    push di
    mov cx,CAT_W
dcat_px:
    lodsb
    or al,al
    jz dcat_skip
    cmp bx,320
    jae dcat_skip                ; off screen (also catches negative x)
    or ah,ah
    jz dcat_put
    mov al,ah
dcat_put:
    mov es:[di+bx],al
dcat_skip:
    add bx,bp
    loop dcat_px
    pop di
    pop bx
    add di,320
    dec dx
    jnz dcat_row
    pop es
    pop ds
    popa
    ret
DrawCatSpr endp

; ---- same as DrawCatSpr for her whip pictures: 144 wide, from street screen 4 ----
;      [cat_pose] = 8, 9 or 10;  [js_sx], [js_y], [js_flip], [js_flash] as above ----
DrawWhipSpr proc near
    pusha
    push ds
    push es
    cld
    mov ax,[cat_pose]
    sub ax,8
    mov bx,WHIP_W*CAT_H
    mul bx                      ; ax = offset of the picture
    mov si,ax
    mov bx,[js_sx]
    mov dx,[js_y]
    mov di,dx
    shl di,6
    shl dx,8
    add di,dx                   ; di = y*320
    mov bp,1
    cmp byte ptr [js_flip],0
    je dwh_go
    mov bp,-1
dwh_go:
    mov ax,[bufseg]
    mov es,ax
    mov ah,[js_flash]           ; ah = silhouette color
    mov ds,[stseg+8]            ; from here on DS = the whip pictures (no variables)
    mov dx,CAT_H
dwh_row:
    push bx
    push di
    mov cx,WHIP_W
dwh_px:
    lodsb
    or al,al
    jz dwh_skip
    cmp bx,320
    jae dwh_skip                ; off screen (also catches negative x)
    or ah,ah
    jz dwh_put
    mov al,ah
dwh_put:
    mov es:[di+bx],al
dwh_skip:
    add bx,bp
    loop dwh_px
    pop di
    pop bx
    add di,320
    dec dx
    jnz dwh_row
    pop es
    pop ds
    popa
    ret
DrawWhipSpr endp

; ---- her whip lands (strike frame WHIP_HITF): it hurts Batman when he is within reach, in front of her,
;      and not high in the air (the bomb she used to throw is gone) ----
CatWhipHit proc near
    push ax
    mov ax,[wx]
    sub ax,[e_x]                ; > 0: Batman is on her right
    cmp byte ptr [e_dir],0
    jne cwh_l
    or ax,ax                    ; she faces right: he must be on her right
    js cwh_x
    jmp cwh_d
cwh_l:
    or ax,ax                    ; she faces left: he must be on her left
    jns cwh_x
    neg ax
cwh_d:
    cmp ax,WHIP_REACH
    jg cwh_x
    cmp word ptr [binv],0
    jne cwh_x                   ; still protected after the last hit
    cmp word ptr [jofs],WHIP_JUMP
    jge cwh_x                   ; jumping: the whip passes under him
    mov ax,4                    ; damage = bdmg[3] (the old bomb slot), HARD adds 2
    call BatShot
cwh_x:
    pop ax
    ret
CatWhipHit endp

; ---- her claw slash lands (strike frame CLAW_HITF): same rules as the whip, but only at close range ----
CatClawHit proc near
    push ax
    mov ax,[wx]
    sub ax,[e_x]                ; > 0: Batman is on her right
    cmp byte ptr [e_dir],0
    jne ccl_l
    or ax,ax
    js ccl_x
    jmp ccl_d
ccl_l:
    or ax,ax
    jns ccl_x
    neg ax
ccl_d:
    cmp ax,CLAW_REACH
    jg ccl_x
    cmp word ptr [binv],0
    jne ccl_x
    cmp word ptr [jofs],WHIP_JUMP
    jge ccl_x                   ; jumping over her: the slash misses
    mov ax,4                    ; damage = bdmg[3], HARD adds 2
    call BatShot
ccl_x:
    pop ax
    ret
CatClawHit endp

; ---- Batman beat the Joker: start the duel against enemy 2 on the new background ----
StartStage2 proc near
    push ax
    call LoadStage2             ; new background
    cmp byte ptr [enemy_sel],2
    jne sst2_nb
    call LoadPenBg              ; the Penguin fights in front of his own background
sst2_nb:
    mov word ptr [cat_fname],offset fnamecat
    cmp byte ptr [enemy_sel],2  ; the Penguin: ENEMY3.BIN instead of ENEMY2.BIN
    jne sst2_a
    mov word ptr [cat_fname],offset fnamepeng
sst2_a:
    call LoadCat                ; his / her pictures + colors (if the file is missing the old enemy stays)
    mov byte ptr [pen_on],0
    mov byte ptr [pen_fly],0
    cmp byte ptr [enemy_sel],2
    jne sst2_np
    mov byte ptr [pen_on],1     ; the Penguin: umbrella ride + chopper
    call LoadPenFly
sst2_np:
    mov byte ptr [enemy_no],2
    mov word ptr [e_name],offset lCat
    cmp byte ptr [enemy_sel],2
    jne sst2_b
    mov word ptr [e_name],offset lPeng
sst2_b:
    mov word ptr [fcam],STAGE2_CAM
    mov word ptr [cam_x],STAGE2_CAM
    mov ax,STAGE2_CAM
    add ax,FACE_BX
    mov [wx],ax                 ; Batman steps to his mark on the new screen
    mov byte ptr [f_round],1    ; round and win counters start again
    mov byte ptr [bwins],0
    mov byte ptr [ewins],0
    mov byte ptr [f_result],0
    mov byte ptr [win_seq],0
    call ResetRound             ; full health, ROUND 1 banner, fighters face to face
    pop ax
    ret
StartStage2 endp

; ============================================================
;  THE PENGUIN'S UMBRELLA RIDE + THE CHOPPER (from the gameplay video)
; ============================================================

; ---- the Penguin's own background: PENBG.BIN = color count, 48 colors (6 bit), 64000 pixels (palette 64..) ----
LoadPenBg proc near
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov dx,offset fnamepbg
    mov ax,3D00h
    int 21h
    jc lpb_x                    ; no file: the normal stage 2 background stays
    mov bx,ax
    mov dx,offset pbg_pal
    mov cx,145
    mov ah,3Fh
    int 21h
    cmp ax,145
    jne lpb_bad
    push ds
    mov ax,[stseg+4]            ; street screen 2
    mov ds,ax
    xor dx,dx
    mov cx,64000
    mov ah,3Fh
    int 21h
    pop ds
    cmp ax,64000
    jne lpb_bad
    xor ch,ch
    mov cl,[pbg_pal]            ; colors -> palette slots 64.. (working palette + the screen now)
    mov ax,cx
    shl cx,1
    add cx,ax                   ; bytes = colors * 3
    push ds
    pop es
    cld
    mov si,offset pbg_pal+1
    mov di,offset palbuf+192
    push cx
    rep movsb
    pop cx
    mov si,offset pbg_pal+1
    mov dx,3C8h
    mov al,64
    out dx,al
    inc dx
    rep outsb
lpb_bad:
    mov ah,3Eh
    int 21h
lpb_x:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
LoadPenBg endp

; ---- read PENFLY.BIN: 15 palette bytes, 5 flying pictures (end of street screen 3), chopper picture (end of screen 4) ----
LoadPenFly proc near
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov byte ptr [pen_fly],0
    mov dx,offset fnamepfly
    mov ax,3D00h
    int 21h
    jc lpf_x
    mov bx,ax                   ; file handle
    mov dx,offset pen_pal
    mov cx,15
    mov ah,3Fh
    int 21h
    push ds
    mov ax,[stseg+6]
    mov ds,ax
    mov dx,CAT_BYTES
    mov cx,PF_BYTES
    mov ah,3Fh
    int 21h
    pop ds
    cmp ax,PF_BYTES
    jne lpf_bad
    push ds
    mov ax,[stseg+8]
    mov ds,ax
    mov dx,EXTRA_BYTES
    mov cx,CH_BYTES
    mov ah,3Fh
    int 21h
    pop ds
    cmp ax,CH_BYTES
    jne lpf_bad
    mov byte ptr [pen_fly],1
    push ds
    pop es
    cld
    mov si,offset pen_pal       ; chopper colors -> palette slots 59..63 (working palette + the screen now)
    mov di,offset palbuf+177
    mov cx,15
    rep movsb
    mov si,offset pen_pal
    mov dx,3C8h
    mov al,59
    out dx,al
    inc dx
    mov cx,15
    rep outsb
lpf_bad:
    mov ah,3Eh                  ; close
    int 21h
lpf_x:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
LoadPenFly endp

; ---- new round: chopper away, no fires, first ride a little later ----
PenReset proc near
    push si
    mov word ptr [p_cd],45
    mov byte ptr [ch_st],0
    mov word ptr [ch_t],20
    mov word ptr [ch_fl],0
    xor si,si
prs_l:
    mov word ptr [fl_on+si],0
    add si,2
    cmp si,MAXFL*2
    jb prs_l
    pop si
    ret
PenReset endp

; ---- he grabs the umbrella and lifts off ----
PenStartRide proc near
    push ax
    mov byte ptr [e_st],8
    mov word ptr [e_tm],0
    mov word ptr [e_jy],0
    mov word ptr [e_jvx],4      ; sweeps first in the direction of Batman
    cmp byte ptr [e_dir],0
    je psr_a
    mov word ptr [e_jvx],-4
psr_a:
    mov al,10                   ; whoosh
    call PlaySfx
    pop ax
    ret
PenStartRide endp

; ---- the dive ends: it hurts Batman when he is under him and not jumping; then the Penguin staggers (open for a blow) ----
PenLand proc near
    push ax
    mov ax,[wx]
    sub ax,[e_x]
    jns pnl_p
    neg ax
pnl_p:
    cmp ax,RIDE_LANDR
    jg pnl_n
    cmp word ptr [binv],0
    jne pnl_n
    cmp word ptr [jofs],WHIP_JUMP
    jge pnl_n
    mov ax,4                    ; same damage as the lunge
    call BatShot
pnl_n:
    mov al,12                   ; thud
    call PlaySfx
    mov byte ptr [e_st],3
    mov word ptr [e_tm],0
    mov byte ptr [e_hits],0
    mov word ptr [p_cd],RIDE_CD
    pop ax
    ret
PenLand endp

; ---- once per fight frame: the chopper flies over, fires, the fires fall and burn ----
PenTick proc near
    pusha
    cmp byte ptr [pen_on],0
    je ptk_x
    cmp word ptr [p_cd],0
    je ptk_a
    dec word ptr [p_cd]
ptk_a:
    inc word ptr [ch_n]
    cmp word ptr [ch_fl],0
    je ptk_b
    dec word ptr [ch_fl]
ptk_b:
    cmp byte ptr [ch_st],0
    jne ptk_pass
    cmp word ptr [ch_t],0
    je ptk_start
    dec word ptr [ch_t]
    jmp ptk_fl
ptk_start:                      ; a new pass from a random side
    mov byte ptr [ch_st],1
    call Rand
    mov byte ptr [ch_dir],0
    mov word ptr [ch_x],-60
    test ax,0100h
    jz ptk_s2
    mov byte ptr [ch_dir],1
    mov word ptr [ch_x],380
ptk_s2:
    mov word ptr [ch_fire],12
    jmp ptk_fl
ptk_pass:                       ; patrols over the arena for the whole fight: turns round near the edges, never leaves
    mov ax,[ch_x]
    cmp byte ptr [ch_dir],0
    jne ptk_l
    add ax,CH_SPD
    mov [ch_x],ax
    cmp ax,CH_RIGHT
    jl ptk_f
    mov byte ptr [ch_dir],1
    jmp ptk_f
ptk_l:
    sub ax,CH_SPD
    mov [ch_x],ax
    cmp ax,CH_LEFT
    jg ptk_f
    mov byte ptr [ch_dir],0
ptk_f:
    cmp byte ptr [p2_on],0      ; 2 players: the chopper fires only when player 2 presses ;
    jne ptk_fl
    dec word ptr [ch_fire]
    jnz ptk_fl
    mov word ptr [ch_fire],CH_RATE
    call ChopperFire
ptk_fl:                         ; the missiles
    xor si,si
ptk_fn:
    mov ax,[fl_on+si]
    or ax,ax
    jz ptk_fs
    cmp ax,1
    je ptk_fly
    inc word ptr [fl_t+si]      ; exploding
    cmp word ptr [fl_t+si],EXPL_LEN
    jb ptk_fs
    mov word ptr [fl_on+si],0
    jmp ptk_fs
ptk_fly:
    mov ax,[fl_vx+si]
    add [fl_x+si],ax
    mov ax,[fl_vy+si]
    add [fl_y+si],ax
    cmp word ptr [fl_y+si],MIS_Y
    jl ptk_fs
    mov word ptr [fl_y+si],MIS_Y ; reached the floor: boom
    mov word ptr [fl_on+si],2
    mov word ptr [fl_t+si],0
    mov al,12
    call PlaySfx
    cmp word ptr [hp],0
    je ptk_fs
    cmp word ptr [binv],0
    jne ptk_fs
    cmp word ptr [jofs],JB_JUMP
    jge ptk_fs                  ; jumping: over the blast
    mov ax,[fl_x+si]
    sub ax,[wx]
    jns ptk_hp
    neg ax
ptk_hp:
    mov bx,MIS_REACH
    cmp word ptr [fl_ty+si],3
    jne ptk_hr
    add bx,10                   ; the heavy missile has a bigger blast
ptk_hr:
    cmp ax,bx
    jg ptk_fs
    mov ax,2                    ; damage of the tommy gun slot
    cmp word ptr [fl_ty+si],3
    jne ptk_hd
    mov ax,4                    ; heavy missile: as hard as the lunge
ptk_hd:
    call BatShot
ptk_fs:
    add si,2
    cmp si,MAXFL*2
    jb ptk_fn
ptk_x:
    popa
    ret
PenTick endp

; ---- launch one missile: ax = start world x, cx = start y, dx = target world x, bx = frames to get there, di = kind ----
SpawnMissile proc near
    push ax
    push bx
    push cx
    push dx
    push si
    push bp
    mov bp,ax
    xor si,si
smi_f:
    cmp word ptr [fl_on+si],0
    je smi_got
    add si,2
    cmp si,MAXFL*2
    jb smi_f
    jmp smi_x                   ; no free slot
smi_got:
    mov [fl_x+si],bp
    mov [fl_y+si],cx
    mov [fl_ty+si],di
    push bx
    push cx
    mov ax,dx
    sub ax,bp                   ; sideways distance
    cwd
    idiv bx
    mov [fl_vx+si],ax
    pop cx
    pop bx
    mov ax,MIS_Y
    sub ax,cx                   ; fall distance
    cwd
    idiv bx
    cmp ax,3
    jge smi_v
    mov ax,3
smi_v:
    mov [fl_vy+si],ax
    mov word ptr [fl_t+si],0
    mov word ptr [fl_on+si],1
smi_x:
    pop bp
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
SpawnMissile endp

; ---- a pod fires: muzzle flash + a salvo of missiles of a random kind ----
;      0 aimed at Batman, 1 straight down, 2 spread of three, 3 slow heavy missile with a big blast
ChopperFire proc near
    pusha
    mov ax,[ch_x]
    cmp ax,8
    jl cfr_x
    cmp ax,312
    jg cfr_x
    xor byte ptr [ch_tg],1      ; pods fire in turn: left pod (12,34), right pod (100,48) of the picture
    mov bx,12
    mov cx,CH_Y+34
    cmp byte ptr [ch_tg],0
    je cfr_p
    mov bx,100
    mov cx,CH_Y+48
cfr_p:
    cmp byte ptr [ch_dir],0     ; the picture is mirrored when it flies left
    je cfr_nm
    mov ax,111
    sub ax,bx
    mov bx,ax
cfr_nm:
    mov ax,[ch_x]
    sub ax,56
    add ax,bx
    mov [ch_fx],ax              ; flash
    mov [ch_fy],cx
    mov word ptr [ch_fl],FLASH_LEN
    add ax,[cam_x]
    mov [ch_wx],ax              ; world x of the pod
    call Rand
    shr ax,8
    and ax,3
    cmp ax,1
    je cfr_k1
    cmp ax,2
    je cfr_k2
    cmp ax,3
    je cfr_k3
    call Rand                   ; kind 0: aimed at Batman, a little off
    shr ax,8
    and ax,15
    add ax,[wx]
    sub ax,8
    mov dx,ax
    mov ax,[ch_wx]
    mov bx,14
    xor di,di
    call SpawnMissile
    jmp cfr_snd
cfr_k1:                         ; kind 1: straight down, very fast
    mov ax,[ch_wx]
    mov dx,ax
    mov bx,9
    mov di,1
    call SpawnMissile
    jmp cfr_snd
cfr_k2:                         ; kind 2: three missiles fanned out around Batman
    mov di,2
    mov bx,16
    mov ax,[ch_wx]
    mov dx,[wx]
    sub dx,46
    call SpawnMissile
    mov ax,[ch_wx]
    mov dx,[wx]
    call SpawnMissile
    mov ax,[ch_wx]
    mov dx,[wx]
    add dx,46
    call SpawnMissile
    jmp cfr_snd
cfr_k3:                         ; kind 3: slow heavy missile straight at Batman
    mov ax,[ch_wx]
    mov dx,[wx]
    mov bx,26
    mov di,3
    call SpawnMissile
cfr_snd:
    mov al,10                   ; launch whoosh
    call PlaySfx
cfr_x:
    popa
    ret
ChopperFire endp

; ---- generic picture from another segment: ss_seg:ss_off, ss_w x ss_h, 0 = transparent,
;      [js_sx] = screen x of the first pixel of each row, [js_y] = top row (0..199-h), [js_flip] = 1: right to left ----
DrawSegSpr proc near
    pusha
    push ds
    push es
    cld
    mov si,[ss_off]
    mov bx,[js_sx]
    mov dx,[js_y]
    mov di,dx
    shl di,6
    shl dx,8
    add di,dx                   ; di = y*320
    mov bp,1
    cmp byte ptr [js_flip],0
    je dss_go
    mov bp,-1
dss_go:
    mov ax,[bufseg]
    mov es,ax
    mov dx,[ss_h]
    mov ax,[ss_w]
    mov ah,al                   ; AH = picture width (AL is the pixel)
    mov ds,[ss_seg]             ; from here on DS = the picture
dss_row:
    push bx
    push di
    mov cl,ah
    xor ch,ch
dss_px:
    lodsb
    or al,al
    jz dss_skip
    cmp bx,320
    jae dss_skip                ; off screen (also catches negative x)
    mov es:[di+bx],al
dss_skip:
    add bx,bp
    loop dss_px
    pop di
    pop bx
    add di,320
    dec dx
    jnz dss_row
    pop es
    pop ds
    popa
    ret
DrawSegSpr endp

; ---- the Penguin on his umbrella: flying picture + shaft + spinning canopy ----
DrawPenFly proc near
    pusha
    mov ax,[stseg+6]
    mov [ss_seg],ax
    mov word ptr [ss_w],PF_W
    mov word ptr [ss_h],PF_H
    mov ax,[e_tm]               ; picture changes every 4 frames (he sways and turns)
    shr ax,2
    xor dx,dx
    mov bx,PF_N
    div bx
    mov [pf_f],dx
    mov ax,dx
    mov bx,PF_W*PF_H
    mul bx
    add ax,CAT_BYTES
    mov [ss_off],ax
    mov ax,[e_x]
    sub ax,[cam_x]
    sub ax,PF_W/2
    mov [js_sx],ax
    mov dx,180-PF_H
    sub dx,[e_jy]
    mov [js_y],dx
    mov byte ptr [js_flip],0
    call DrawSegSpr
    mov bx,[pf_f]               ; grip of this picture
    shl bx,1
    xor ax,ax
    mov al,[pen_grip+bx]
    add ax,[js_sx]              ; ax = grip x on screen
    xor cx,cx
    mov cl,[pen_grip+bx+1]
    add cx,[js_y]               ; cx = grip y on screen
    mov bx,cx
    sub bx,7                    ; shaft: 2 x 7 pixels above his hand
    mov dx,7
    push ax
    push cx
    mov cx,2
    mov si,52
    call ClipRect
    pop cx
    pop ax
    sub ax,14                   ; canopy 29 x 11 centred 9 pixels above the hand
    mov [js_sx],ax
    sub cx,14
    jns dpf_y
    xor cx,cx
dpf_y:
    mov [js_y],cx
    mov word ptr [js_w],29
    mov word ptr [js_h],11
    mov byte ptr [js_flip],0
    mov byte ptr [js_flash],0
    mov ax,[e_tm]               ; spins: another phase every frame
    and ax,3
    mov bx,29*11
    mul bx
    mov si,offset pen_can
    add si,ax
    call DrawJSpr
    popa
    ret
DrawPenFly endp

; ---- the chopper: rotor ellipse, body with two pods, muzzle flash ----
DrawChopper proc near
    pusha
    cmp byte ptr [pen_on],0
    je dch_x
    cmp byte ptr [ch_st],0
    je dch_x
    cmp byte ptr [e_st],4       ; the Penguin is down: the chopper is gone
    je dch_x
    mov ax,[ch_n]               ; bobs a little
    shr ax,3
    and ax,3
    add ax,CH_Y
    mov [pf_f],ax               ; pf_f = chopper top row (the flying picture is not being drawn now)
    xor si,si                   ; --- rotor ellipse (64 x 11) over the hub: rows 0..11 above and below the centre
    mov di,61
    test word ptr [ch_n],2
    jz dch_rl
    mov di,60
dch_rl:
    xor bx,bx
    mov bl,[pen_rot+si]
    xor cx,cx
    mov cl,[pen_rot+si+1]
    mov dx,bx
    sub dx,cx
    inc dx                      ; run width
    push si
    mov ax,[ch_x]
    sub ax,bx                   ; left run
    mov bx,[pf_f]
    add bx,6
    sub bx,si                   ; row above the centre
    push cx
    mov cx,dx
    push dx
    mov dx,1
    push di
    mov si,di
    call ClipRect
    pop di
    pop dx
    pop cx
    pop si
    ; (the other three runs)
    push si
    push dx
    mov ax,[ch_x]
    add ax,cx                   ; right run
    mov bx,[pf_f]
    add bx,6
    sub bx,si
    mov cx,dx
    mov dx,1
    mov si,di
    call ClipRect
    pop dx
    pop si
    push si
    push dx
    xor bx,bx
    mov bl,[pen_rot+si]
    mov ax,[ch_x]
    sub ax,bx                   ; left run, row below
    mov bx,[pf_f]
    add bx,6
    add bx,si
    mov cx,dx
    mov dx,1
    mov si,di
    call ClipRect
    pop dx
    pop si
    push si
    push dx
    xor cx,cx
    mov cl,[pen_rot+si+1]
    mov ax,[ch_x]
    add ax,cx                   ; right run, row below
    mov bx,[pf_f]
    add bx,6
    add bx,si
    mov cx,dx
    mov dx,1
    mov si,di
    call ClipRect
    pop dx
    pop si
    inc si
    cmp si,12
    jb dch_rl
    cmp byte ptr [pen_fly],0
    je dch_fl                   ; no PENFLY.BIN: rotor only
    mov ax,[stseg+8]
    mov [ss_seg],ax
    mov word ptr [ss_off],EXTRA_BYTES
    mov word ptr [ss_w],CH_W
    mov word ptr [ss_h],CH_H
    mov ax,[pf_f]
    mov [js_y],ax
    mov ax,[ch_x]
    sub ax,CH_W/2
    mov byte ptr [js_flip],0
    cmp byte ptr [ch_dir],0
    je dch_nf
    add ax,CH_W-1               ; flies left: mirrored
    mov byte ptr [js_flip],1
dch_nf:
    mov [js_sx],ax
    call DrawSegSpr
dch_fl:
    cmp word ptr [ch_fl],0      ; muzzle flash at the pod that just fired
    je dch_x
    mov ax,[ch_fx]
    sub ax,6
    mov [js_sx],ax
    mov ax,[ch_fy]
    sub ax,6
    mov [js_y],ax
    mov word ptr [js_w],13
    mov word ptr [js_h],13
    mov byte ptr [js_flip],0
    mov byte ptr [js_flash],0
    mov si,offset pen_star
    call DrawJSpr
dch_x:
    popa
    ret
DrawChopper endp

; ---- one dome of fire on the floor: ax = radius, si = color, [ex_cx] = middle column (screen); three bands, wide at the bottom ----
DrawDome proc near
    pusha
    cmp ax,1
    jl dd_x
    mov bp,ax                   ; bp = radius
    mov di,ax
    shr di,1
    inc di                      ; di = band height
    mov bx,178
    sub bx,di                   ; band 1 (bottom): full width
    mov ax,[ex_cx]
    sub ax,bp
    mov cx,bp
    shl cx,1
    mov dx,di
    call ClipRect
    mov bx,178
    sub bx,di
    sub bx,di                   ; band 2: 80% wide
    mov cx,bp
    shl cx,1
    mov ax,cx
    shl ax,2
    xor dx,dx
    mov cx,5
    div cx                      ; ax = 0.8 * width
    mov cx,ax
    shr ax,1
    mov dx,[ex_cx]
    sub dx,ax
    mov ax,dx
    mov dx,di
    call ClipRect
    mov bx,178
    sub bx,di
    sub bx,di
    sub bx,di                   ; band 3 (top): half wide
    mov ax,[ex_cx]
    mov cx,bp
    shr cx,1
    sub ax,cx
    mov cx,bp
    mov dx,di
    call ClipRect
dd_x:
    popa
    ret
DrawDome endp

; ---- the missiles: head + exhaust trail along the flight path, and the explosions on the floor ----
DrawFlames proc near
    pusha
    cmp byte ptr [pen_on],0
    je dfl_x
    xor di,di
dfl_n:
    mov ax,[fl_on+di]
    or ax,ax
    jz dfl_s
    cmp ax,2
    je dfl_ex
    xor bp,bp                   ; missile in flight: 5 pieces, k = 0 (head) .. 4 (exhaust)
dfl_k:
    mov ax,[fl_vx+di]
    imul bp
    mov bx,2
    idiv bx                     ; vx * k / 2
    mov cx,[fl_x+di]
    sub cx,[cam_x]
    sub cx,ax
    push cx
    mov ax,[fl_vy+di]
    imul bp
    mov bx,2
    idiv bx
    mov bx,[fl_y+di]
    sub bx,ax
    pop ax                      ; ax = x, bx = y
    sub ax,2
    sub bx,2
    mov cx,4
    mov dx,4
    cmp bp,3
    jb dfl_sz
    mov cx,3                    ; the exhaust is thinner
    mov dx,3
dfl_sz:
    cmp word ptr [fl_ty+di],3
    jne dfl_sz2
    inc cx                      ; the heavy missile is fatter
    inc dx
dfl_sz2:
    push ax
    xor ax,ax
    mov si,offset mis_col
    add si,bp
    mov al,[si]
    mov si,ax
    pop ax
    call ClipRect
    inc bp
    cmp bp,5
    jb dfl_k
    jmp dfl_s
dfl_ex:                         ; explosion: three nested domes (red / orange / gold) that grow and shrink
    mov ax,[fl_t+di]
    mov bx,EXPL_LEN
    sub bx,ax
    cmp ax,bx
    jbe dfl_e1
    mov ax,bx                   ; ax = min(t, LEN-t)
dfl_e1:
    shl ax,1
    add ax,3                    ; radius 3 .. 17
    cmp word ptr [fl_ty+di],3
    jne dfl_er
    mov bx,ax
    shr bx,1
    add ax,bx                   ; heavy: 50% bigger
dfl_er:
    mov [ex_r],ax
    mov ax,[fl_x+di]
    sub ax,[cam_x]
    mov [ex_cx],ax
    xor bp,bp
dfl_ek:
    mov ax,[ex_r]
    mov bx,3
    sub bx,bp
    mul bx
    mov bx,3
    xor dx,dx
    div bx                      ; radius of this dome: r, 2r/3, r/3
    xor cx,cx
    mov si,offset exp_col
    add si,bp
    mov cl,[si]
    mov si,cx
    call DrawDome
    inc bp
    cmp bp,3
    jb dfl_ek
dfl_s:
    add di,2
    cmp di,MAXFL*2
    jb dfl_n
dfl_x:
    popa
    ret
DrawFlames endp

; ---- once per frame: start the duel, run the phases, fight logic ----
FightTick proc near
    pusha
    mov byte ptr [frozen],0
    cmp byte ptr [fight_on],0
    jne ft_on
    cmp word ptr [wx],FIGHT_WX
    jb ft_ret
    mov byte ptr [fight_on],1   ; Batman reached the Joker: duel starts
    mov ax,[cam_x]
    mov [fcam],ax
    mov byte ptr [f_round],1
    mov byte ptr [bwins],0
    mov byte ptr [ewins],0
    call ResetRound
    jmp ft_frz
ft_on:
    mov al,[fphase]
    cmp al,1
    je ft_fight
    cmp al,0
    je ft_intro
    cmp al,2
    je ft_over
    call SfxBusy
    jc ft_frz                   ; let the VICTORY / YOU WIN / YOU LOSE sound finish
    cmp byte ptr [win_seq],1
    jne ft_p3
    mov byte ptr [win_seq],2    ; VICTORY music is over: now the YOU WIN voice
    mov al,13
    call PlaySfx
    jmp ft_frz
ft_p3:
    dec word ptr [f_timer]      ; phase 3: match over, show result, then go on or leave
    jz ft_p3b
    jmp ft_frz
ft_p3b:
ft_p3x:
    mov byte ptr [fexit],1      ; the chosen fight is over (won or lost): leave the game
    jmp ft_frz
ft_intro:
    cmp byte ptr [sfx_pend],0
    je ft_i1
    mov byte ptr [sfx_pend],0
    mov al,[f_round]
    dec al                      ; clip 0..2 = ROUND 1..3
    call PlaySfx
    jmp ft_frz
ft_i1:
    call SfxBusy
    jc ft_frz                   ; a voice is still playing: hold the banner
    dec word ptr [f_timer]
    mov ax,[f_timer]
    cmp ax,[fight_len]
    jne ft_i2
    mov al,3                    ; banner turns to FIGHT!: say it
    call PlaySfx
ft_i2:
    cmp word ptr [f_timer],0
    jne ft_frz
    mov byte ptr [fphase],1     ; FIGHT!
    jmp ft_ret
ft_over:
    call SfxBusy
    jc ft_frz                   ; let the K.O. voice finish
    dec word ptr [f_timer]
    jnz ft_frz
    cmp byte ptr [bwins],2
    jae ft_pwin
    cmp byte ptr [ewins],2
    jae ft_plose
    inc byte ptr [f_round]      ; next round
    call ResetRound
    jmp ft_frz
ft_pwin:
    mov byte ptr [f_result],1
    add word ptr [score],1000
ft_pw2:
    mov al,8                    ; last enemy: VICTORY music first, YOU WIN voice after it
    call PlaySfx
    mov byte ptr [win_seq],1
    jmp ft_end
ft_plose:
    mov byte ptr [f_result],2
    mov al,9                    ; YOU LOSE
    call PlaySfx
ft_end:
    mov byte ptr [fphase],3
    mov word ptr [f_timer],210
ft_en:
    jmp ft_frz
ft_fight:
    cmp word ptr [binv],0
    je ft_nb
    dec word ptr [binv]
ft_nb:
    cmp word ptr [e_wait],0
    je ft_nc
    dec word ptr [e_wait]
ft_nc:
    cmp word ptr [e_dcd],0
    je ft_nd
    dec word ptr [e_dcd]
ft_nd:
    cmp word ptr [e_hf],0
    je ft_ne
    dec word ptr [e_hf]
ft_ne:
    cmp word ptr [e_fl],0
    je ft_nf
    dec word ptr [e_fl]
ft_nf:
    call BatAttacks             ; Batman's blows on the Joker
    cmp word ptr [e_hp],0
    jne ft_alive
    inc byte ptr [bwins]        ; Joker is down: Batman wins the round
    jmp ft_rend
ft_alive:
    call JokerAI
    call PenTick                ; Penguin: chopper, fires
    call UpdateBullet           ; the Joker's shot flies / hits
    call JokerBombHits          ; his bomb blows up next to Batman
    cmp word ptr [hp],0
    jne ft_ret
    inc byte ptr [ewins]        ; Batman is down: Joker wins the round
    cmp byte ptr [e_st],4
    je ft_rend
    mov byte ptr [e_st],0
ft_rend:
    mov al,7                    ; K.O.!
    call PlaySfx
    call ClearBullets           ; no bullet survives the end of a round
    mov word ptr [e_hf],0
    mov byte ptr [fphase],2
    mov ax,KO_LEN               ; how long the K.O. banner stays
    cmp byte ptr [sfx_ok],0
    je ft_ko1
    mov ax,KO_GAP               ; sound: voice time + a short pause only
ft_ko1:
    mov [f_timer],ax
    mov byte ptr [act],0
    mov word ptr [act_t],0
    mov word ptr [jofs],0
    mov byte ptr [moving],0
ft_frz:
    mov byte ptr [frozen],1
    cmp word ptr [hp],0         ; Batman is down: run the death animation clock
    jne ft_ret
    cmp word ptr [bk_t],250
    jae ft_ret
    inc word ptr [bk_t]
ft_ret:
    popa
    ret
FightTick endp

; ---- AX = damage to the Joker ----
;      he is HARD TO KILL: nothing hurts him while he dashes back, and super armor
;      means a blow only makes him stagger on every ARM_HITS-th hit (never while
;      he winds up or fires), so Batman can not stun-lock him any more
HitJoker proc near
    push ax
    push bx
    push dx
    cmp byte ptr [e_st],4
    je hj_x
    cmp byte ptr [e_st],5       ; dashing back: the blow misses
    je hj_x
    cmp byte ptr [e_st],6       ; in the air: the blow misses
    je hj_x
    cmp byte ptr [e_st],8       ; on the umbrella: the blow misses
    je hj_x
    mov bx,[e_hp]
    sub bx,ax
    jg hj_ok
    xor bx,bx
hj_ok:
    mov [e_hp],bx
    mov dx,10
    mul dx
    add [score],ax              ; score = 10 per point of damage
    mov word ptr [e_hf],3       ; white flash, even when he does not stagger
    or bx,bx
    jnz hj_alive
    mov byte ptr [e_st],4       ; KO
    mov word ptr [e_tm],0
    mov word ptr [e_hf],0       ; (the KO picture keeps its real colors)
    jmp hj_x
hj_alive:
    cmp byte ptr [e_st],1       ; super armor: wind-up and shot can not be interrupted
    je hj_x
    cmp byte ptr [e_st],2
    je hj_x
    inc byte ptr [e_hits]
    cmp byte ptr [e_hits],ARM_HITS
    jb hj_x
    mov byte ptr [e_hits],0
    mov byte ptr [e_st],3       ; armor broken: he staggers
    mov word ptr [e_tm],0
hj_x:
    pop dx
    pop bx
    pop ax
    ret
HitJoker endp

; ---- punch, jump kick, batarangs and bombs against the Joker ----
BatAttacks proc near
    push ax
    push bx
    push cx
    cmp byte ptr [act],0
    jne ba_act
    mov byte ptr [kick_hit],0
    jmp ba_proj
ba_act:
    mov ax,[wx]
    sub ax,[e_x]
    neg ax                      ; ax = Joker x - Batman x
    cmp byte ptr [act],1
    jne ba_nop
    cmp word ptr [act_t],6      ; the punch lands on frame 6
    jne ba_proj
    mov cx,PUNCH_DMG
    mov bx,PUNCH_REACH
    jmp ba_reach
ba_nop:
    cmp byte ptr [act],2
    jne ba_proj
    cmp byte ptr [kick_hit],0
    jne ba_proj
    cmp word ptr [act_t],4      ; the kick is out from frame 4
    jb ba_proj
    mov cx,KICK_DMG
    mov bx,KICK_REACH
ba_reach:
    cmp byte ptr [bat_dir],0
    je ba_right
    neg ax                      ; facing left: mirror
ba_right:                       ; ax > 0 = Joker is in front of Batman
    cmp ax,-12
    jl ba_proj
    cmp ax,bx
    jg ba_proj
    cmp byte ptr [act],2
    jne ba_hit
    mov byte ptr [kick_hit],1
ba_hit:
    mov ax,cx
    call HitJoker
ba_proj:
    call BarangHits
    call BombHits
    pop cx
    pop bx
    pop ax
    ret
BatAttacks endp

BarangHits proc near
    push ax
    push bx
    push si
    xor si,si
bh_next:
    cmp word ptr [bar_on+si],0
    je bh_skip
    cmp byte ptr [e_st],6       ; he is jumping: the batarang flies under him
    je bh_skip
    mov ax,[bar_x+si]
    add ax,9                    ; right edge of the batarang
    mov bx,[e_x]
    sub bx,14                   ; left edge of the Joker
    cmp ax,bx
    jle bh_skip
    mov ax,[bar_x+si]
    mov bx,[e_x]
    add bx,14
    cmp ax,bx
    jge bh_skip
    mov ax,[bar_y+si]
    cmp ax,100
    jl bh_skip
    cmp ax,176
    jg bh_skip
    mov word ptr [bar_on+si],0  ; batarang is used up
    mov ax,BAR_DMG
    call HitJoker
bh_skip:
    add si,2
    cmp si,MAXBAR*2
    jb bh_next
    pop si
    pop bx
    pop ax
    ret
BarangHits endp

BombHits proc near
    push ax
    push si
    xor si,si
bo_next:
    cmp word ptr [bomb_st+si],3 ; exploding ...
    jne bo_skip
    cmp word ptr [bomb_t+si],0  ; ... and this is its first frame
    jne bo_skip
    mov ax,[bomb_x+si]
    add ax,3
    sub ax,[e_x]
    jns bo_p
    neg ax
bo_p:
    cmp ax,BOMB_REACH
    jg bo_skip
    mov ax,BOMB_DMG
    call HitJoker
bo_skip:
    add si,2
    cmp si,BATBOMB*2
    jb bo_next
    pop si
    pop ax
    ret
BombHits endp

; ---- the Joker's brain: walk up, wind up (warning), fire, rest ----
;      weapon e_weap: 0 pistol, 1 tommy gun (burst of 3), 2 shotgun (close range blast)
;      he also dashes back (state 5) when Batman swings at him from close up
JokerAI proc near
    pusha
    cmp word ptr [p2_cc],0      ; chopper cool-down of player 2
    je ja_cc
    dec word ptr [p2_cc]
ja_cc:
    mov al,[e_st]
    cmp al,1
    je ja_wind
    cmp al,2
    je ja_strike
    cmp al,3
    je ja_hurt
    cmp al,5
    je ja_dodge
    cmp al,6
    je ja_jump
    cmp al,8
    je ja_ride
    cmp byte ptr [p2_on],0      ; a human plays the enemy: keys instead of the brain
    je ja_cpu
    call P2Control
    jmp ja_clamp
ja_cpu:
    mov ax,[wx]                 ; state 0: face Batman
    sub ax,[e_x]
    mov byte ptr [e_dir],0
    or ax,ax
    jns ja_f
    mov byte ptr [e_dir],1
    neg ax
ja_f:                           ; ax = distance
    cmp word ptr [e_dcd],0      ; --- dodge: Batman swings at him from close up ---
    jne ja_nodg
    cmp byte ptr [act],1
    je ja_dg1
    cmp byte ptr [act],2
    jne ja_nodg
ja_dg1:
    cmp word ptr [act_t],2      ; decide only at the start of the swing
    ja ja_nodg
    cmp ax,KICK_REACH+10
    jg ja_nodg
    mov word ptr [e_dcd],14     ; no second roll for this same swing
    call DodgeRoll              ; carry = he jumps
    jnc ja_nodg
    call JokerJump              ; leap away from the blow (or over Batman)
    jmp ja_clamp
ja_nodg:
    cmp word ptr [e_dcd],0      ; --- a batarang flies at him: jump over it
    jne ja_nobar
    call BarangComing           ; carry = one is on its way
    jnc ja_nobar
    mov word ptr [e_dcd],14
    call DodgeRoll
    jnc ja_nobar
    call JokerJump
    jmp ja_clamp
ja_nobar:
    cmp byte ptr [pen_on],0     ; the Penguin sometimes takes off on his umbrella
    je ja_nopen
    cmp word ptr [p_cd],0
    jne ja_nopen
    cmp word ptr [e_wait],0
    jne ja_nopen
    push ax
    call Rand
    shr ax,8
    and ax,7
    pop ax                      ; (flags from the AND survive: POP does not change them)
    jnz ja_nopen
    call PenStartRide
    jmp ja_clamp
ja_nopen:
    mov bl,[e_weap]             ; how close he wants to be depends on his weapon
    xor bh,bh
    shl bx,1
    mov dx,[wrange+bx]
    cmp byte ptr [cat_on],0     ; her whip lash needs her closer than the bomb used to
    je ja_wr
    cmp byte ptr [e_weap],3
    jne ja_wc
    mov dx,WHIP_RANGE
    jmp ja_wr
ja_wc:
    cmp byte ptr [e_weap],1     ; her claws are a close-range slash
    jne ja_wr
    mov dx,CLAW_RANGE
ja_wr:
    cmp ax,dx
    jle ja_near
    inc word ptr [e_walk]       ; too far: walk towards Batman
    mov dx,E_SPEED
    cmp byte ptr [cat_on],0
    je ja_sp
    mov dx,CAT_SPEED            ; Catwoman is quicker on her feet
ja_sp:
    cmp byte ptr [pen_on],0
    je ja_ps
    mov dx,PEN_SPEED            ; the Penguin is quicker still
ja_ps:
    mov ax,[e_x]
    cmp byte ptr [e_dir],0
    jne ja_wl
    add ax,dx
    jmp ja_ws
ja_wl:
    sub ax,dx
ja_ws:
    mov [e_x],ax
    jmp ja_clamp
ja_near:
    cmp word ptr [e_wait],0
    jne ja_clamp
    mov byte ptr [e_st],1       ; start the wind-up
    mov word ptr [e_tm],0
    mov word ptr [e_burst],0    ; (bullets left over from a volley that was interrupted are dropped)
    jmp ja_clamp
ja_wind:
    inc word ptr [e_tm]
    mov bl,[e_weap]
    xor bh,bh
    shl bx,1
    mov ax,[e_tm]
    mov dx,[wwind+bx]           ; each weapon has its own warning time
    cmp byte ptr [cat_on],0
    je ja_cwv
    cmp byte ptr [e_weap],3
    jne ja_cw1
    mov dx,WHIP_WIND            ; Catwoman's whip is quicker
    jmp ja_cwv
ja_cw1:
    cmp byte ptr [e_weap],1
    jne ja_cwv
    mov dx,CLAW_WIND
ja_cwv:
    cmp byte ptr [pen_on],0     ; the Penguin winds up very fast
    je ja_pwv
    mov dx,PEN_WIND
ja_pwv:
    cmp ax,dx
    jb ja_clamp
    mov byte ptr [e_st],2
    mov word ptr [e_tm],0
    call JokerStrike
    jmp ja_clamp
ja_strike:
    inc word ptr [e_tm]
    cmp byte ptr [cat_on],0     ; her whip lands on the frame where the whip is fully out
    je ja_nw
    cmp byte ptr [e_weap],3
    jne ja_nc
    cmp word ptr [e_tm],WHIP_HITF
    jne ja_nw
    mov al,14                   ; whip crack (the sharp gunshot clip) the moment the whip is fully out
    call PlaySfx
    call CatWhipHit
    jmp ja_nw
ja_nc:
    cmp byte ptr [e_weap],1     ; her claw slash lands on its first frame
    jne ja_nw
    cmp word ptr [e_tm],CLAW_HITF
    jne ja_nw
    call CatClawHit
ja_nw:
    cmp word ptr [e_burst],0    ; tommy gun: the rest of the burst
    je ja_sb
    dec word ptr [e_bgap]
    jnz ja_sb
    dec word ptr [e_burst]
    mov word ptr [e_bgap],BURST_GAP
    call JokerBurstShot
ja_sb:
    mov bl,[e_weap]
    xor bh,bh
    shl bx,1
    mov ax,[e_tm]
    mov dx,[wstrike+bx]
    cmp byte ptr [cat_on],0
    je ja_csv
    cmp byte ptr [e_weap],3
    jne ja_cs1
    mov dx,WHIP_STRIKE
    jmp ja_csv
ja_cs1:
    cmp byte ptr [e_weap],1
    jne ja_csv
    mov dx,CLAW_STRIKE
ja_csv:
    cmp byte ptr [pen_on],0
    je ja_psv
    mov dx,PEN_STRIKE
ja_psv:
    cmp ax,dx
    jb ja_clamp
    mov byte ptr [e_st],0
    cmp byte ptr [p2_on],0      ; human: short fixed rest, the weapon is chosen with the keys
    je ja_cpu2
    mov word ptr [e_wait],P2_CD
    jmp ja_clamp
ja_cpu2:
    call Rand
    shr ax,8
    and ax,31
    add ax,E_CD
    cmp byte ptr [opt_level],0
    je ja_cd
    sub ax,16                   ; HARD: he attacks more often
ja_cd:
    mov bl,[f_round]            ; later rounds: he shoots more often
    xor bh,bh
    shl bx,2
    sub ax,bx
    cmp ax,4
    jge ja_c4
    mov ax,4                    ; never a negative / zero pause
ja_c4:
    cmp byte ptr [cat_on],0     ; Catwoman: shorter rest, so she changes weapons faster
    je ja_cwt
    sub ax,CAT_QUICK
    jg ja_cwt
    mov ax,4
ja_cwt:
    cmp byte ptr [pen_on],0     ; the Penguin hardly rests between attacks
    je ja_pwt
    and ax,7
    add ax,3
ja_pwt:
    mov [e_wait],ax
    call PickWeapon             ; and he may change weapon
    jmp ja_clamp
ja_hurt:
    inc word ptr [e_tm]
    cmp word ptr [e_tm],5
    ja ja_nokb                  ; knocked back during the first frames
    mov ax,[e_x]
    cmp byte ptr [e_dir],0
    jne ja_kr
    sub ax,4
    jmp ja_ks
ja_kr:
    add ax,4
ja_ks:
    mov [e_x],ax
ja_nokb:
    cmp word ptr [e_tm],E_HURT
    jb ja_clamp
    mov byte ptr [e_st],0
    mov word ptr [e_wait],12
    cmp byte ptr [pen_on],0
    je ja_hw
    mov word ptr [e_wait],4
ja_hw:
    jmp ja_clamp
ja_jump:                        ; state 6: jump to a new place, can not be hurt in the air
    inc word ptr [e_tm]
    mov ax,[e_jvx]
    add [e_x],ax                ; sideways
    mov ax,[wx]                 ; keep facing Batman, also when he flies over him
    sub ax,[e_x]
    mov byte ptr [e_dir],0
    jns ja_jf
    mov byte ptr [e_dir],1
ja_jf:
    mov ax,[e_tm]               ; height = 4*H*t*(L-t) / (L*L)
    mov bx,JD_LEN
    sub bx,ax
    mul bx
    mov bx,JD_H4
    mul bx
    mov bx,JD_LEN*JD_LEN
    xor dx,dx
    div bx
    mov [e_jy],ax
    cmp word ptr [e_tm],JD_LEN
    jb ja_clamp
    mov word ptr [e_jy],0       ; landed: back to normal, and he hits back quickly
    mov byte ptr [e_st],0
    mov word ptr [e_wait],10
    jmp ja_clamp
ja_ride:                        ; state 8: UMBRELLA RIDE - lift off, sweep over the arena, dive onto Batman
    inc word ptr [e_tm]
    mov ax,[wx]
    sub ax,[e_x]
    mov byte ptr [e_dir],0
    jns ja_rf
    mov byte ptr [e_dir],1
ja_rf:
    mov ax,[e_tm]
    cmp ax,RIDE_RISE
    ja ja_rg
    mov bx,RIDE_ALT             ; rising: height = ALT * t / RISE
    mul bx
    mov bx,RIDE_RISE
    xor dx,dx
    div bx
    mov [e_jy],ax
    jmp ja_clamp
ja_rg:
    cmp ax,RIDE_RISE+RIDE_GLIDE
    ja ja_rd
    cmp byte ptr [p2_on],0      ; human: steer the umbrella with the arrows, DOWN = dive now
    je ja_rg0
    call P2Steer
ja_rg0:
    mov ax,[e_jvx]              ; gliding: sweep sideways, turn at the arena edges
    add [e_x],ax
    mov bx,[e_x]
    mov cx,[fcam]
    add cx,ARENA_L+10
    cmp bx,cx
    jg ja_rb1
    cmp word ptr [e_jvx],0
    jge ja_rb2
    neg word ptr [e_jvx]
    jmp ja_rb2
ja_rb1:
    mov cx,[fcam]
    add cx,ARENA_R-10
    cmp bx,cx
    jl ja_rb2
    cmp word ptr [e_jvx],0
    jle ja_rb2
    neg word ptr [e_jvx]
ja_rb2:
    mov ax,[e_tm]               ; bob up and down a little
    and ax,31
    sub ax,16
    jns ja_rb3
    neg ax
ja_rb3:
    shr ax,2
    add ax,RIDE_ALT
    mov [e_jy],ax
    jmp ja_clamp
ja_rd:
    cmp ax,RIDE_RISE+RIDE_GLIDE+1
    jne ja_rdv
    mov ax,[wx]                 ; first dive frame: aim at where Batman stands now
    sub ax,[e_x]
    cwd
    mov bx,DIVE_LEN
    idiv bx
    mov [e_jvx],ax
    mov al,10                   ; whoosh
    call PlaySfx
ja_rdv:
    mov ax,[e_jvx]
    add [e_x],ax
    mov ax,[e_tm]
    sub ax,RIDE_RISE+RIDE_GLIDE
    mov bx,DIVE_LEN
    sub bx,ax
    jns ja_rh
    xor bx,bx
ja_rh:
    mov ax,RIDE_ALT             ; height = ALT * (DIVE-t) / DIVE
    mul bx
    mov bx,DIVE_LEN
    xor dx,dx
    div bx
    mov [e_jy],ax
    cmp word ptr [e_tm],RIDE_RISE+RIDE_GLIDE+DIVE_LEN
    jb ja_clamp
    mov word ptr [e_jy],0       ; touched down
    call PenLand
    jmp ja_clamp
ja_dodge:                       ; state 5: dash away from Batman, can not be hurt
    inc word ptr [e_tm]
    mov ax,[e_x]
    cmp byte ptr [e_dir],0      ; 0 = Batman is on his right: dash left
    jne ja_dr
    sub ax,DODGE_SPD
    jmp ja_ds
ja_dr:
    add ax,DODGE_SPD
ja_ds:
    mov [e_x],ax
    cmp word ptr [e_tm],DODGE_LEN
    jb ja_clamp
    mov byte ptr [e_st],0
    mov word ptr [e_wait],6     ; and he hits back quickly
    mov word ptr [e_dcd],DODGE_CD
ja_clamp:
    mov ax,[e_x]
    mov bx,[fcam]
    add bx,ARENA_L
    cmp ax,bx
    jge ja_c1
    mov ax,bx
ja_c1:
    mov bx,[fcam]
    add bx,ARENA_R
    cmp ax,bx
    jle ja_c2
    mov ax,bx
ja_c2:
    mov [e_x],ax
    popa
    ret
JokerAI endp

; ---- PLAYER 2: the enemy is free to act (state 0): keys instead of the brain ----
;      LEFT / RIGHT walk, UP jump (Penguin: umbrella ride), DOWN dash back,
;      , . / ;  the four attacks (see p2_map), the wind-up and the strike then run as usual
P2Control proc near
    push ax
    push bx
    push dx
    push si
    mov ax,[wx]                 ; always face Batman
    sub ax,[e_x]
    mov byte ptr [e_dir],0
    or ax,ax
    jns p2c_f
    mov byte ptr [e_dir],1
p2c_f:
    cmp byte ptr [p2_d],0       ; ---- DOWN: dash back (nothing can hurt him meanwhile) ----
    je p2c_nd
    cmp word ptr [e_dcd],0
    jne p2c_nd
    mov byte ptr [e_st],5
    mov word ptr [e_tm],0
    jmp p2c_x
p2c_nd:
    cmp byte ptr [p2_u],0       ; ---- UP: jump / umbrella ride ----
    je p2c_nu
    cmp byte ptr [pen_on],0
    jne p2c_ride
    cmp word ptr [e_dcd],0
    jne p2c_nu
    xor bx,bx                   ; sideways speed from the arrows (none = straight up)
    cmp byte ptr [p2_l],0
    je p2c_j1
    sub bx,JD_SPD
p2c_j1:
    cmp byte ptr [p2_r],0
    je p2c_j2
    add bx,JD_SPD
p2c_j2:
    mov [e_jvx],bx
    mov word ptr [e_jy],0
    mov byte ptr [e_st],6
    mov word ptr [e_tm],0
    mov word ptr [e_dcd],JD_CD
    jmp p2c_x
p2c_ride:
    cmp word ptr [p_cd],0
    jne p2c_nu
    call PenStartRide
    jmp p2c_x
p2c_nu:
    cmp word ptr [e_wait],0     ; ---- , . / ; : attacks (only when he has rested) ----
    jne p2c_walk
    mov bl,[enemy_sel]
    xor bh,bh
    shl bx,2                    ; row of this enemy in p2_map
    xor si,si
p2c_al:
    cmp byte ptr [p2_a+si],0
    je p2c_an
    mov al,[p2_map+bx+si]
    cmp al,0FFh
    je p2c_an
    cmp al,4
    je p2c_chop
    mov [e_weap],al             ; the weapon of this key
    mov byte ptr [e_st],1       ; wind-up, then the strike
    mov word ptr [e_tm],0
    mov word ptr [e_burst],0
    jmp p2c_x
p2c_an:
    inc si
    cmp si,4
    jb p2c_al
p2c_walk:
    mov dx,E_SPEED              ; ---- LEFT / RIGHT: walk ----
    cmp byte ptr [cat_on],0
    je p2c_w1
    mov dx,CAT_SPEED
p2c_w1:
    cmp byte ptr [pen_on],0
    je p2c_w2
    mov dx,PEN_SPEED
p2c_w2:
    mov ax,[e_x]
    cmp byte ptr [p2_l],0
    je p2c_w3
    sub ax,dx
    inc word ptr [e_walk]
p2c_w3:
    cmp byte ptr [p2_r],0
    je p2c_w4
    add ax,dx
    inc word ptr [e_walk]
p2c_w4:
    mov [e_x],ax
    jmp p2c_x
p2c_chop:                       ; the Penguin calls the chopper: one salvo (he can keep walking)
    cmp byte ptr [pen_on],0
    je p2c_walk
    cmp byte ptr [ch_st],0
    je p2c_walk                 ; the chopper is not over the arena yet
    cmp word ptr [p2_cc],0
    jne p2c_walk
    mov word ptr [p2_cc],P2_CHOP
    call ChopperFire
    jmp p2c_walk
p2c_x:
    pop si
    pop dx
    pop bx
    pop ax
    ret
P2Control endp

; ---- PLAYER 2 on the umbrella: LEFT / RIGHT steer, DOWN = dive onto Batman now ----
P2Steer proc near
    push ax
    xor ax,ax
    cmp byte ptr [p2_l],0
    je p2s_a
    sub ax,PEN_SPEED+1
p2s_a:
    cmp byte ptr [p2_r],0
    je p2s_b
    add ax,PEN_SPEED+1
p2s_b:
    mov [e_jvx],ax
    cmp byte ptr [p2_d],0
    je p2s_x
    cmp word ptr [e_tm],RIDE_RISE+RIDE_GLIDE
    jae p2s_x
    mov word ptr [e_tm],RIDE_RISE+RIDE_GLIDE    ; next frame the dive starts
p2s_x:
    pop ax
    ret
P2Steer endp

; ---- dice for a dodge jump: carry set = he jumps (NORMAL: 1 chance in 2, HARD: 3 in 4) ----
DodgeRoll proc near
    push ax
    call Rand
    shr ax,8
    and ax,3
    cmp byte ptr [opt_level],0
    jne dr_h
    test ax,1
    jz dr_yes
    jmp dr_no
dr_h:
    cmp ax,3
    jb dr_yes
dr_no:
    clc
    pop ax
    ret
dr_yes:
    stc
    pop ax
    ret
DodgeRoll endp

; ---- carry set = a batarang is flying at the Joker (12..80 pixels in front of it) ----
BarangComing proc near
    push ax
    push si
    xor si,si
bcm_next:
    cmp word ptr [bar_on+si],0
    je bcm_skip
    mov ax,[e_x]
    sub ax,[bar_x+si]           ; Joker x - batarang x
    cmp word ptr [bar_dir+si],0
    je bcm_d
    neg ax                      ; thrown to the left: mirror
bcm_d:                          ; ax = how far in front of the batarang he stands
    cmp ax,12
    jl bcm_skip
    cmp ax,80
    jg bcm_skip
    stc
    jmp bcm_out
bcm_skip:
    add si,2
    cmp si,MAXBAR*2
    jb bcm_next
    clc
bcm_out:
    pop si
    pop ax
    ret
BarangComing endp

; ---- start a jump: away from Batman, or over him (wall too close = over him) ----
JokerJump proc near
    push ax
    push bx
    mov ax,[e_x]
    sub ax,[fcam]               ; ax = his screen x
    mov bx,-JD_SPD              ; Batman on his right (e_dir 0): away = left
    cmp byte ptr [e_dir],0
    je jj_a
    mov bx,JD_SPD               ; Batman on his left: away = right
jj_a:
    push ax
    call Rand
    test ax,0100h               ; 1 chance in 2: jump over Batman instead
    pop ax
    jnz jj_over
    or bx,bx
    js jj_left
    cmp ax,ARENA_R-70           ; away = right: wall too close?
    jg jj_over
    jmp jj_go
jj_left:
    cmp ax,ARENA_L+70           ; away = left: wall too close?
    jl jj_over
    jmp jj_go
jj_over:
    neg bx                      ; toward Batman, and over him
jj_go:
    mov [e_jvx],bx
    mov word ptr [e_jy],0
    mov byte ptr [e_st],6
    mov word ptr [e_tm],0
    mov word ptr [e_dcd],JD_CD
    pop bx
    pop ax
    ret
JokerJump endp

; ---- the Joker pulls the trigger (his weapon decides what leaves the muzzle) ----
JokerStrike proc near
    push ax
    cmp byte ptr [e_weap],1
    je jst_tm
    cmp byte ptr [e_weap],2
    je jst_sg
    cmp byte ptr [e_weap],3
    je jst_bm
    mov al,1                    ; pistol: a volley, first bullet now, four more follow (see JokerBurstShot)
    call SpawnBullet
    mov al,14                   ; PISTOL gunshot
    call PlaySfx
    mov word ptr [e_burst],4
    mov word ptr [e_bgap],BURST_GAP
    jmp jst_f
jst_tm:
    cmp byte ptr [cat_on],0     ; stage 2: Catwoman's claws are a slash, not a burst of bullets
    jne jst_cl
    mov al,2                    ; tommy gun: first bullet now, two more follow
    call SpawnBullet
    mov al,15                   ; TOMMY GUN pop
    call PlaySfx
    mov word ptr [e_burst],2
    mov word ptr [e_bgap],BURST_GAP
    jmp jst_f
jst_sg:
    mov al,3                    ; shotgun: one wide blast
    call SpawnBullet
    mov al,16                   ; SHOTGUN boom
    call PlaySfx
    jmp jst_f
jst_bm:
    cmp byte ptr [cat_on],0     ; stage 2: Catwoman does not throw a bomb, she cracks her whip
    jne jst_wh
    call SpawnJokerBomb         ; bomb: he lobs it in an arc, it lands on Batman
    mov al,11                   ; bomb throw sound
    call PlaySfx
    jmp jst_x
jst_wh:
    mov al,10                   ; whoosh as the whip leaves her hand (the hit comes at strike frame WHIP_HITF)
    call PlaySfx
    jmp jst_x
jst_cl:
    mov al,10                   ; whoosh of the claw swipe (the hit comes at strike frame CLAW_HITF)
    call PlaySfx
    jmp jst_x
jst_f:
    mov word ptr [e_fl],FLASH_LEN
jst_x:
    pop ax
    ret
JokerStrike endp

; ---- tommy gun: the next bullet of the burst ----
JokerBurstShot proc near
    push ax
    mov al,2                    ; tommy gun bullet ...
    cmp byte ptr [e_weap],0
    jne jbs_t
    mov al,1                    ; ... or the next pistol bullet of the volley
jbs_t:
    call SpawnBullet
    mov al,15
    cmp byte ptr [e_weap],0
    jne jbs_s
    mov al,14
jbs_s:
    call PlaySfx
    mov word ptr [e_fl],FLASH_LEN
    pop ax
    ret
JokerBurstShot endp

; ---- the Joker lobs a bomb at Batman (bomb slots BATBOMB.., drawn / fused / exploded
;      by the same UpdateBombs / DrawBombs as Batman's bombs) ----
SpawnJokerBomb proc near
    push ax
    push bx
    push dx
    push si
    mov si,BATBOMB*2
sjb_find:
    cmp word ptr [bomb_st+si],0
    je sjb_got
    add si,2
    cmp si,MAXBOMB*2
    jb sjb_find
    jmp sjb_x                   ; both of his bomb slots are busy
sjb_got:
    mov ax,[wx]                 ; the distance to Batman decides how hard he throws
    sub ax,[e_x]
    jns sjb_d
    neg ax
sjb_d:
    xor dx,dx
    mov bx,JB_AIR
    div bx                      ; ax = sideways speed so that it lands on Batman
    cmp ax,2
    jge sjb_c1
    mov ax,2
sjb_c1:
    cmp ax,11
    jle sjb_c2
    mov ax,11
sjb_c2:
    mov bx,ax                   ; bx = speed
    mov ax,[e_x]
    cmp byte ptr [e_dir],0
    jne sjb_l
    add ax,16
    mov [bomb_vx+si],bx
    jmp sjb_s
sjb_l:
    sub ax,22
    neg bx
    mov [bomb_vx+si],bx
sjb_s:
    mov [bomb_x+si],ax
    mov word ptr [bomb_y+si],JB_Y
    mov word ptr [bomb_vy+si],-5
    mov word ptr [bomb_t+si],0
    mov word ptr [bomb_st+si],1
sjb_x:
    pop si
    pop dx
    pop bx
    pop ax
    ret
SpawnJokerBomb endp

; ---- his bomb explodes (first frame): it hurts Batman when he is close and not high in the air ----
JokerBombHits proc near
    push ax
    push si
    mov si,BATBOMB*2
jbh_next:
    cmp word ptr [bomb_st+si],3
    jne jbh_skip
    cmp word ptr [bomb_t+si],0
    jne jbh_skip
    mov ax,[bomb_x+si]
    add ax,3
    sub ax,[wx]
    jns jbh_p
    neg ax
jbh_p:
    cmp ax,BOMB_REACH
    jg jbh_skip
    cmp word ptr [binv],0
    jne jbh_skip
    cmp word ptr [jofs],JB_JUMP
    jge jbh_skip                ; jumping high: the blast goes under him
    mov ax,4                    ; projectile type 4 = the Joker's bomb
    call BatShot
jbh_skip:
    add si,2
    cmp si,MAXBOMB*2
    jb jbh_next
    pop si
    pop ax
    ret
JokerBombHits endp

; ---- AL = 1 pistol bullet, 2 tommy gun bullet, 3 shotgun blast: put it in a free slot ----
SpawnBullet proc near
    push ax
    push bx
    push dx
    push si
    xor ah,ah
    mov dx,ax                   ; dx = projectile type
    xor si,si
sbl_find:
    cmp word ptr [bul_on+si],0
    je sbl_free
    add si,2
    cmp si,MAXBUL*2
    jb sbl_find
    jmp sbl_x                   ; all slots busy
sbl_free:
    mov [bul_on+si],dx
    mov bl,[e_dir]              ; 1 = he faces left, so it flies left
    xor bh,bh
    mov [bul_dir+si],bx
    mov ax,[e_x]
    or bx,bx
    jnz sbl_l
    add ax,BUL_OFS
    jmp sbl_s
sbl_l:
    sub ax,BUL_OFS
sbl_s:
    mov [bul_x+si],ax
    mov word ptr [bul_life+si],200
    cmp dx,3
    jne sbl_x
    mov word ptr [bul_life+si],SHOT_LIFE
sbl_x:
    pop si
    pop dx
    pop bx
    pop ax
    ret
SpawnBullet endp

; ---- no projectile in the air ----
ClearBullets proc near
    push si
    xor si,si
cb_l:
    mov word ptr [bul_on+si],0
    add si,2
    cmp si,MAXBUL*2
    jb cb_l
    pop si
    ret
ClearBullets endp

; ---- he picks a weapon for his next attack (wpick: 4 choices per round) ----
PickWeapon proc near
    push ax
    push bx
    call Rand
    shr ax,8
    and ax,3
    mov bl,[f_round]
    dec bl
    xor bh,bh
    shl bx,2                    ; row of this round
    add bx,ax
    cmp byte ptr [cat_on],0
    jne pw_c
    mov al,[wpick+bx]
    jmp pw_s
pw_c:
    mov al,[wpickc+bx]          ; Catwoman draws from her own table
pw_s:
    mov [e_weap],al
    pop bx
    pop ax
    ret
PickWeapon endp

; ---- the projectiles fly; when one reaches Batman it hurts him ----
;      a pistol / tommy gun bullet goes under him when he jumps, a shotgun blast does not
UpdateBullet proc near
    push ax
    push bx
    push cx
    push si
    xor si,si
ubx_next:
    cmp word ptr [bul_on+si],0
    je ubx_skip
    mov bx,[bul_on+si]
    dec bx
    shl bx,1
    mov cx,[bspd+bx]            ; speed of this projectile
    mov ax,[bul_x+si]
    cmp word ptr [bul_dir+si],0
    jne ubx_l
    add ax,cx
    jmp ubx_s
ubx_l:
    sub ax,cx
ubx_s:
    mov [bul_x+si],ax
    dec word ptr [bul_life+si]
    jz ubx_kill                 ; the shotgun blast does not fly far
    mov bx,[wx]
    sub bx,ax
    jns ubx_p
    neg bx
ubx_p:                          ; bx = distance between projectile and Batman
    cmp bx,BUL_HIT
    jg ubx_far
    cmp word ptr [binv],0
    jne ubx_far                 ; still protected: it flies on
    cmp word ptr [bul_on+si],3  ; shotgun blast: no jumping over it, no crawling under it
    je ubx_hit
    cmp byte ptr [act],5        ; crawling (X): pistol / tommy gun bullets fly over him
    je ubx_far
    cmp word ptr [jofs],10
    jge ubx_far                 ; Batman is in the air: it goes under him
ubx_hit:
    mov ax,[bul_on+si]          ; BatShot wants the projectile type
    call BatShot
    mov word ptr [bul_on+si],0
    jmp ubx_skip
ubx_far:
    mov ax,[bul_x+si]
    sub ax,[cam_x]
    cmp ax,340                  ; unsigned: also catches negative = left of the screen
    jb ubx_skip
ubx_kill:
    mov word ptr [bul_on+si],0
ubx_skip:
    add si,2
    cmp si,MAXBUL*2
    jb ubx_next
    pop si
    pop cx
    pop bx
    pop ax
    ret
UpdateBullet endp

; ---- a projectile hits Batman: AX = its type (1 pistol, 2 tommy gun, 3 shotgun, 4 bomb) ----
;      health goes down (bdmg table, HARD = +2), or he is shot down
BatShot proc near
    push ax
    push bx
    mov bx,ax
    dec bx
    shl bx,1
    mov bx,[bdmg+bx]            ; damage of this weapon
    cmp byte ptr [opt_level],0
    je bsh_d
    add bx,E_DMG_HARD-E_DMG
bsh_d:
    mov ax,[hp]
    sub ax,bx
    jg bsh_s
    xor ax,ax
bsh_s:
    mov [hp],ax
    mov word ptr [binv],BINV_LEN
    mov byte ptr [act],0        ; Batman is interrupted
    mov word ptr [act_t],0
    mov word ptr [jofs],0
    or ax,ax
    jz bsh_x                    ; dead: the death animation takes over
    mov ax,[wx]                 ; otherwise he is thrown back
    cmp ax,[e_x]
    jl bsh_l
    add ax,16
    jmp bsh_w
bsh_l:
    sub ax,16
bsh_w:
    mov [wx],ax
bsh_x:
    pop bx
    pop ax
    ret
BatShot endp

; ---- Joker sprite colors into palette slots 48.. ----
UseJokerSprPal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset jok_pal
    mov di,offset palbuf+144
    mov cx,JOK_NCOL*3
    rep movsb
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseJokerSprPal endp

; ---- paint a sprite into the back buffer (transparent 0, clipped left/right)
;      SI = sprite, js_sx = screen x of the first pixel of each row,
;      js_y = top row, js_w/js_h = size, js_flip = 1 to run right to left,
;      js_flash = color for a silhouette (0 = real colors)
DrawJSpr proc near
    pusha
    push es
    cld
    mov ax,[bufseg]
    mov es,ax
    mov bx,[js_y]
    mov di,bx
    shl di,6
    shl bx,8
    add di,bx                   ; di = y*320
    mov bp,1
    cmp byte ptr [js_flip],0
    je dsr_go
    mov bp,-1
dsr_go:
    mov dx,[js_h]
dsr_row:
    push di
    mov bx,[js_sx]
    mov cx,[js_w]
dsr_px:
    lodsb
    or al,al
    jz dsr_skip
    cmp bx,320
    jae dsr_skip                ; off screen (also catches negative x)
    cmp byte ptr [js_flash],0
    je dsr_put
    mov al,[js_flash]
dsr_put:
    mov es:[di+bx],al
dsr_skip:
    add bx,bp
    loop dsr_px
    pop di
    add di,320
    dec dx
    jnz dsr_row
    pop es
    popa
    ret
DrawJSpr endp

; ---- the Joker on screen ----
DrawDuelJoker proc near
    pusha
    mov ax,[e_x]
    sub ax,[cam_x]              ; ax = screen x of his centre
    mov [jsx],ax
    mov word ptr [js_off],0     ; sideways shift toward Batman (+) / away (-)
    mov byte ptr [js_flash],0
    mov word ptr [js_y],180-JOK_H   ; feet on the ground line
    cmp word ptr [e_hf],0       ; he took a blow: white flash (even without a stagger)
    je xj_nhf
    mov byte ptr [js_flash],1
xj_nhf:
    cmp byte ptr [e_st],4
    je xj_ko
    cmp byte ptr [e_st],1
    je xj_w
    cmp byte ptr [e_st],2
    je xj_s
    cmp byte ptr [e_st],3
    je xj_h
    cmp byte ptr [e_st],5
    je xj_d
    cmp byte ptr [e_st],6
    je xj_j
    cmp byte ptr [e_st],8
    je xj_u
    test word ptr [e_walk],8    ; walking: small bob
    jz xj_go
    dec word ptr [js_y]
    jmp xj_go
xj_w:
    mov word ptr [js_off],-4    ; wind-up: leans back (no more red flash)
    cmp byte ptr [cat_on],0     ; (Catwoman holds no bomb: her whip picture is the warning)
    jne xj_go
    cmp byte ptr [e_weap],3     ; bomb: he holds it up in his hand
    jne xj_go
    mov ax,[jsx]
    cmp byte ptr [e_dir],0
    jne xj_hl
    add ax,22
    jmp xj_hb
xj_hl:
    sub ax,28
xj_hb:
    mov bx,130
    mov cx,7
    mov dx,7
    mov si,12                   ; dark gray body
    call ClipRect
    inc ax
    inc bx
    mov cx,3
    mov dx,3
    mov si,3                    ; light gray shine
    call ClipRect
    mov bx,127
    mov cx,2
    mov dx,3
    mov si,14                   ; red spark
    call ClipRect
    jmp xj_go
xj_s:
    mov word ptr [js_off],-2    ; shot fired: small recoil
    cmp byte ptr [cat_on],0
    je xj_s2
    cmp byte ptr [e_weap],1
    jne xj_s2
    mov word ptr [js_off],4     ; claws: she lunges toward Batman
    jmp xj_go
xj_s2:
    cmp byte ptr [e_weap],3
    jne xj_go
    mov word ptr [js_off],5     ; bomb thrown: he leans toward Batman
    jmp xj_go
xj_u:                           ; umbrella ride: flying pictures + spinning umbrella (or the jump picture without PENFLY.BIN)
    cmp byte ptr [pen_fly],0
    je xj_j
    call DrawPenFly
    jmp xj_end
xj_j:                           ; jumping: the same picture, lifted off the ground
    mov ax,180-JOK_H
    sub ax,[e_jy]
    mov [js_y],ax
    jmp xj_go
xj_d:
    mov word ptr [js_off],-3    ; dash back: leans away, every other frame a gray ghost
    test word ptr [e_tm],1
    jz xj_go
    mov byte ptr [js_flash],3
    jmp xj_go
xj_h:
    mov word ptr [js_off],-5    ; hurt: thrown back, white flash
    test word ptr [e_tm],2
    jnz xj_go
    mov byte ptr [js_flash],1
xj_go:
    cmp byte ptr [cat_on],0
    jne xj_cat
    mov word ptr [js_w],JOK_W
    mov word ptr [js_h],JOK_H
    mov si,offset jok_spr
    mov dx,JOK_ANCH             ; anchor column inside the sprite
    jmp xj_pos
xj_cat:                         ; enemy 2: her picture instead of the Joker
    call CatPose                ; cat_pose from e_st / e_walk
    sub word ptr [js_y],CAT_H-JOK_H   ; her feet on the same ground line
    mov word ptr [js_w],CAT_W
    mov word ptr [js_h],CAT_H
    mov dx,CAT_ANCH
    cmp word ptr [cat_pose],8
    jb xj_cs
    mov word ptr [js_w],WHIP_W  ; whip pictures are wider
    mov dx,WHIP_ANCH
xj_cs:
    jmp xj_pos
xj_ko:
    cmp byte ptr [cat_on],0
    je xj_kj
    mov word ptr [cat_pose],7   ; she lies on the ground
    mov word ptr [js_y],180-CAT_H
    mov word ptr [js_w],CAT_W
    mov word ptr [js_h],CAT_H
    mov dx,CAT_ANCH
    jmp xj_pos
xj_kj:
    mov word ptr [js_y],180-JOKO_H
    mov word ptr [js_w],JOKO_W
    mov word ptr [js_h],JOKO_H
    mov si,offset joko_spr
    mov dx,JOKO_W/2
xj_pos:
    ; the picture faces left. e_dir = 1 (faces left): as is. e_dir = 0: mirrored.
    mov ax,[jsx]
    cmp byte ptr [e_dir],0
    jne xj_nf
    add ax,[js_off]             ; toward Batman = +x
    mov byte ptr [js_flip],1
    mov cx,[js_w]
    dec cx
    sub cx,dx                   ; mirrored anchor = w-1-anchor
    sub ax,cx                   ; left edge on screen
    add ax,[js_w]
    dec ax                      ; first pixel drawn = right edge
    jmp xj_set
xj_nf:
    sub ax,[js_off]             ; facing left: toward Batman = -x
    mov byte ptr [js_flip],0
    sub ax,dx                   ; left edge on screen
xj_set:
    mov [js_sx],ax
    cmp byte ptr [cat_on],0
    je xj_dj
    call DrawCatSpr             ; enemy 2: no gun flash
    jmp xj_end
xj_dj:
    call DrawJSpr
    cmp byte ptr [e_st],2       ; firing: muzzle flash in front of the gun
    jne xj_end
    cmp word ptr [e_fl],0       ; (every bullet of a tommy gun burst flashes again)
    je xj_end
    mov ax,[js_sx]
    cmp byte ptr [js_flip],0
    jne xj_fm
    sub ax,FLASH_W-2            ; faces left: flash sits left of the sprite
    jmp xj_fp
xj_fm:
    add ax,FLASH_W-2            ; mirrored: flash sits right of the sprite
xj_fp:
    mov [js_sx],ax
    add word ptr [js_y],GUN_ROW-2
    mov word ptr [js_w],FLASH_W
    mov word ptr [js_h],FLASH_H
    mov si,offset flash_spr
    call DrawJSpr
    cmp byte ptr [e_weap],2     ; shotgun: a second flash further out = bigger blast
    jne xj_end
    mov ax,[js_sx]
    cmp byte ptr [js_flip],0
    jne xj_f2
    sub ax,FLASH_W
    jmp xj_f3
xj_f2:
    add ax,FLASH_W
xj_f3:
    mov [js_sx],ax
    mov si,offset flash_spr
    call DrawJSpr
xj_end:
    popa
    ret
DrawDuelJoker endp

; ---- Batman shot down: stagger, flies back, tumbles, crashes, lies still ----
;      sprites SPR_DK0.. (STAGE.INC), one pose every DK_HOLD frames, the last stays
DrawBatKO proc near
    pusha
    mov ax,[bk_t]
    xor dx,dx
    mov cx,DK_HOLD
    div cx                      ; ax = pose number
    cmp ax,DK_N-1
    jbe dk_f
    mov ax,DK_N-1               ; last pose: lying on the ground
dk_f:
    add ax,SPR_DK0
    mov si,ax                   ; si = sprite number
    mov ax,[wx]
    sub ax,[cam_x]              ; ax = screen x where he was hit
    xor dx,dx                   ; dl = 0: he falls to the left (Joker on his right)
    mov bx,[e_x]
    cmp bx,[wx]
    jge dk_side
    mov dl,1                    ; Joker on his left: he falls to the right (mirrored)
dk_side:
    or dl,dl
    jnz dk_mir
    cmp ax,DK_EDGE
    jge dk_draw
    mov ax,DK_EDGE
    jmp dk_draw
dk_mir:
    cmp ax,320-DK_EDGE
    jle dk_draw
    mov ax,320-DK_EDGE
dk_draw:
    mov bx,si
    call DrawAtlasSpr
    popa
    ret
DrawBatKO endp

; ---- the Joker's projectiles: pistol = orange streak, tommy gun = long thin tracer,
;      shotgun = orange fireball ----
DrawBullet proc near
    pusha
    xor di,di
drb_next:
    cmp word ptr [bul_on+di],0
    je drb_skip
    mov ax,[bul_x+di]
    sub ax,[cam_x]
    mov bx,[bul_on+di]
    cmp bx,3
    je drb_shot
    cmp bx,2
    je drb_tom
    mov bx,BUL_Y                ; pistol: short orange streak with a bright head
    mov cx,7
    mov dx,2
    mov si,60
    cmp word ptr [bul_dir+di],0
    jne drb_pl
    push ax                     ; flies right: tail on the left, head on the right
    sub ax,7
    call ClipRect
    pop ax
    mov cx,3
    mov si,62
    call ClipRect
    jmp drb_skip
drb_pl:
    push ax                     ; flies left: head on the left, tail on the right
    call ClipRect
    pop ax
    sub ax,3
    mov cx,3
    mov si,62
    call ClipRect
    jmp drb_skip
drb_tom:
    mov bx,BUL_Y+1              ; tommy gun: long thin tracer with a hot head
    mov cx,10
    mov dx,1
    mov si,61
    cmp word ptr [bul_dir+di],0
    jne drb_tl
    push ax                     ; flies right
    sub ax,10
    call ClipRect
    pop ax
    sub ax,2
    jmp drb_th
drb_tl:
    push ax                     ; flies left
    call ClipRect
    pop ax
drb_th:
    mov bx,BUL_Y
    mov cx,3
    mov dx,2
    mov si,62
    call ClipRect
    jmp drb_skip
drb_shot:                       ; shotgun: dark rim, orange body, hot core
    push ax
    sub ax,8
    mov bx,BUL_Y-5
    mov cx,16
    mov dx,12
    mov si,59
    call ClipRect
    pop ax
    push ax
    sub ax,6
    mov bx,BUL_Y-3
    mov cx,12
    mov dx,8
    mov si,60
    call ClipRect
    pop ax
    sub ax,3
    mov bx,BUL_Y-1
    mov cx,6
    mov dx,4
    mov si,62
    call ClipRect
drb_skip:
    add di,2
    cmp di,MAXBUL*2
    jb drb_next
    popa
    ret
DrawBullet endp

; ---- one round mark: AX = x, BX = y, SI = 1 if won ----
DrawPip proc near
    pusha
    push si
    mov cx,6
    mov dx,6
    mov si,3
    call FillRect
    pop si
    inc ax
    inc bx
    mov cx,4
    mov dx,4
    or si,si
    jz pp_e
    mov si,2
    jmp pp_f
pp_e:
    xor si,si
pp_f:
    call FillRect
    popa
    ret
DrawPip endp

; ---- Joker health bar + name, round marks for both ----
DrawFightHud proc near
    pusha
    RECTF 202,17,115,10,3       ; frame
    RECTF 204,19,111,6,0        ; empty
    mov ax,[e_hp]               ; width = e_hp * BAR_W / e_maxhp
    mov bx,BAR_W
    mul bx
    mov bx,[e_maxhp]
    or bx,bx
    jz xh_z
    div bx
xh_z:
    mov cx,ax
    cmp word ptr [e_hp],0       ; still alive: always show at least 1 pixel
    je xh_nz
    or cx,cx
    jnz xh_nz
    mov cx,1
xh_nz:
    or cx,cx
    jz xh_nf
    mov ax,204
    mov bx,19
    mov dx,6
    mov si,33
    call FillRect
xh_nf:
    mov word ptr [txt_sc],1
    mov word ptr [txt_col],1
    mov word ptr [txt_x],202
    mov word ptr [txt_y],29
    mov si,[e_name]             ; THE JOKER in stage 1, CATWOMAN in stage 2
    call DrawStr
    mov bl,[e_weap]             ; name of the weapon in his hand, under the health bar
    xor bh,bh
    shl bx,1
    mov si,[wname+bx]
    cmp byte ptr [enemy_no],2   ; stage 2: her own attack names
    jne xh_wn
    mov si,[wname2+bx]
    cmp byte ptr [enemy_sel],2  ; the Penguin was chosen: his umbrella attack names
    jne xh_wn
    mov si,[wname3+bx]
xh_wn:
    mov word ptr [txt_col],2
    mov word ptr [txt_x],202
    mov word ptr [txt_y],39
    call DrawStr
    mov si,offset sCPUtag       ; who plays the enemy: CPU or 2P (F2 switches)
    cmp byte ptr [p2_on],0
    je xh_tag
    mov si,offset sP2tag
xh_tag:
    mov word ptr [txt_col],13
    mov word ptr [txt_x],202
    mov word ptr [txt_y],49
    call DrawStr
    xor si,si                   ; Joker round marks
    cmp byte ptr [ewins],1
    jb xh_a
    mov si,1
xh_a:
    mov ax,300
    mov bx,30
    call DrawPip
    xor si,si
    cmp byte ptr [ewins],2
    jb xh_b
    mov si,1
xh_b:
    mov ax,289
    mov bx,30
    call DrawPip
    xor si,si                   ; Batman round marks (under his badge)
    cmp byte ptr [bwins],1
    jb xh_c
    mov si,1
xh_c:
    mov ax,10
    mov bx,68
    call DrawPip
    xor si,si
    cmp byte ptr [bwins],2
    jb xh_d
    mov si,1
xh_d:
    mov ax,21
    mov bx,68
    call DrawPip
    popa
    ret
DrawFightHud endp

; ---- big text with a shadow: SI = string, AX = x, BX = y, DX = color ----
PutBig proc near
    pusha
    mov word ptr [txt_sc],3
    push ax
    push bx
    push dx
    push si
    mov word ptr [txt_col],0
    add ax,3
    add bx,3
    mov [txt_x],ax
    mov [txt_y],bx
    call DrawStr
    pop si
    pop dx
    pop bx
    pop ax
    mov [txt_col],dx
    mov [txt_x],ax
    mov [txt_y],bx
    call DrawStr
    popa
    ret
PutBig endp

; ---- ROUND n / FIGHT! / K.O. / YOU WIN / GAME OVER ----
DrawBanner proc near
    pusha
    mov al,[fphase]
    cmp al,0
    je bn_intro
    cmp al,2
    je bn_ko
    cmp al,3
    je bn_end
    jmp bn_x
bn_intro:
    mov ax,[fight_len]
    cmp word ptr [f_timer],ax
    jbe bn_fight
    mov al,[f_round]
    add al,'0'
    mov [sRoundN+6],al
    mov si,offset sRoundN
    mov ax,76
    mov bx,70
    mov dx,1
    call PutBig
    jmp bn_x
bn_fight:
    mov si,offset sFight
    mov ax,88
    mov bx,70
    mov dx,2
    call PutBig
    jmp bn_x
bn_ko:
    mov si,offset sKO
    mov ax,112
    mov bx,70
    mov dx,14
    call PutBig
    jmp bn_x
bn_end:
    cmp byte ptr [f_result],1
    jne bn_lose
    mov si,offset sYouWin
    mov ax,76
    mov bx,70
    mov dx,2
    call PutBig
    jmp bn_x
bn_lose:
    mov si,offset sGameOv
    mov ax,52
    mov bx,70
    mov dx,14
    call PutBig
bn_x:
    popa
    ret
DrawBanner endp

DrawFight proc near
    pusha
    cmp byte ptr [fight_on],0
    je df_x
    call DrawChopper            ; Penguin: chopper in the sky and fires on the floor
    call DrawFlames
    call DrawDuelJoker
    call DrawBullet
    call DrawFightHud
    call DrawBanner
df_x:
    popa
    ret
DrawFight endp
; ============================================================
;  BASIC ROUTINES
; ============================================================

; ---- wait for vertical retrace ----
WaitVsync proc near
    push ax
    push dx
    mov dx,3DAh
wv1:
    in al,dx
    test al,8
    jnz wv1
wv2:
    in al,dx
    test al,8
    jz wv2
    pop dx
    pop ax
    ret
WaitVsync endp

; ---- random number: AX = new random ----
Rand proc near
    push bx
    push dx
    mov ax,[seed]
    mov bx,25173
    mul bx
    add ax,13849
    mov [seed],ax
    pop dx
    pop bx
    ret
Rand endp

; ---- filled rectangle: AX=x BX=y CX=w DX=h SI=color ----
FillRect proc near
    pusha
    push es
    cld
    mov es,[drawseg]
    mov di,bx
    shl di,6
    shl bx,8
    add di,bx
    add di,ax                   ; di = y*320 + x
    mov ax,si                   ; al = color
    mov bx,cx                   ; bx = width
fr_row:
    mov cx,bx
    push di
    rep stosb
    pop di
    add di,320
    dec dx
    jnz fr_row
    pop es
    popa
    ret
FillRect endp

; ---- bevel border: AX=x BX=y CX=w DX=h SI=light DI=dark ----
Bevel proc near
    pusha
    mov [bv_x],ax
    mov [bv_y],bx
    mov [bv_w],cx
    mov [bv_h],dx
    mov [bv_l],si
    mov [bv_d],di
    mov ax,[bv_x]               ; top (light)
    mov bx,[bv_y]
    mov cx,[bv_w]
    mov dx,1
    mov si,[bv_l]
    call FillRect
    mov cx,1                    ; left (light)
    mov dx,[bv_h]
    call FillRect
    mov ax,[bv_x]               ; bottom (dark)
    mov bx,[bv_y]
    add bx,[bv_h]
    dec bx
    mov cx,[bv_w]
    mov dx,1
    mov si,[bv_d]
    call FillRect
    mov ax,[bv_x]               ; right (dark)
    add ax,[bv_w]
    dec ax
    mov bx,[bv_y]
    mov cx,1
    mov dx,[bv_h]
    call FillRect
    popa
    ret
Bevel endp

; ---- triangle apex up: AX=center x BX=top y CX=height DX=slope shift SI=color ----
TriUp proc near
    pusha
    mov [t_cx],ax
    mov [t_y],bx
    mov [t_h],cx
    mov [t_sh],dx
    mov [t_col],si
    mov word ptr [t_r],0
tu_l:
    mov dx,[t_r]
    mov cx,[t_sh]
    shr dx,cl                   ; half width = row >> shift
    mov ax,[t_cx]
    sub ax,dx
    mov cx,dx
    shl cx,1
    inc cx                      ; width = 2*half + 1
    mov bx,[t_y]
    add bx,[t_r]
    mov dx,1
    mov si,[t_col]
    call FillRect
    inc word ptr [t_r]
    mov ax,[t_r]
    cmp ax,[t_h]
    jb tu_l
    popa
    ret
TriUp endp

; ---- one character from the ROM font: AL = char ----
DrawChar proc near
    pusha
    push es
    xor ah,ah
    shl ax,3
    add ax,[font_off]
    mov si,ax
    mov bx,[font_seg]
    push ds
    pop es
    mov di,offset glyph
    mov ds,bx
    mov cx,8
    cld
    rep movsb                   ; copy 8 glyph bytes
    push es
    pop ds                      ; DS = data segment again
    mov word ptr [g_row],0
dc_row:
    mov bx,[g_row]
    mov al,[glyph+bx]
    mov [g_bits],al
    mov word ptr [g_col],0
dc_col:
    test byte ptr [g_bits],80h
    jz dc_skip
    mov ax,[g_col]
    mul word ptr [txt_sc]
    add ax,[txt_x]
    mov si,ax
    mov ax,[g_row]
    mul word ptr [txt_sc]
    add ax,[txt_y]
    mov bx,ax
    mov ax,si
    mov cx,[txt_sc]
    mov dx,cx
    mov si,[txt_col]
    call FillRect
dc_skip:
    shl byte ptr [g_bits],1
    inc word ptr [g_col]
    cmp word ptr [g_col],8
    jb dc_col
    inc word ptr [g_row]
    cmp word ptr [g_row],8
    jb dc_row
    mov ax,[txt_sc]
    shl ax,3
    add [txt_x],ax              ; move to next char position
    pop es
    popa
    ret
DrawChar endp

; ---- zero-terminated string at SI ----
DrawStr proc near
    push ax
    push si
str_l:
    mov al,[si]
    or al,al
    jz str_e
    call DrawChar
    inc si
    jmp str_l
str_e:
    pop si
    pop ax
    ret
DrawStr endp

; ============================================================
;  PALETTE + FADE
; ============================================================
InitPal proc near
    pusha
    push ds
    pop es
    cld
    mov si,offset palA
    mov di,offset palbuf
    mov cx,16*3
    rep movsb                   ; colors 0..15
    xor bx,bx                   ; colors 16..31 = red gradient (moon)
ip_g:
    mov ax,bx
    mov dl,38
    mul dl
    mov dl,15
    div dl
    add al,14
    stosb                       ; R : 14 .. 52
    mov al,bl
    shr al,2
    stosb                       ; G : 0 .. 3
    xor al,al
    stosb                       ; B : 0
    inc bx
    cmp bx,16
    jb ip_g
    mov si,offset palB
    mov cx,16*3
    rep movsb                   ; colors 32..47
    mov si,offset palC
    mov cx,16*3
    rep movsb                   ; colors 48..63 (Alfred)
    popa
    ret
InitPal endp

; AL = brightness 0..32 (32 = normal)
SetPal proc near
    pusha
    mov bl,al
    mov dx,3C8h
    xor al,al
    out dx,al
    inc dx
    mov si,offset palbuf
    mov cx,256*3
sp_l:
    mov al,[si]
    mul bl
    shr ax,5
    out dx,al
    inc si
    loop sp_l
    popa
    ret
SetPal endp

FadeOut proc near
    push ax
    push cx
    mov cx,32
fo_l:
    mov al,cl
    dec al
    call SetPal
    call WaitVsync
    loop fo_l
    pop cx
    pop ax
    ret
FadeOut endp

FadeIn proc near
    push ax
    push bx
    xor bl,bl
fi_l:
    inc bl
    mov al,bl
    call SetPal
    call WaitVsync
    cmp bl,32
    jb fi_l
    pop bx
    pop ax
    ret
FadeIn endp

; ============================================================
;  TITLE SCREEN
; ============================================================

; ---- red gradient moon: center (160,80) radius 60, colors 16..31 ----
FillCircleGrad proc near
    pusha
    mov word ptr [c_dy],-60
cg_row:
    mov ax,[c_dy]
    imul ax                     ; ax = dy*dy
    mov bx,3600
    sub bx,ax                   ; bx = r*r - dy*dy
    xor si,si                   ; si = half width (integer sqrt)
cg_sq:
    mov ax,si
    inc ax
    mul ax
    cmp ax,bx
    ja cg_sq_done
    inc si
    jmp cg_sq
cg_sq_done:
    mov ax,[c_dy]
    add ax,60
    shl ax,4
    xor dx,dx
    mov cx,121
    div cx
    add ax,16
    mov di,ax                   ; di = color of this row
    mov ax,160
    sub ax,si                   ; x
    mov bx,[c_dy]
    add bx,80                   ; y
    mov cx,si
    shl cx,1
    inc cx                      ; width
    mov dx,1
    push si
    mov si,di
    call FillRect
    pop si
    inc word ptr [c_dy]
    cmp word ptr [c_dy],60
    jle cg_row
    popa
    ret
FillCircleGrad endp

; ---- load JOKERTV.BIN: 48 palette bytes + 10912 bitmap bytes, in one read ----
LoadJokerTv proc near
    pusha
    mov dx,offset fname6
    mov ax,3D00h                ; open file
    int 21h
    jc ljt_fail
    mov bx,ax                   ; file handle
    mov dx,offset palH          ; palH and jokertv_img sit side by side
    mov cx,10960                ; 48 + 124*88
    mov ah,3Fh
    int 21h
    mov ah,3Eh                  ; close file
    int 21h
    popa
    ret
ljt_fail:
    mov ax,3
    int 10h
    mov dx,offset msgjtv
    mov ah,9
    int 21h
    mov ax,4C01h
    int 21h
LoadJokerTv endp

; ---- load a .BIN file: DX = file name, SI = 576-byte palette buffer,
;      AX = segment that receives the 64000 pixel bytes ----
LoadBin proc near
    pusha
    mov bp,ax                   ; keep the pixel segment
    mov ax,3D00h                ; open file
    int 21h
    jc lb_fail
    mov bx,ax                   ; file handle
    mov dx,si                   ; palette (colors 64..255)
    mov cx,576
    mov ah,3Fh
    int 21h
    push ds
    mov ds,bp                   ; 64000 pixel bytes
    xor dx,dx
    mov cx,64000
    mov ah,3Fh
    int 21h
    pop ds
    mov ah,3Eh                  ; close file
    int 21h
    popa
    ret
lb_fail:
    mov ax,3
    int 10h
    mov dx,offset msgfile
    mov ah,9
    int 21h
    mov ax,4C01h
    int 21h
LoadBin endp

; ---- "AMUSED TO DEATH" title card (any key skips) ----
ShowAmused proc near
    pusha
    mov dx,offset fname3        ; AMUSED.BIN: palette -> palbuf, pixels -> buffer
    mov si,offset palbuf+192
    mov ax,[bufseg]
    call LoadBin
    mov word ptr [drawseg],0A000h
    mov ax,[bufseg]
    call CopyBuf                ; screen is black (faded out) while we draw
    call FadeIn
    mov cx,210                  ; hold about 3 seconds
sa_w:
    call WaitVsync
    mov ah,1
    int 16h
    jz sa_n
    xor ah,ah                   ; a key was pressed: skip the card
    int 16h
    jmp sa_x
sa_n:
    loop sa_w
sa_x:
    call FadeOut
    popa
    ret
ShowAmused endp

; ---- Bruce colors (64..79) for the cutscene ----
UseBrucePal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset palE
    mov di,offset palbuf+192
    mov cx,24
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseBrucePal endp

; ---- Harley colors (80..95) for the cutscene ----
UseHarleyPal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset palF
    mov di,offset palbuf+240
    mov cx,24
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseHarleyPal endp



; ---- Joker portrait colors (96..111) ----
UseJokerPal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset palG
    mov di,offset palbuf+288
    mov cx,24
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseJokerPal endp

; ---- Joker TV colors (112..127) ----
UseJokerTvPal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset palH
    mov di,offset palbuf+336
    mov cx,24
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseJokerTvPal endp

; ---- Batman portrait colors (128..143) ----
UseBatmanPal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset palI
    mov di,offset palbuf+384
    mov cx,24
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseBatmanPal endp


; ---- Equipment screen colors (144..159) ----
UseEquipPal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset palJ
    mov di,offset palbuf+432
    mov cx,24
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseEquipPal endp


; ---- copy the saved palettes into the working palette ----
UseTitlePal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset titlepal
    mov di,offset palbuf+192
    mov cx,288
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseTitlePal endp

UseOptPal proc near
    push ax
    push cx
    push si
    push di
    push es
    push ds
    pop es
    cld
    mov si,offset optpal
    mov di,offset palbuf+192
    mov cx,288
    rep movsw
    pop es
    pop di
    pop si
    pop cx
    pop ax
    ret
UseOptPal endp

DrawTitle proc near
    pusha
    mov ax,[bufseg]
    mov [drawseg],ax
    mov dx,offset fname
    mov si,offset titlepal
    mov ax,[bufseg]
    call LoadBin                ; TITLE.BIN -> title buffer
    call UseTitlePal
    mov al,32
    call SetPal                 ; send the new palette to the screen
    popa
    ret
DrawTitle endp

; ---- slide the buffer from the bottom up to the center ----
SlideTitle proc near
    pusha
    push ds
    push es
    mov bx,[bufseg]
    mov ax,0A000h
    mov es,ax
    mov ds,bx                   ; DS = buffer (source)
    mov bp,200                  ; top row of the picture on screen
sl_f:
    REPT SLIDE_DELAY
    call WaitVsync
    ENDM
    mov ax,200
    sub ax,bp                   ; rows to copy
    mov cx,ax
    shl ax,7
    shl cx,5
    add cx,ax                   ; words = rows * 160
    mov di,bp
    shl di,6
    mov ax,bp
    shl ax,8
    add di,ax                   ; di = bp * 320
    xor si,si
    cld
    rep movsw
    sub bp,SLIDE_STEP
    jns sl_f
    pop es
    pop ds
    popa
    ret
SlideTitle endp

; ============================================================
;  TITLE MENU + OPTION MODE
; ============================================================
BlinkCol proc near
    push ax
    mov ax,[blink]
    and ax,32
    mov word ptr [txt_col],1
    jnz bc_x
    mov word ptr [txt_col],12
bc_x:
    pop ax
    ret
BlinkCol endp

DrawMenu proc near
    pusha
    mov word ptr [txt_sc],1
    mov word ptr [txt_col],3
    cmp byte ptr [menusel],0
    jne mn_a
    call BlinkCol
mn_a:
    mov word ptr [txt_x],120
    mov word ptr [txt_y],173
    mov si,offset sStart
    call DrawStr
    mov word ptr [txt_col],3
    cmp byte ptr [menusel],1
    jne mn_b
    call BlinkCol
mn_b:
    mov word ptr [txt_x],136
    mov word ptr [txt_y],186
    mov si,offset sOption
    call DrawStr
    mov word ptr [txt_col],0    ; marker 1 (black = erase)
    cmp byte ptr [menusel],0
    jne mn_c
    mov word ptr [txt_col],1
mn_c:
    mov word ptr [txt_x],104
    mov word ptr [txt_y],173
    mov al,'>'
    call DrawChar
    mov word ptr [txt_col],0    ; marker 2
    cmp byte ptr [menusel],1
    jne mn_d
    mov word ptr [txt_col],1
mn_d:
    mov word ptr [txt_x],120
    mov word ptr [txt_y],186
    mov al,'>'
    call DrawChar
    popa
    ret
DrawMenu endp

; ---- copy a 64000-byte buffer (segment in AX) to the screen ----
CopyBuf proc near
    push ax
    push cx
    push si
    push di
    push ds
    push es
    mov ds,ax
    mov ax,0A000h
    mov es,ax
    xor si,si
    xor di,di
    mov cx,32000
    cld
    rep movsw
    pop es
    pop ds
    pop di
    pop si
    pop cx
    pop ax
    ret
CopyBuf endp

RestoreTitle proc near
    push ax
    mov ax,[bufseg]
    call CopyBuf
    pop ax
    ret
RestoreTitle endp

; ---- draw value of option BL (0=level 1=music 2=sound) ----
DrawValue proc near
    push ax
    push bx
    push si
    cmp bl,0
    je dv_lvl
    cmp bl,1
    je dv_mus
    mov al,[opt_sound]
    xor ah,ah
    shl ax,1
    mov bx,ax
    mov si,[snd_tab+bx]
    jmp dv_draw
dv_lvl:
    mov al,[opt_level]
    xor ah,ah
    shl ax,1
    mov bx,ax
    mov si,[lvl_tab+bx]
    jmp dv_draw
dv_mus:
    mov al,[opt_music]
    xor ah,ah
    shl ax,1
    mov bx,ax
    mov si,[mus_tab+bx]
dv_draw:
    call DrawStr
    pop si
    pop bx
    pop ax
    ret
DrawValue endp

; ---- option screen (everything redrawn each time) ----
DrawOptionScreen proc near
    pusha
    mov word ptr [drawseg],0A000h
    mov ax,[bufseg2]
    call CopyBuf                ; option background picture
    mov word ptr [txt_sc],2
    mov word ptr [txt_col],13
    mov word ptr [txt_x],72
    mov word ptr [txt_y],6
    mov si,offset sOpTitle
    call DrawStr
    mov word ptr [txt_sc],1

    ; --- CONTROL list ---
    mov word ptr [txt_col],13
    mov word ptr [txt_x],40
    mov word ptr [txt_y],48
    mov si,offset sOpCtrl
    call DrawStr
    xor bx,bx
    mov di,60
op_ctl:
    push bx
    shl bx,2
    mov si,[ctl_tab+bx]         ; action name
    mov dx,[ctl_tab+bx+2]       ; key name
    pop bx
    mov word ptr [txt_col],3
    mov word ptr [txt_x],64
    mov [txt_y],di
    call DrawStr
    mov word ptr [txt_col],1
    mov word ptr [txt_x],150
    mov si,dx
    call DrawStr
    add di,10
    inc bx
    cmp bx,6
    jb op_ctl

    ; --- selectable rows: LEVEL, MUSIC, SOUND MODE ---
    xor bx,bx
op_row:
    mov di,bx
    shl di,1
    mov di,[row_y+di]
    mov word ptr [txt_col],13
    cmp bl,[optsel]
    jne op_ns
    mov word ptr [txt_col],1
    mov word ptr [txt_x],24
    mov [txt_y],di
    mov al,'>'
    call DrawChar
op_ns:
    mov word ptr [txt_x],40
    mov [txt_y],di
    push bx
    shl bx,1
    mov si,[oplab+bx]
    pop bx
    call DrawStr
    mov word ptr [txt_x],150
    call DrawValue
    inc bl
    cmp bl,3
    jb op_row

    ; --- START TO EXIT ---
    mov word ptr [txt_col],13
    cmp byte ptr [optsel],3
    jne op_ex
    mov word ptr [txt_col],1
    mov word ptr [txt_x],92
    mov word ptr [txt_y],160
    mov al,'>'
    call DrawChar
op_ex:
    mov word ptr [txt_x],108
    mov word ptr [txt_y],160
    mov si,offset sOpExit
    call DrawStr
    mov word ptr [txt_col],3    ; hint line
    mov word ptr [txt_x],28
    mov word ptr [txt_y],184
    mov si,offset sOpHint
    call DrawStr
    popa
    ret
DrawOptionScreen endp

; ---- toggle the selected option ----
ChangeOpt proc near
    push ax
    mov al,[optsel]
    cmp al,0
    je co_lvl
    cmp al,1
    je co_mus
    cmp al,2
    je co_snd
    jmp co_end
co_lvl:
    xor byte ptr [opt_level],1
    jmp co_end
co_mus:
    xor byte ptr [opt_music],1
    jmp co_end
co_snd:
    xor byte ptr [opt_sound],1
co_end:
    pop ax
    ret
ChangeOpt endp

; ---- the OPTION MODE screen loop ----
OptionMode proc near
    pusha
    call FadeOut
    call UseOptPal
    mov byte ptr [optsel],0
    call DrawOptionScreen
    call FadeIn
om_key:
    xor ah,ah
    int 16h
    cmp ah,1                    ; ESC
    je om_exit
    cmp ah,48h                  ; UP
    je om_up
    cmp ah,50h                  ; DOWN
    je om_down
    cmp ah,4Bh                  ; LEFT
    je om_change
    cmp ah,4Dh                  ; RIGHT
    je om_change
    cmp al,13
    je om_enter
    cmp al,' '
    je om_enter
    jmp om_key
om_up:
    cmp byte ptr [optsel],0
    je om_wrap
    dec byte ptr [optsel]
    jmp om_redraw
om_wrap:
    mov byte ptr [optsel],3
    jmp om_redraw
om_down:
    inc byte ptr [optsel]
    cmp byte ptr [optsel],4
    jb om_redraw
    mov byte ptr [optsel],0
    jmp om_redraw
om_enter:
    cmp byte ptr [optsel],3
    je om_exit
om_change:
    call ChangeOpt
om_redraw:
    call WaitVsync
    call DrawOptionScreen
    jmp om_key
om_exit:
    call FadeOut
    call UseTitlePal
    call RestoreTitle
    call FadeIn
    popa
    ret
OptionMode endp

; ============================================================
;  CUTSCENE : CONSOLE, MONITOR, PORTRAIT, TEXT
; ============================================================

; ---- Batcave console (background + frames) ----
DrawConsole proc near
    pusha
    RECTF 0,0,320,44,44         ; gradient background (3 bands)
    RECTF 0,44,320,50,4
    RECTF 0,94,320,40,5
    mov word ptr [lp],45        ; dither seams between bands
dcn_dz:
    RECTF [lp],44,2,1,44
    add word ptr [lp],4
    cmp word ptr [lp],320
    jb dcn_dz
    mov word ptr [lp],1
dcn_dz2:
    RECTF [lp],94,2,1,4
    add word ptr [lp],4
    cmp word ptr [lp],320
    jb dcn_dz2

    LAMP 20,8,9                 ; top lights
    LAMP 40,8,10
    LAMP 60,8,9
    LAMP 305,34,10              ; right lights
    LAMP 305,50,9
    LAMP 305,66,9
    LAMP 305,82,10

    RECTF 0,28,78,84,7          ; left vent panel
    BEVEL 0,28,78,84,46,45
    RECTF 1,29,76,1,8
    RIVET 4,31
    RIVET 71,31
    RIVET 4,104
    RIVET 71,104
    mov word ptr [lp],40
dcn_vent:
    RECTF 10,[lp],58,5,45       ; slot shadow
    RECTF 10,[lp],58,3,12
    RECTF 10,[lp],58,1,11       ; slot top lip
    add word ptr [lp],9
    cmp word ptr [lp],112
    jb dcn_vent

    RECTF 88,14,144,112,45      ; monitor drop shadow
    RECTF 90,16,140,108,7       ; monitor frame
    BEVEL 90,16,140,108,46,45
    RECTF 93,19,134,102,8
    BEVEL 93,19,134,102,46,7
    RIVET 93,19
    RIVET 224,19
    RIVET 93,118
    RIVET 224,118
    RECTF 97,25,126,90,45       ; screen inner bezel (sunken)
    RECTF 98,26,124,88,0        ; monitor screen
    RECTF 97,25,126,1,12
    RECTF 97,25,1,90,12

    RECTF 246,24,50,96,11       ; speaker
    BEVEL 246,24,50,96,3,12
    RECTF 252,30,38,40,12
    BEVEL 252,30,38,40,0,11
    mov word ptr [lp],32
dcn_spk:
    RECTF 254,[lp],34,2,11
    add word ptr [lp],4
    cmp word ptr [lp],68
    jb dcn_spk
    mov word ptr [lp],33        ; second pass: perforation dots
dcn_spk2:
    RECTF 256,[lp],30,1,3
    add word ptr [lp],4
    cmp word ptr [lp],68
    jb dcn_spk2
    RECTF 262,80,18,18,12
    BEVEL 262,80,18,18,0,11
    RECTF 264,84,14,1,11
    RECTF 264,88,14,1,11
    RECTF 264,92,14,1,11
    RECTF 264,104,3,3,38
    RECTF 275,104,3,3,38
    RECTF 265,104,1,1,47
    RECTF 276,104,1,1,47
    RIVET 249,27
    RIVET 290,27
    RIVET 249,113
    RIVET 290,113

    RECTF 0,134,320,2,6         ; separator lines
    RECTF 0,134,320,1,47
    RECTF 0,138,320,2,5
    RECTF 6,142,78,58,11        ; portrait frame
    BEVEL 6,142,78,58,3,12
    RECTF 8,144,74,55,0
    BEVEL 8,144,74,55,12,11
    RECTF 84,146,230,52,6       ; text box
    BEVEL 84,146,230,52,47,5
    RECTF 86,148,226,48,0
    BEVEL 86,148,226,48,12,6
    RECTF 0,142,4,58,11         ; side panels
    BEVEL 0,142,4,58,3,12
    RECTF 316,142,4,58,11
    BEVEL 316,142,4,58,3,12
    RIVET 96,139
    RIVET 220,139
    popa
    ret
DrawConsole endp

; ---- monitor content: AL = M_xxx ----
DrawMonitor proc near
    pusha
    cmp al,M_BLACK
    je dm_black
    cmp al,M_HARLEY
    je dm_harley
    cmp al,M_JOKER
    je dm_joker
    cmp al,M_PARK
    je dm_park
    cmp al,M_PARKH
    je dm_parkh
    cmp al,M_EQUIP
    je dm_equip
    call DrawStatic
    jmp dm_end
dm_black:
    RECTF 98,26,124,88,0
    jmp dm_end
dm_harley:
    RECTF 98,26,124,88,0
    call DrawHarley
    jmp dm_end
dm_joker:
    call DrawJoker
    jmp dm_end
dm_park:
    call DrawPark
    jmp dm_end
dm_parkh:
    call DrawPark
    call DrawHarleySmall        ; was: call DrawHarley
    jmp dm_end
dm_equip:
    call DrawEquip
    jmp dm_end
dm_end:
    popa
    ret
DrawMonitor endp

; ---- Harley on the monitor (right side) ----
; ---- Harley on the monitor, big (scaled 5/3 -> 123x70) ----
DrawHarley proc near
    pusha
    push es
    RECTF 98,26,124,88,0        ; clear the screen black first
    mov ax,0A000h
    mov es,ax
    cld
    xor bx,bx                   ; bx = dest row 0..69
dh_row:
    mov ax,bx
    mov cx,3
    mul cx
    mov cx,5
    xor dx,dx
    div cx                      ; ax = source row = row*3/5
    mov cx,74
    mul cx
    add ax,offset harley_img
    mov si,ax                   ; si = start of source row
    mov ax,bx
    add ax,35                   ; screen y (centered in monitor)
    mov di,ax
    shl di,6
    shl ax,8
    add di,ax
    add di,98                   ; di = y*320 + 98
    xor bp,bp                   ; bp = dest col 0..122
dh_col:
    mov ax,bp
    mov cx,3
    mul cx
    mov cx,5
    xor dx,dx
    div cx                      ; ax = source col
    push si
    add si,ax
    mov al,[si]
    pop si
    stosb
    inc bp
    cmp bp,123
    jb dh_col
    inc bx
    cmp bx,70
    jb dh_row
    pop es
    popa
    ret
DrawHarley endp

; ---- Harley on the monitor, small corner copy (for the park scene) ----
DrawHarleySmall proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    mov si,offset harley_img
    mov di,72*320+146
    mov dx,42
    cld
dhs_row:
    mov cx,74
    rep movsb
    add di,320-74
    dec dx
    jnz dhs_row
    pop es
    popa
    ret
DrawHarleySmall endp
; ---- Joker under the spotlight ----
; ---- Joker under the spotlight (bitmap 124x88 -> monitor at 98,26) ----
DrawJoker proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    mov si,offset jokertv_img
    mov di,26*320+98
    mov dx,88
    cld
dj_row:
    mov cx,124
    rep movsb
    add di,320-124
    dec dx
    jnz dj_row
    pop es
    popa
    ret
DrawJoker endp

; ---- Equipment screen (bitmap 124x88 -> monitor at 98,26) ----
DrawEquip proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    mov si,offset equip_img
    mov di,26*320+98
    mov dx,88
    cld
de_row:
    mov cx,124
    rep movsb
    add di,320-124
    dec dx
    jnz de_row
    pop es
    popa
    ret
DrawEquip endp

; ---- amusement park silhouette ----
DrawPark proc near
    pusha
    RECTF 98,26,124,22,34       ; red sky bands
    RECTF 98,48,124,22,35
    RECTF 98,70,124,22,36
    RECTF 98,92,124,22,37
    TRIANG 150,54,34,1,0        ; circus tent
    RECTF 128,86,44,22,0
    RECTF 178,64,2,30,0         ; carousel
    TRIANG 179,56,10,0,0
    RECTF 168,88,24,12,0
    TRIANG 112,58,40,2,0        ; roller coaster
    RECTF 100,94,40,2,0
    TRIANG 205,66,32,2,0
    RECTF 190,32,9,9,38         ; moon glow
    RECTF 191,31,7,11,38
    RECTF 192,33,5,7,3
    RECTF 98,100,124,14,0       ; ground
    RECTF 98,98,124,2,38        ; fence rail
    mov word ptr [lp],100
dp_fence:
    RECTF [lp],92,2,18,38
    add word ptr [lp],6
    cmp word ptr [lp],220
    jb dp_fence
    popa
    ret
DrawPark endp

; ---- TV static noise inside the monitor ----
DrawStatic proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    cld
    mov di,26*320+98
    mov dx,88
st_row:
    mov cx,62
st_px:
    call Rand
    mov si,ax
    mov bx,si
    shr bx,6
    and bx,3
    mov al,[noise_tab+bx]
    stosb
    mov bx,si
    shr bx,12
    and bx,3
    mov al,[noise_tab+bx]
    stosb
    loop st_px
    add di,320-124
    dec dx
    jnz st_row
    pop es
    popa
    ret
DrawStatic endp

; ---- portrait + name label: AL = S_xxx (0 = empty box) ----
DrawPortrait proc near
    pusha
    or al,al
    jnz dp_some
    RECTF 8,144,74,55,0
    jmp dp_x
dp_some:
    mov [spk],al
    cmp al,S_ALFRED
    je dp_alfred
    cmp al,S_BRUCE
    je dp_bruce
    cmp al,S_HARLEY
    je dp_harley
    cmp al,S_JOKER
    je dp_joker
    jmp dp_batman

dp_alfred:
    call DrawAlfredImg          ; Alfred sprite (ALFRED.INC)
    jmp dp_label
dp_bruce:
    call DrawBruceImg           ; Bruce sprite (BRUCE.INC)
    jmp dp_label
dp_harley:
    call DrawHarleyImg          ; Harley sprite (HARLEY.INC)
    jmp dp_label
dp_joker:
    call DrawJokerImg           ; Joker sprite (JOKER.INC)
    jmp dp_label
dp_batman:
    call DrawBatmanImg          ; Batman sprite (BATPORT.INC)
    jmp dp_label

dp_label:
    RECTF 8,186,74,12,1         ; white name strip
    mov al,[spk]
    dec al
    xor ah,ah
    shl ax,2
    mov bx,ax
    mov si,[spk_tab+bx]
    mov ax,[spk_tab+bx+2]
    mov [txt_x],ax
    mov word ptr [txt_y],188
    mov word ptr [txt_sc],1
    mov word ptr [txt_col],0
    call DrawStr
dp_x:
    popa
    ret
DrawPortrait endp

; ---- Alfred bitmap 74x42 -> portrait box at (8,144) ----
DrawAlfredImg proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    mov si,offset alf_img
    mov di,144*320+8
    mov dx,42
    cld
dai_row:
    mov cx,74
    rep movsb
    add di,320-74
    dec dx
    jnz dai_row
    pop es
    popa
    ret
DrawAlfredImg endp

; ---- Bruce bitmap 74x42 -> portrait box at (8,144) ----
DrawBruceImg proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    mov si,offset bruce_img
    mov di,144*320+8
    mov dx,42
    cld
dbi_row:
    mov cx,74
    rep movsb
    add di,320-74
    dec dx
    jnz dbi_row
    pop es
    popa
    ret
DrawBruceImg endp

; ---- Harley bitmap 74x42 -> portrait box at (8,144) ----
DrawHarleyImg proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    mov si,offset harley_img
    mov di,144*320+8
    mov dx,42
    cld
dhi_row:
    mov cx,74
    rep movsb
    add di,320-74
    dec dx
    jnz dhi_row
    pop es
    popa
    ret
DrawHarleyImg endp

; ---- Joker bitmap 74x42 -> portrait box at (8,144) ----
DrawJokerImg proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    mov si,offset joker_img
    mov di,144*320+8
    mov dx,42
    cld
dji_row:
    mov cx,74
    rep movsb
    add di,320-74
    dec dx
    jnz dji_row
    pop es
    popa
    ret
DrawJokerImg endp



; ---- Batman bitmap 74x42 -> portrait box at (8,144) ----
DrawBatmanImg proc near
    pusha
    push es
    mov ax,0A000h
    mov es,ax
    mov si,offset batman_img
    mov di,144*320+8
    mov dx,42
    cld
dbm_row:
    mov cx,74
    rep movsb
    add di,320-74
    dec dx
    jnz dbm_row
    pop es
    popa
    ret
DrawBatmanImg endp

; ---- typewriter text: BX = line 1, DX = line 2 ----
TypeLines proc near
    pusha
    mov byte ptr [fastf],0
    mov word ptr [txt_sc],1
    mov word ptr [txt_col],13
    mov word ptr [txt_x],94
    mov word ptr [txt_y],158
    mov si,bx
    call TypeOne
    cmp byte ptr [skipf],0
    jne tl_x
    cmp byte ptr [jumpf],0
    jne tl_x
    mov word ptr [txt_x],94
    mov word ptr [txt_y],174
    mov si,dx
    call TypeOne
tl_x:
    popa
    ret
TypeLines endp

; SI = string
TypeOne proc near
to_l:
    mov al,[si]
    or al,al
    jz to_e
    call DrawChar
    inc si
    cmp byte ptr [fastf],0
    jne to_l
    call WaitVsync
    call WaitVsync
    call PollKey                ; ENTER / ESC stop the typing at once
    cmp byte ptr [skipf],0
    jne to_e
    cmp byte ptr [jumpf],0
    jne to_e
    jmp to_l
to_e:
    ret
TypeOne endp

; ---- read the keyboard without waiting (cutscene) ----
; ENTER -> jumpf=1 (only while canjmp=1), ESC -> skipf=1, other keys ignored.
; The whole key buffer is emptied, so one press can never act twice.
PollKey proc near
    push ax
pk_next:
    mov ah,1
    int 16h
    jz pk_x
    xor ah,ah
    int 16h
    cmp ah,1                    ; ESC
    je pk_esc
    cmp al,13                   ; ENTER
    jne pk_next
    cmp byte ptr [canjmp],0
    je pk_next
    mov byte ptr [jumpf],1
    jmp pk_next
pk_esc:
    mov byte ptr [skipf],1
    jmp pk_next
pk_x:
    pop ax
    ret
PollKey endp

; ---- throw away every waiting key press ----
FlushKeys proc near
    push ax
fk_l:
    mov ah,1
    int 16h
    jz fk_x
    xor ah,ah
    int 16h
    jmp fk_l
fk_x:
    pop ax
    ret
FlushKeys endp

; ---- pause after a finished dialogue page (ENTER / ESC end it early) ----
PageDelay proc near
    push cx
    mov cx,AUTO_DELAY
pd_l:
    call WaitVsync
    call PollKey
    cmp byte ptr [skipf],0
    jne pd_x
    cmp byte ptr [jumpf],0
    jne pd_x
    loop pd_l
pd_x:
    pop cx
    ret
PageDelay endp

; ---- timed page: CX = frames (animates the static) ----
AutoWait proc near
    push ax
aw_l:
    cmp byte ptr [curmon],M_STATIC
    jne aw_ns
    call DrawStatic
aw_ns:
    call WaitVsync
    call PollKey
    cmp byte ptr [skipf],0
    jne aw_x
    cmp byte ptr [jumpf],0
    jne aw_x
    loop aw_l
aw_x:
    pop ax
    ret
AutoWait endp

    INCLUDE SELECT.INC      ; hero + enemy selection menus, Robin skin
END start