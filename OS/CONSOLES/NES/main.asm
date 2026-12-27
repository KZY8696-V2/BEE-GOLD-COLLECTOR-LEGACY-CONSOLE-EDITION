; ============================================================================
; BEE GOLD COLLECTOR LEGACY CONSOLE EDITION - VERSION: 1.0LCE-NES
; Target: Nintendo Entertainment System (iNES Mapper 0 - NROM)
; Assembler: ca65 / ld65
; ============================================================================

.segment "HEADER"
  .byte "NES", $1A        ; iNES magic
  .byte $02              ; 2 x 16KB PRG-ROM
  .byte $01              ; 1 x 8KB CHR-ROM
  .byte $01              ; Vertical mirroring, Mapper 0
  .byte $00
  .byte $00, $00, $00, $00, $00, $00, $00

; ----------------------------------------------------------------------------
; ZEROPAGE VARIABLES ($00-$FF)
; ----------------------------------------------------------------------------
.segment "ZEROPAGE"
game_state:      .res 1  ; 0=Boot/License, 1=Main Menu, 2=Playing, 3=Paused, 4=GameOver
game_mode:       .res 1  ; 0=Normal (15.0s), 1=BeeRace (17.5s, 2P auto)
pause_sel:       .res 1  ; 0=Resume, 1=Main Menu
menu_sel:        .res 1  ; 0=Normal Mode, 1=BeeRace Mode

pad1:            .res 1
pad1_prev:       .res 1
pad1_new:        .res 1
pad2:            .res 1
pad2_prev:       .res 1
pad2_new:        .res 1

rng_seed:        .res 2
p1_is_p1:        .res 1  ; 1 if Bee1=P1, 0 if Bee1=P2 (randomized on BeeRace start)
bee1_pattern:    .res 1  ; 0 = Yellow-Black, 1 = Black-Yellow
bee2_pattern:    .res 1  ; 1 = Black-Yellow, 0 = Yellow-Black

bee1_x:          .res 1
bee1_y:          .res 1
bee1_alive:      .res 1
bee1_lives:      .res 1
bee1_life_meter: .res 1  ; fills up to 5 -> grants +2 lives

bee2_x:          .res 1
bee2_y:          .res 1
bee2_alive:      .res 1
bee2_lives:      .res 1
bee2_life_meter: .res 1

timer_ticks:     .res 2  ; NTSC 60Hz ticks (15.0s = 900, 17.5s = 1050)
anim_tick:       .res 1
scroll_drift:    .res 1
temp1:           .res 1
temp2:           .res 1
temp3:           .res 1

; Score fields (16-bit little endian)
cur_score_lo:    .res 1
cur_score_hi:    .res 1
high_score_lo:   .res 1
high_score_hi:   .res 1
alltime_lo:      .res 1  ; Never reset on death or mode change
alltime_hi:      .res 1

; Entities (4 items, 4 flies)
item_active:     .res 4
item_x:          .res 4
item_y:          .res 4
item_type:       .res 4  ; 0=Bronze(15), 1=Silver(25), 2=Gold(50), 3=Ingot(75), 4=Diamond(100)

fly_active:      .res 4
fly_x:           .res 4
fly_y:           .res 4
fly_spd:         .res 4

; ----------------------------------------------------------------------------
; OAM BUFFER ($0200-$02FF)
; ----------------------------------------------------------------------------
.segment "OAM"
oam_buf:         .res 256

; ----------------------------------------------------------------------------
; PRG-ROM CODE
; ----------------------------------------------------------------------------
.segment "CODE"

; Patchable license slots (12 chars each, space-padded)
; Replace bytes directly in ROM/IPS patcher to set Patcher Name and User Name.
PATCH_AUTHOR_SLOT:
  .byte "PATCHER:NONE"
PATCH_USER_SLOT:
  .byte "USER:NONE   "

STR_ORIGINAL_COPY:
  .byte "ORIGINAL COPY"
STR_KGAMER:
  .byte "KGAMER GAMES"
STR_TITLE:
  .byte "BEE GOLD COLLECTOR LEGACY CONSOLE EDITION"
STR_VER_NES:
  .byte "VER 1.0LCE-NES"
STR_DESEN_YB:
  .byte "DESEN: SARI-SIYAH"
STR_DESEN_BY:
  .byte "DESEN: SIYAH-SARI"

RESET:
  sei
  cld
  ldx #$40
  stx $4017
  ldx #$FF
  txs
  inx
  stx $2000
  stx $2001

@wb1:
  bit $2002
  bpl @wb1

  lda #$00
@clrmem:
  sta $0000, x
  sta $0100, x
  sta $0300, x
  sta $0400, x
  sta $0500, x
  sta $0600, x
  sta $0700, x
  inx
  bne @clrmem

  jsr HideAllSprites

@wb2:
  bit $2002
  bpl @wb2

  ; Initialize persistent All-Time Score & High Score once on power-up
  lda #$00
  sta alltime_lo
  sta alltime_hi
  sta high_score_lo
  sta high_score_hi
  lda #$A7
  sta rng_seed
  lda #$5D
  sta rng_seed+1

  lda #$00
  sta game_state
  jsr LoadPalettes
  jsr DrawBootScreen

  lda #%10001000
  sta $2000
  lda #%00011110
  sta $2001

MainLoop:
  jmp MainLoop

; ----------------------------------------------------------------------------
; NMI HANDLER (60Hz Frame Update)
; ----------------------------------------------------------------------------
NMI:
  pha
  txa
  pha
  tya
  pha

  ; DMA OAM
  lda #$00
  sta $2003
  lda #>oam_buf
  sta $4014

  inc anim_tick
  jsr NextRNG
  jsr ReadControllers

  lda game_state
  cmp #$00
  beq @do_boot
  cmp #$01
  beq @do_menu
  cmp #$02
  beq @do_play
  cmp #$03
  beq @do_pause
  jmp @do_gameover

@do_boot:
  lda pad1_new
  and #%00010000 ; Start button
  beq @nmi_end
  lda #$01
  sta game_state
  jsr DrawMainMenu
  jmp @nmi_end

@do_menu:
  lda pad1_new
  and #%00100000 ; Select toggles mode
  beq @chk_start
  lda game_mode
  eor #$01
  sta game_mode
  jsr DrawMainMenu
@chk_start:
  lda pad1_new
  and #%00010000 ; Start begins game
  beq @nmi_end
  jsr StartNewGame
  jmp @nmi_end

@do_play:
  lda pad1_new
  and #%00010000 ; Start toggles Pause Menu
  beq @run_world
  lda #$03
  sta game_state
  jsr DrawPauseOverlay
  jmp @nmi_end

@run_world:
  jsr UpdateTimer
  jsr UpdateBees
  jsr UpdateItems
  jsr UpdateFlies
  jsr CheckCollisions
  jsr RenderSprites
  jmp @nmi_end

@do_pause:
  lda pad1_new
  and #%00100000 ; Select switches Resume (0) / Main Menu (1)
  beq @chk_pause_start
  lda pause_sel
  eor #$01
  sta pause_sel
  jsr DrawPauseOverlay
@chk_pause_start:
  lda pad1_new
  and #%00010000 ; Start confirms selection
  beq @nmi_end
  lda pause_sel
  beq @resume_game
  lda #$01
  sta game_state
  jsr HideAllSprites
  jsr DrawMainMenu
  jmp @nmi_end
@resume_game:
  lda #$02
  sta game_state
  jsr ClearPauseOverlay
  jmp @nmi_end

@do_gameover:
  lda pad1_new
  and #%00010000
  beq @nmi_end
  lda #$01
  sta game_state
  jsr HideAllSprites
  jsr DrawMainMenu

@nmi_end:
  lda #$00
  sta $2005
  sta $2005
  pla
  tay
  pla
  tax
  pla
  rti

; ----------------------------------------------------------------------------
; GAME LOGIC SUBROUTINES
; ----------------------------------------------------------------------------
StartNewGame:
  lda #$02
  sta game_state
  lda #$00
  sta cur_score_lo
  sta cur_score_hi
  sta scroll_drift
  sta bee1_life_meter
  sta bee2_life_meter

  ; Starting lives = 3
  lda #$03
  sta bee1_lives
  lda #$01
  sta bee1_alive
  lda #64
  sta bee1_x
  lda #100
  sta bee1_y

  ; Timer: Normal = 15.0s (900 ticks @ 60Hz), BeeRace = 17.5s (1050 ticks)
  lda game_mode
  bne @init_beerace

  ; Normal mode: single player
  lda #$00
  sta bee2_alive
  lda #<900
  sta timer_ticks
  lda #>900
  sta timer_ticks+1
  jmp @spawn_init

@init_beerace:
  ; Auto 2-player, random P1/P2 assignment, Yellow-Black vs Black-Yellow patterns
  lda #$01
  sta bee2_alive
  lda #$03
  sta bee2_lives
  lda #64
  sta bee1_x
  lda #76
  sta bee1_y
  lda #64
  sta bee2_x
  lda #148
  sta bee2_y

  jsr NextRNG
  and #$01
  sta p1_is_p1

  jsr NextRNG
  and #$01
  sta bee1_pattern
  eor #$01
  sta bee2_pattern

  lda #<1050
  sta timer_ticks
  lda #>1050
  sta timer_ticks+1

@spawn_init:
  jsr InitEntities
  jsr DrawHudScreen
  rts

InitEntities:
  ldx #$03
@loop:
  lda #$01
  sta item_active, x
  sta fly_active, x
  jsr SpawnSingleItem
  jsr SpawnSingleFly
  dex
  bpl @loop
  rts

SpawnSingleItem:
  ; X = item index (0..3)
  jsr NextRNG
  and #$7F
  clc
  adc #110
  sta item_x, x
  jsr NextRNG
  and #$7F
  clc
  adc #44
  sta item_y, x

  ; Rare drop roll (0..99):
  ; 0..1 -> Diamond (100), 2..6 -> Ingot (75), 7..29 -> Gold (50), 30..59 -> Silver (25), 60..99 -> Bronze (15)
  jsr NextRNG
  sta temp1
  lda #$00
@mod100:
  cmp #100
  bcc @got_roll
  sec
  sbc #100
  jmp @mod100
@got_roll:
  cmp #2
  bcc @set_dia
  cmp #7
  bcc @set_ing
  cmp #30
  bcc @set_gld
  cmp #60
  bcc @set_slv
  lda #$00 ; Bronze
  jmp @store_type
@set_dia:
  lda #$04
  jmp @store_type
@set_ing:
  lda #$03
  jmp @store_type
@set_gld:
  lda #$02
  jmp @store_type
@set_slv:
  lda #$01
@store_type:
  sta item_type, x
  rts

SpawnSingleFly:
  ; X = fly index (0..3)
  jsr NextRNG
  and #$7F
  clc
  adc #120
  sta fly_x, x
  jsr NextRNG
  and #$7F
  clc
  adc #40
  sta fly_y, x
  jsr NextRNG
  and #$01
  clc
  adc #$01
  sta fly_spd, x
  rts

UpdateTimer:
  lda timer_ticks
  bne @dec_lo
  lda timer_ticks+1
  beq @time_up
  dec timer_ticks+1
@dec_lo:
  dec timer_ticks
  rts
@time_up:
  lda #$04
  sta game_state
  jsr DrawGameOverScreen
  rts

UpdateBees:
  ; Slight forward drift across screen while keeping movement strictly inside [16..232, 32..216]
  lda anim_tick
  and #$03
  bne @move_p1
  inc scroll_drift

@move_p1:
  lda bee1_alive
  beq @chk_bee2

  ; Choose pad for Bee1 (if BeeRace and p1_is_p1==0, Bee1 uses pad2)
  lda game_mode
  beq @use_pad1_b1
  lda p1_is_p1
  bne @use_pad1_b1
  lda pad2
  jmp @apply_b1
@use_pad1_b1:
  lda pad1
@apply_b1:
  sta temp1

  ; Slight forward drift (+1 every 4 frames)
  lda anim_tick
  and #$03
  bne @dpad_b1
  inc bee1_x
@dpad_b1:
  lda temp1
  and #%00001000 ; Up
  beq @b1_down
  dec bee1_y
  dec bee1_y
@b1_down:
  lda temp1
  and #%00000100 ; Down
  beq @b1_left
  inc bee1_y
  inc bee1_y
@b1_left:
  lda temp1
  and #%00000010 ; Left
  beq @b1_right
  dec bee1_x
  dec bee1_x
@b1_right:
  lda temp1
  and #%00000001 ; Right
  beq @clamp_b1
  inc bee1_x
  inc bee1_x

@clamp_b1:
  lda bee1_x
  cmp #16
  bcs @b1_xmax
  lda #16
@b1_xmax:
  cmp #232
  bcc @b1_xok
  lda #232
@b1_xok:
  sta bee1_x

  lda bee1_y
  cmp #36
  bcs @b1_ymax
  lda #36
@b1_ymax:
  cmp #216
  bcc @b1_yok
  lda #216
@b1_yok:
  sta bee1_y

@chk_bee2:
  lda bee2_alive
  beq @bees_done

  lda p1_is_p1
  bne @use_pad2_b2
  lda pad1
  jmp @apply_b2
@use_pad2_b2:
  lda pad2
@apply_b2:
  sta temp1

  lda anim_tick
  and #$03
  bne @dpad_b2
  inc bee2_x
@dpad_b2:
  lda temp1
  and #%00001000
  beq @b2_down
  dec bee2_y
  dec bee2_y
@b2_down:
  lda temp1
  and #%00000100
  beq @b2_left
  inc bee2_y
  inc bee2_y
@b2_left:
  lda temp1
  and #%00000010
  beq @b2_right
  dec bee2_x
  dec bee2_x
@b2_right:
  lda temp1
  and #%00000001
  beq @clamp_b2
  inc bee2_x
  inc bee2_x

@clamp_b2:
  lda bee2_x
  cmp #16
  bcs @b2_xmax
  lda #16
@b2_xmax:
  cmp #232
  bcc @b2_xok
  lda #232
@b2_xok:
  sta bee2_x

  lda bee2_y
  cmp #36
  bcs @b2_ymax
  lda #36
@b2_ymax:
  cmp #216
  bcc @b2_yok
  lda #216
@b2_yok:
  sta bee2_y

@bees_done:
  rts

UpdateItems:
  ldx #$03
@loop:
  lda item_active, x
  beq @next
  dec item_x, x
  lda item_x, x
  cmp #12
  bcs @next
  jsr SpawnSingleItem
@next:
  dex
  bpl @loop
  rts

UpdateFlies:
  ldx #$03
@loop:
  lda fly_active, x
  beq @next
  lda fly_x, x
  sec
  sbc fly_spd, x
  sta fly_x, x
  ; Gentle sine-like vertical weave
  lda anim_tick
  lsr
  clc
  adc fly_y, x
  and #$01
  beq @no_wv
  inc fly_y, x
@no_wv:
  lda fly_x, x
  cmp #12
  bcs @next
  jsr SpawnSingleFly
@next:
  dex
  bpl @loop
  rts

CheckCollisions:
  ; Check Bee1 vs Items & Flies
  lda bee1_alive
  beq @chk_b2_col
  lda bee1_x
  sta temp2
  lda bee1_y
  sta temp3
  ldx #$03
@i_loop1:
  lda item_x, x
  sec
  sbc temp2
  clc
  adc #8
  cmp #16
  bcs @i_next1
  lda item_y, x
  sec
  sbc temp3
  clc
  adc #8
  cmp #16
  bcs @i_next1
  jsr AwardItemScore
  jsr SpawnSingleItem
@i_next1:
  dex
  bpl @i_loop1

  ldx #$03
@f_loop1:
  lda fly_x, x
  sec
  sbc temp2
  clc
  adc #8
  cmp #16
  bcs @f_next1
  lda fly_y, x
  sec
  sbc temp3
  clc
  adc #8
  cmp #16
  bcs @f_next1
  jsr DamageBee1
  jsr SpawnSingleFly
@f_next1:
  dex
  bpl @f_loop1

@chk_b2_col:
  lda bee2_alive
  beq @col_done
  lda bee2_x
  sta temp2
  lda bee2_y
  sta temp3
  ldx #$03
@i_loop2:
  lda item_x, x
  sec
  sbc temp2
  clc
  adc #8
  cmp #16
  bcs @i_next2
  lda item_y, x
  sec
  sbc temp3
  clc
  adc #8
  cmp #16
  bcs @i_next2
  jsr AwardItemScore
  jsr SpawnSingleItem
@i_next2:
  dex
  bpl @i_loop2

  ldx #$03
@f_loop2:
  lda fly_x, x
  sec
  sbc temp2
  clc
  adc #8
  cmp #16
  bcs @f_next2
  lda fly_y, x
  sec
  sbc temp3
  clc
  adc #8
  cmp #16
  bcs @f_next2
  jsr DamageBee2
  jsr SpawnSingleFly
@f_next2:
  dex
  bpl @f_loop2

@col_done:
  rts

AwardItemScore:
  ; item_type in X: 0->15, 1->25, 2->50, 3->75, 4->100
  ldy item_type, x
  lda ItemPointsLo, y
  sta temp1
  jsr AddPoints

  ; Every item collected advances life meter; when full (5), stack +2 lives
  inc bee1_life_meter
  lda bee1_life_meter
  cmp #5
  bcc @done
  lda #$00
  sta bee1_life_meter
  lda bee1_lives
  clc
  adc #$02
  sta bee1_lives
  lda bee2_alive
  beq @done
  lda bee2_lives
  clc
  adc #$02
  sta bee2_lives
@done:
  rts

AddPoints:
  ; Add temp1 (8-bit score delta) to current score, high score, and persistent all-time score
  lda cur_score_lo
  clc
  adc temp1
  sta cur_score_lo
  lda cur_score_hi
  adc #$00
  sta cur_score_hi

  lda alltime_lo
  clc
  adc temp1
  sta alltime_lo
  lda alltime_hi
  adc #$00
  sta alltime_hi

  lda cur_score_hi
  cmp high_score_hi
  bcc @ret
  bne @set_hs
  lda cur_score_lo
  cmp high_score_lo
  bcc @ret
@set_hs:
  lda cur_score_lo
  sta high_score_lo
  lda cur_score_hi
  sta high_score_hi
@ret:
  rts

DamageBee1:
  dec bee1_lives
  bne @ret1
  lda #$00
  sta bee1_alive
  ; In BeeRace, first to die loses immediately
  lda game_mode
  beq @chk_all_dead1
  lda #$04
  sta game_state
  jsr DrawGameOverScreen
  rts
@chk_all_dead1:
  lda bee2_alive
  bne @ret1
  lda #$04
  sta game_state
  jsr DrawGameOverScreen
@ret1:
  rts

DamageBee2:
  dec bee2_lives
  bne @ret2
  lda #$00
  sta bee2_alive
  lda game_mode
  beq @chk_all_dead2
  lda #$04
  sta game_state
  jsr DrawGameOverScreen
  rts
@chk_all_dead2:
  lda bee1_alive
  bne @ret2
  lda #$04
  sta game_state
  jsr DrawGameOverScreen
@ret2:
  rts

; ----------------------------------------------------------------------------
; SPRITE RENDERING (Cute Cartoon Pixel-Art Bee + Housefly + Loot)
; ----------------------------------------------------------------------------
RenderSprites:
  jsr HideAllSprites
  ldy #$00 ; OAM byte offset

  ; Bee 1 (uses pattern bee1_pattern: 0=Yellow-Black, 1=Black-Yellow)
  lda bee1_alive
  beq @render_b2
  lda bee1_x
  sta temp2
  lda bee1_y
  sta temp3
  lda bee1_pattern
  jsr WriteBeeToOAM

@render_b2:
  lda bee2_alive
  beq @render_items
  lda bee2_x
  sta temp2
  lda bee2_y
  sta temp3
  lda bee2_pattern
  jsr WriteBeeToOAM

@render_items:
  ldx #$03
@iloop:
  lda item_active, x
  beq @inext
  lda item_y, x
  sta oam_buf, y
  lda item_type, x
  clc
  adc #$10       ; Tiles $10-$14 = Bronze/Silver/Gold/Ingot/Diamond
  sta oam_buf+1, y
  lda #$02       ; Palette 2 (Gold/Cyan)
  sta oam_buf+2, y
  lda item_x, x
  sta oam_buf+3, y
  iny
  iny
  iny
  iny
@inext:
  dex
  bpl @iloop

@render_flies:
  ldx #$03
@floop:
  lda fly_active, x
  beq @fnext
  lda fly_y, x
  sta oam_buf, y
  lda #$15       ; Tile $15 = Housefly pixel-art
  sta oam_buf+1, y
  lda #$03       ; Palette 3
  sta oam_buf+2, y
  lda fly_x, x
  sta oam_buf+3, y
  iny
  iny
  iny
  iny
@fnext:
  dex
  bpl @floop

  rts

; Writes 4-tile cute cartoon bee (wings+antennae, striped body+eyes, stinger+legs)
; Input: temp2=X, temp3=Y, A=pattern (0: Yellow-Black, 1: Black-Yellow), Y=OAM offset
WriteBeeToOAM:
  clc
  adc #$00       ; Palette 0 = Yellow-Black, Palette 1 = Black-Yellow
  sta temp1

  ; Wing / Antennae top-left (Y-8, X)
  lda temp3
  sec
  sbc #$08
  sta oam_buf, y
  lda #$01       ; Wing/Antennae tile
  sta oam_buf+1, y
  lda temp1
  sta oam_buf+2, y
  lda temp2
  sta oam_buf+3, y
  iny
  iny
  iny
  iny

  ; Wing top-right (Y-8, X+8)
  lda temp3
  sec
  sbc #$08
  sta oam_buf, y
  lda #$02
  sta oam_buf+1, y
  lda temp1
  sta oam_buf+2, y
  lda temp2
  clc
  adc #$08
  sta oam_buf+3, y
  iny
  iny
  iny
  iny

  ; Body + Eyes + Stripes + Legs (Y, X)
  lda temp3
  sta oam_buf, y
  lda #$03       ; Body/Face/Stripes/Legs tile
  sta oam_buf+1, y
  lda temp1
  sta oam_buf+2, y
  lda temp2
  sta oam_buf+3, y
  iny
  iny
  iny
  iny

  ; Stinger + Rear tail (Y, X+8)
  lda temp3
  sta oam_buf, y
  lda #$04       ; Stinger/Tail tile
  sta oam_buf+1, y
  lda temp1
  sta oam_buf+2, y
  lda temp2
  clc
  adc #$08
  sta oam_buf+3, y
  iny
  iny
  iny
  iny
  rts

HideAllSprites:
  ldx #$00
  lda #$FE
@hloop:
  sta oam_buf, x
  inx
  inx
  inx
  inx
  bne @hloop
  rts

; ----------------------------------------------------------------------------
; PPU SCREENS & PALETTES
; ----------------------------------------------------------------------------
LoadPalettes:
  lda $2002
  lda #$3F
  sta $2006
  lda #$00
  sta $2006
  ldx #$00
@ploop:
  lda PaletteTable, x
  sta $2007
  inx
  cpx #32
  bne @ploop
  rts

DrawBootScreen:
  jsr ClearNametable
  ; Row 4: ORIGINAL COPY
  ldx #4
  ldy #9
  jsr SetPPUAddr
  ldx #$00
@b1:
  lda STR_ORIGINAL_COPY, x
  sta $2007
  inx
  cpx #13
  bne @b1

  ; Row 7: KGAMER GAMES
  ldx #7
  ldy #10
  jsr SetPPUAddr
  ldx #$00
@b2:
  lda STR_KGAMER, x
  sta $2007
  inx
  cpx #12
  bne @b2

  ; Row 10: Patcher Name Slot
  ldx #10
  ldy #10
  jsr SetPPUAddr
  ldx #$00
@b3:
  lda PATCH_AUTHOR_SLOT, x
  sta $2007
  inx
  cpx #12
  bne @b3

  ; Row 12: User License Slot
  ldx #12
  ldy #10
  jsr SetPPUAddr
  ldx #$00
@b4:
  lda PATCH_USER_SLOT, x
  sta $2007
  inx
  cpx #12
  bne @b4

  ; Row 15: Version 1.0LCE-NES
  ldx #15
  ldy #9
  jsr SetPPUAddr
  ldx #$00
@b5:
  lda STR_VER_NES, x
  sta $2007
  inx
  cpx #14
  bne @b5
  rts

DrawMainMenu:
  jsr ClearNametable
  ; Top corner: KGAMER GAMES
  ldx #1
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@m0:
  lda STR_KGAMER, x
  sta $2007
  inx
  cpx #12
  bne @m0

  ; Title
  ldx #4
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@m1:
  lda STR_TITLE, x
  sta $2007
  inx
  cpx #41
  bne @m1

  ; High score & All-time score labels
  ldx #8
  ldy #4
  jsr SetPPUAddr
  ldx #$00
@m2:
  lda LblHighScore, x
  sta $2007
  inx
  cpx #10
  bne @m2

  ldx #10
  ldy #4
  jsr SetPPUAddr
  ldx #$00
@m3:
  lda LblAllTime, x
  sta $2007
  inx
  cpx #17
  bne @m3

  ; Mode & BeeRace pattern header
  ldx #13
  ldy #4
  jsr SetPPUAddr
  lda game_mode
  beq @m_norm
  ldx #$00
@mr:
  lda LblModeRace, x
  sta $2007
  inx
  cpx #16
  bne @mr
  jmp @m_pat
@m_norm:
  ldx #$00
@mn:
  lda LblModeNorm, x
  sta $2007
  inx
  cpx #16
  bne @mn

@m_pat:
  ldx #15
  ldy #4
  jsr SetPPUAddr
  lda bee1_pattern
  beq @pat_yb
  ldx #$00
@pby:
  lda STR_DESEN_BY, x
  sta $2007
  inx
  cpx #18
  bne @pby
  jmp @m_lic
@pat_yb:
  ldx #$00
@pyb:
  lda STR_DESEN_YB, x
  sta $2007
  inx
  cpx #18
  bne @pyb

@m_lic:
  ldx #18
  ldy #4
  jsr SetPPUAddr
  ldx #$00
@ml:
  lda PATCH_USER_SLOT, x
  sta $2007
  inx
  cpx #12
  bne @ml
  rts

DrawHudScreen:
  jsr ClearNametable
  ldx #1
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@h1:
  lda HudHeader, x
  sta $2007
  inx
  cpx #28
  bne @h1

  lda game_mode
  beq @hh_done
  ldx #2
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@h2:
  lda STR_DESEN_YB, x
  sta $2007
  inx
  cpx #18
  bne @h2
@hh_done:
  rts

DrawPauseOverlay:
  ldx #12
  ldy #10
  jsr SetPPUAddr
  ldx #$00
@po1:
  lda PauseBoxText, x
  sta $2007
  inx
  cpx #28
  bne @po1
  rts

ClearPauseOverlay:
  ldx #12
  ldy #10
  jsr SetPPUAddr
  ldx #28
  lda #$00
@po2:
  sta $2007
  dex
  bne @po2
  rts

DrawGameOverScreen:
  ldx #14
  ldy #10
  jsr SetPPUAddr
  ldx #$00
@go:
  lda GameOverText, x
  sta $2007
  inx
  cpx #18
  bne @go
  rts

ClearNametable:
  lda $2002
  lda #$20
  sta $2006
  lda #$00
  sta $2006
  ldx #$00
  ldy #$04
  lda #$00
@cn:
  sta $2007
  inx
  bne @cn
  dey
  bne @cn
  rts

; Input: X = row (0..29), Y = col (0..31)
SetPPUAddr:
  lda $2002
  txa
  asl a
  asl a
  asl a
  asl a
  asl a
  sta temp1
  tya
  ora temp1
  sta temp1
  txa
  lsr a
  lsr a
  lsr a
  ora #$20
  sta $2006
  lda temp1
  sta $2006
  rts

; ----------------------------------------------------------------------------
; CONTROLLER & RNG
; ----------------------------------------------------------------------------
ReadControllers:
  lda pad1
  sta pad1_prev
  lda pad2
  sta pad2_prev

  lda #$01
  sta $4016
  lda #$00
  sta $4016

  ldx #$08
@r1:
  lda $4016
  lsr a
  rol pad1
  lda $4017
  lsr a
  rol pad2
  dex
  bne @r1

  lda pad1_prev
  eor #$FF
  and pad1
  sta pad1_new

  lda pad2_prev
  eor #$FF
  and pad2
  sta pad2_new
  rts

NextRNG:
  lda rng_seed+1
  lsr a
  lda rng_seed
  ror a
  eor rng_seed+1
  sta rng_seed+1
  ror a
  sta rng_seed
  rts

; ----------------------------------------------------------------------------
; TABLES & TEXT
; ----------------------------------------------------------------------------
ItemPointsLo:
  .byte 15, 25, 50, 75, 100

PaletteTable:
  ; Background palettes
  .byte $0F, $28, $16, $30,  $0F, $1A, $2A, $30,  $0F, $27, $38, $30,  $0F, $11, $21, $30
  ; Sprite palettes (0=Yellow-Black bee, 1=Black-Yellow bee, 2=Loot, 3=Housefly)
  .byte $0F, $28, $0F, $30,  $0F, $0F, $28, $30,  $0F, $27, $38, $21,  $0F, $00, $10, $30

LblHighScore:
  .byte "HIGH SCORE"
LblAllTime:
  .byte "ALL-TIME SUM:    "
LblModeNorm:
  .byte "MODE: NORMAL 15S"
LblModeRace:
  .byte "MODE: BEE RACE  "
HudHeader:
  .byte "BEE GOLD  LIVES:3  TIME:OK  "
PauseBoxText:
  .byte "PAUSE [SEL] ANA MENU/DEVAM  "
GameOverText:
  .byte "OYUN BITTI - START"

; ----------------------------------------------------------------------------
; VECTORS
; ----------------------------------------------------------------------------
.segment "VECTORS"
  .word NMI
  .word RESET
  .word 0

; ----------------------------------------------------------------------------
; CHR-ROM PIXEL ART TILES (Drawn directly in code - 8KB)
; ----------------------------------------------------------------------------
.segment "CHARS"
  ; Tile $00: Blank
  .res 16

  ; Tile $01: Cute Bee Wing & Antennae (Left)
  .byte %00010000, %00100000, %01001100, %00010010, %00010010, %00001100, %00000000, %00000000
  .byte %00010000, %00100000, %01001100, %00011110, %00011110, %00001100, %00000000, %00000000

  ; Tile $02: Cute Bee Wing & Antennae (Right)
  .byte %00001000, %00000100, %00110010, %01001000, %01001000, %00110000, %00000000, %00000000
  .byte %00001000, %00000100, %00110010, %01111000, %01111000, %00110000, %00000000, %00000000

  ; Tile $03: Cute Cartoon Bee Body, Big Eyes, Stripes & Little Legs
  .byte %00111100, %01100110, %01111110, %01011010, %01111110, %00111100, %00100100, %01000010
  .byte %00111100, %01100110, %01000010, %01111110, %01000010, %00111100, %00100100, %01000010

  ; Tile $04: Cute Bee Rear & Stinger
  .byte %01110000, %01111000, %01111100, %01111000, %01110000, %00000000, %00000000, %00000000
  .byte %01010000, %01111000, %01011100, %01111000, %01010000, %00000000, %00000000, %00000000

  ; Tiles $10-$14: Bronze, Silver, Gold, Ingot, Diamond
  .byte %00111100, %01111110, %01100110, %01100110, %01111110, %00111100, %00000000, %00000000
  .byte %00111100, %01111110, %01111110, %01111110, %01111110, %00111100, %00000000, %00000000

  .byte %00111100, %01111110, %01110110, %01100110, %01111110, %00111100, %00000000, %00000000
  .byte %00111100, %01111110, %01111110, %01111110, %01111110, %00111100, %00000000, %00000000

  .byte %00111100, %01111110, %01111010, %01110010, %01111110, %00111100, %00000000, %00000000
  .byte %00111100, %01111110, %01111110, %01111110, %01111110, %00111100, %00000000, %00000000

  .byte %00000000, %01111110, %11111111, %11111111, %01111110, %00000000, %00000000, %00000000
  .byte %00000000, %01111110, %11000011, %11111111, %01111110, %00000000, %00000000, %00000000

  .byte %00011000, %00111100, %01111110, %11111111, %01111110, %00111100, %00011000, %00000000
  .byte %00011000, %00111100, %01100110, %11000011, %01100110, %00111100, %00011000, %00000000

  ; Tile $15: Housefly pixel-art (wings + compound eyes + thorax + legs)
  .byte %01100110, %10011001, %00111100, %01111110, %00111100, %01011010, %10011001, %00000000
  .byte %01100110, %10011001, %00111100, %01111110, %00111100, %01111110, %00100100, %00000000

  ; Fill remaining CHR bank to 8192 bytes ($2000)
  .res $2000 - ($16 * 16)
