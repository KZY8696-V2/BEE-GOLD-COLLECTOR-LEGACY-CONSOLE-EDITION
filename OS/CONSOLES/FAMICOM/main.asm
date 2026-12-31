; ============================================================================
; BEE GOLD COLLECTOR - 60-PIN FAMICOM / CLONE (FULL SOURCE)
; Build: ca65 bee_gold_60pin_fc.asm -o fc60.o && ld65 fc60.o -C nrom.cfg -o BeeGold_60Pin.fc
; ============================================================================

.segment "HEADER"
  .byte "NES", $1A
  .byte $02              ; 32KB PRG-ROM
  .byte $01              ; 8KB CHR-ROM
  .byte $00              ; Horizontal mirroring (60-pin Famicom / clone)
  .byte $00
  .byte $00, $00, $00, $00, $00, $00, $00

.segment "ZEROPAGE"
game_state:      .res 1
game_mode:       .res 1
pause_sel:       .res 1
nmi_ready:       .res 1
ppu_draw_req:    .res 1

pad1:            .res 1
pad1_prev:       .res 1
pad1_new:        .res 1
pad2:            .res 1
pad2_prev:       .res 1
pad2_new:        .res 1

rng_seed:        .res 2
p1_is_p1:        .res 1
bee1_pattern:    .res 1
bee2_pattern:    .res 1

bee1_x:          .res 1
bee1_y:          .res 1
bee1_alive:      .res 1
bee1_lives:      .res 1
bee1_meter:      .res 1

bee2_x:          .res 1
bee2_y:          .res 1
bee2_alive:      .res 1
bee2_lives:      .res 1
bee2_meter:      .res 1

regen_ticks:     .res 2  ; 300 frames = 5.0s -> +1 life (endless survival)
anim_tick:       .res 1
temp1:           .res 1
temp2:           .res 1
temp3:           .res 1

p1_score_lo:     .res 1
p1_score_hi:     .res 1
p2_score_lo:     .res 1
p2_score_hi:     .res 1
high_score_lo:   .res 1
high_score_hi:   .res 1
alltime_lo:      .res 1
alltime_hi:      .res 1

dec_buf:         .res 5
val_lo:          .res 1
val_hi:          .res 1

item_active:     .res 4
item_x:          .res 4
item_y:          .res 4
item_type:       .res 4

fly_active:      .res 3
fly_x:           .res 3
fly_y:           .res 3
fly_spd:         .res 3

.segment "OAM"
oam_buf:         .res 256

.segment "CODE"

IS_ORIGINAL_COPY:
  .byte $00              ; $00 = Patch slots active & visible

PATCH_AUTHOR_SLOT:
  .byte "PATCHER SLOT: PATCH AUTHOR  "
PATCH_USER_SLOT:
  .byte "USER SLOT: PATCHED USER     "

STR_ORIGINAL_COPY:
  .byte "ORIGINAL COPY - RETAIL ROM  "
STR_KGAMER:
  .byte "KGAMER GAMES - PUBLISHER    "
STR_TITLE_1:
  .byte "BEE GOLD COLLECTOR          "
STR_TITLE_2:
  .byte "LEGACY CONSOLE EDITION      "
STR_VER:
  .byte "VER 1.2-60P-FC              "
STR_PATTERN_YB:
  .byte "PATTERN: YELLOW-BLACK       "
STR_PATTERN_BY:
  .byte "PATTERN: BLACK-YELLOW       "
STR_RACE_YB:
  .byte "RACE PAT: P1=YB  P2=BY      "
STR_RACE_BY:
  .byte "RACE PAT: P1=BY  P2=YB      "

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

  lda #$C3
  sta rng_seed
  lda #$79
  sta rng_seed+1
  lda #$00
  sta bee1_pattern
  lda #$01
  sta bee2_pattern

  jsr PpuRenderOff
  jsr LoadPalettes
  jsr DrawBootScreen
  jsr PpuRenderOn

  lda #%10001000
  sta $2000

MainLoop:
  lda nmi_ready
  beq MainLoop
  lda #$00
  sta nmi_ready

  lda ppu_draw_req
  beq @loop_done
  sta temp1
  lda #$00
  sta ppu_draw_req

  lda temp1
  cmp #$01
  beq @do_boot
  cmp #$02
  beq @do_menu
  cmp #$03
  beq @do_hud
  cmp #$04
  beq @do_go
  jmp @loop_done

@do_boot:
  jsr PpuRenderOff
  jsr DrawBootScreen
  jsr PpuRenderOn
  jmp @loop_done

@do_menu:
  jsr PpuRenderOff
  jsr DrawMainMenu
  jsr PpuRenderOn
  jmp @loop_done

@do_hud:
  jsr PpuRenderOff
  jsr DrawHudBase
  jsr UpdateLiveHud
  jsr PpuRenderOn
  jmp @loop_done

@do_go:
  jsr HideAllSprites
  jsr PpuRenderOff
  jsr DrawGameOver
  jsr PpuRenderOn

@loop_done:
  jmp MainLoop

NMI:
  pha
  txa
  pha
  tya
  pha

  lda #$00
  sta $2003
  lda #>oam_buf
  sta $4014

  inc anim_tick
  jsr NextRNG
  jsr ReadControllers

  lda game_state
  beq @st_boot
  cmp #$01
  beq @st_menu
  cmp #$02
  beq @st_play
  cmp #$03
  beq @st_pause
  jmp @st_gameover

@st_boot:
  lda pad1_new
  and #%00010000
  bne @boot_to_menu
  jmp @nmi_end
@boot_to_menu:
  lda #$01
  sta game_state
  lda #$02
  sta ppu_draw_req
  jmp @nmi_end

@st_menu:
  lda pad1_new
  and #%00100000
  beq @chk_pat
  lda game_mode
  eor #$01
  sta game_mode
  jsr UpdateMenuDynamicRows
@chk_pat:
  lda pad1_new
  and #%10000000
  beq @chk_start
  lda bee1_pattern
  eor #$01
  sta bee1_pattern
  eor #$01
  sta bee2_pattern
  jsr UpdateMenuDynamicRows
@chk_start:
  lda pad1_new
  and #%00010000
  bne @do_start_game
  jmp @nmi_end
@do_start_game:
  jsr StartNewGame
  jmp @nmi_end

@st_play:
  lda pad1_new
  and #%00010000
  beq @run_play
  lda #$03
  sta game_state
  lda #$00
  sta pause_sel
  jsr DrawPauseOverlay
  jmp @nmi_end

@run_play:
  jsr UpdateLifeRegen
  lda game_state
  cmp #$02
  beq @play_active
  jmp @nmi_end
@play_active:
  jsr UpdateBees
  jsr UpdateItems
  jsr UpdateFlies
  jsr CheckCollisions
  jsr RenderSprites
  lda anim_tick
  and #$07
  beq @upd_hud
  jmp @nmi_end
@upd_hud:
  jsr UpdateLiveHud
  jmp @nmi_end

@st_pause:
  lda pad1_new
  and #%00100000
  beq @chk_p_ok
  lda pause_sel
  eor #$01
  sta pause_sel
  jsr DrawPauseOverlay
@chk_p_ok:
  lda pad1_new
  and #%00010000
  bne @pause_confirm
  jmp @nmi_end
@pause_confirm:
  lda pause_sel
  beq @do_resume
  lda #$01
  sta game_state
  jsr HideAllSprites
  lda #$02
  sta ppu_draw_req
  jmp @nmi_end
@do_resume:
  lda #$02
  sta game_state
  jsr ClearPauseOverlay
  jmp @nmi_end

@st_gameover:
  lda pad1_new
  and #%00010000
  bne @go_to_menu
  jmp @nmi_end
@go_to_menu:
  lda #$01
  sta game_state
  jsr HideAllSprites
  lda #$02
  sta ppu_draw_req

@nmi_end:
  jsr ResetScrollZero
  lda #$01
  sta nmi_ready
  pla
  tay
  pla
  tax
  pla
  rti

ResetScrollZero:
  lda $2002
  lda #$00
  sta $2005
  sta $2005
  lda #%10001000
  sta $2000
  rts

PpuRenderOff:
  lda #$00
  sta $2001
  rts

PpuRenderOn:
  jsr ResetScrollZero
  lda #%00011110
  sta $2001
  rts

ResetLifeRegenTimer:
  lda #<300
  sta regen_ticks
  lda #>300
  sta regen_ticks+1
  rts

UpdateLifeRegen:
  lda regen_ticks
  bne @dec_r_lo
  lda regen_ticks+1
  beq @grant_regen_life
  dec regen_ticks+1
@dec_r_lo:
  dec regen_ticks
  rts
@grant_regen_life:
  lda bee1_alive
  beq @chk_b2_regen
  lda bee1_lives
  cmp #9
  bcs @chk_b2_regen
  inc bee1_lives
@chk_b2_regen:
  lda bee2_alive
  beq @restart_regen
  lda bee2_lives
  cmp #9
  bcs @restart_regen
  inc bee2_lives
@restart_regen:
  jsr ResetLifeRegenTimer
  rts

StartNewGame:
  lda #$02
  sta game_state
  lda #$00
  sta p1_score_lo
  sta p1_score_hi
  sta p2_score_lo
  sta p2_score_hi
  sta bee1_meter
  sta bee2_meter
  jsr ResetLifeRegenTimer

  lda #$03
  sta bee1_lives
  lda #$01
  sta bee1_alive
  lda #56
  sta bee1_x
  lda #104
  sta bee1_y

  lda game_mode
  bne @setup_race

  lda #$00
  sta bee2_alive
  sta bee2_lives
  jmp @init_ent

@setup_race:
  lda #$01
  sta bee2_alive
  lda #$03
  sta bee2_lives
  lda #56
  sta bee1_x
  lda #80
  sta bee1_y
  lda #56
  sta bee2_x
  lda #152
  sta bee2_y

  jsr NextRNG
  and #$01
  sta p1_is_p1

  ; Keep menu-selected bee1_pattern; P2 automatically gets opposite pattern
  lda bee1_pattern
  eor #$01
  sta bee2_pattern

@init_ent:
  ldx #$03
@il:
  lda #$01
  sta item_active, x
  jsr SpawnItem
  dex
  bpl @il

  ldx #$02
@fl:
  lda #$01
  sta fly_active, x
  jsr SpawnFly
  dex
  bpl @fl

  lda #$03
  sta ppu_draw_req
  rts

SpawnItem:
  jsr NextRNG
  and #$7F
  clc
  adc #112
  sta item_x, x
  jsr NextRNG
  and #$7F
  clc
  adc #48
  sta item_y, x

  jsr NextRNG
@mod100:
  cmp #100
  bcc @rolled
  sec
  sbc #100
  jmp @mod100
@rolled:
  cmp #2
  bcc @s_dia
  cmp #7
  bcc @s_ing
  cmp #30
  bcc @s_gld
  cmp #60
  bcc @s_slv
  lda #$00
  jmp @s_done
@s_dia:
  lda #$04
  jmp @s_done
@s_ing:
  lda #$03
  jmp @s_done
@s_gld:
  lda #$02
  jmp @s_done
@s_slv:
  lda #$01
@s_done:
  sta item_type, x
  rts

SpawnFly:
  jsr NextRNG
  and #$7F
  clc
  adc #120
  sta fly_x, x
  jsr NextRNG
  and #$7F
  clc
  adc #48
  sta fly_y, x
  jsr NextRNG
  and #$01
  clc
  adc #$01
  sta fly_spd, x
  rts

UpdateBees:
  lda bee1_alive
  bne @do_b1
  jmp @move_b2

@do_b1:
  lda game_mode
  beq @b1_p1
  lda p1_is_p1
  bne @b1_p1
  lda pad2
  jmp @b1_ctrl
@b1_p1:
  lda pad1
@b1_ctrl:
  sta temp1

  lda anim_tick
  and #$03
  bne @b1_dpad
  inc bee1_x
@b1_dpad:
  lda temp1
  and #%00001000
  beq @b1_dn
  dec bee1_y
  dec bee1_y
@b1_dn:
  lda temp1
  and #%00000100
  beq @b1_lt
  inc bee1_y
  inc bee1_y
@b1_lt:
  lda temp1
  and #%00000010
  beq @b1_rt
  dec bee1_x
  dec bee1_x
@b1_rt:
  lda temp1
  and #%00000001
  beq @b1_clamp
  inc bee1_x
  inc bee1_x

@b1_clamp:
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
  cmp #40
  bcs @b1_ymax
  lda #40
@b1_ymax:
  cmp #214
  bcc @b1_yok
  lda #214
@b1_yok:
  sta bee1_y

@move_b2:
  lda bee2_alive
  bne @do_b2
  jmp @done_bees

@do_b2:
  lda p1_is_p1
  bne @b2_p2
  lda pad1
  jmp @b2_ctrl
@b2_p2:
  lda pad2
@b2_ctrl:
  sta temp1

  lda anim_tick
  and #$03
  bne @b2_dpad
  inc bee2_x
@b2_dpad:
  lda temp1
  and #%00001000
  beq @b2_dn
  dec bee2_y
  dec bee2_y
@b2_dn:
  lda temp1
  and #%00000100
  beq @b2_lt
  inc bee2_y
  inc bee2_y
@b2_lt:
  lda temp1
  and #%00000010
  beq @b2_rt
  dec bee2_x
  dec bee2_x
@b2_rt:
  lda temp1
  and #%00000001
  beq @b2_clamp
  inc bee2_x
  inc bee2_x

@b2_clamp:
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
  cmp #40
  bcs @b2_ymax
  lda #40
@b2_ymax:
  cmp #214
  bcc @b2_yok
  lda #214
@b2_yok:
  sta bee2_y

@done_bees:
  rts

UpdateItems:
  ldx #$03
@l:
  dec item_x, x
  lda item_x, x
  cmp #12
  bcs @n
  jsr SpawnItem
@n:
  dex
  bpl @l
  rts

UpdateFlies:
  ldx #$02
@l:
  lda fly_x, x
  sec
  sbc fly_spd, x
  sta fly_x, x

  lda anim_tick
  lsr a
  clc
  adc fly_x, x
  and #$03
  beq @dart_up
  cmp #$02
  bne @chk_edge
  inc fly_y, x
  jmp @chk_edge
@dart_up:
  dec fly_y, x
@chk_edge:
  lda fly_y, x
  cmp #40
  bcs @fy_max
  lda #40
@fy_max:
  cmp #212
  bcc @fy_ok
  lda #212
@fy_ok:
  sta fly_y, x

  lda fly_x, x
  cmp #12
  bcs @n
  jsr SpawnFly
@n:
  dex
  bpl @l
  rts

CheckCollisions:
  lda bee1_alive
  bne @do_col1
  jmp @chk_b2
@do_col1:
  lda bee1_x
  sta temp2
  lda bee1_y
  sta temp3

  ldx #$03
@i1:
  lda item_x, x
  sec
  sbc temp2
  clc
  adc #8
  cmp #18
  bcs @i1_n
  lda item_y, x
  sec
  sbc temp3
  clc
  adc #8
  cmp #18
  bcs @i1_n
  jsr AwardBee1
  jsr SpawnItem
@i1_n:
  dex
  bpl @i1

  ldx #$02
@f1:
  lda fly_x, x
  sec
  sbc temp2
  clc
  adc #10
  cmp #20
  bcs @f1_n
  lda fly_y, x
  sec
  sbc temp3
  clc
  adc #10
  cmp #20
  bcs @f1_n
  jsr HitBee1
  jsr SpawnFly
@f1_n:
  dex
  bpl @f1

@chk_b2:
  lda bee2_alive
  bne @do_col2
  jmp @col_end
@do_col2:
  lda bee2_x
  sta temp2
  lda bee2_y
  sta temp3

  ldx #$03
@i2:
  lda item_x, x
  sec
  sbc temp2
  clc
  adc #8
  cmp #18
  bcs @i2_n
  lda item_y, x
  sec
  sbc temp3
  clc
  adc #8
  cmp #18
  bcs @i2_n
  jsr AwardBee2
  jsr SpawnItem
@i2_n:
  dex
  bpl @i2

  ldx #$02
@f2:
  lda fly_x, x
  sec
  sbc temp2
  clc
  adc #10
  cmp #20
  bcs @f2_n
  lda fly_y, x
  sec
  sbc temp3
  clc
  adc #10
  cmp #20
  bcs @f2_n
  jsr HitBee2
  jsr SpawnFly
@f2_n:
  dex
  bpl @f2

@col_end:
  rts

AwardBee1:
  ldy item_type, x
  lda ItemPointsTable, y
  sta temp1

  lda p1_score_lo
  clc
  adc temp1
  sta p1_score_lo
  lda p1_score_hi
  adc #$00
  sta p1_score_hi
  bcc @p1_no_cap
  lda #$FF
  sta p1_score_lo
  sta p1_score_hi
@p1_no_cap:

  jsr AddToAllTimeAndHigh1

  inc bee1_meter
  lda bee1_meter
  cmp #5
  bcc @r
  lda #$00
  sta bee1_meter
  lda bee1_lives
  clc
  adc #$02
  cmp #10
  bcc @st_l1
  lda #9
@st_l1:
  sta bee1_lives
@r:
  rts

AwardBee2:
  ldy item_type, x
  lda ItemPointsTable, y
  sta temp1

  lda p2_score_lo
  clc
  adc temp1
  sta p2_score_lo
  lda p2_score_hi
  adc #$00
  sta p2_score_hi
  bcc @p2_no_cap
  lda #$FF
  sta p2_score_lo
  sta p2_score_hi
@p2_no_cap:

  jsr AddToAllTimeAndHigh2

  inc bee2_meter
  lda bee2_meter
  cmp #5
  bcc @r
  lda #$00
  sta bee2_meter
  lda bee2_lives
  clc
  adc #$02
  cmp #10
  bcc @st_l2
  lda #9
@st_l2:
  sta bee2_lives
@r:
  rts

AddToAllTimeAndHigh1:
  lda alltime_lo
  clc
  adc temp1
  sta alltime_lo
  lda alltime_hi
  adc #$00
  sta alltime_hi
  bcc @at1_ok
  lda #$FF
  sta alltime_lo
  sta alltime_hi
@at1_ok:

  lda p1_score_hi
  cmp high_score_hi
  bcc @ret
  bne @set
  lda p1_score_lo
  cmp high_score_lo
  bcc @ret
@set:
  lda p1_score_lo
  sta high_score_lo
  lda p1_score_hi
  sta high_score_hi
@ret:
  rts

AddToAllTimeAndHigh2:
  lda alltime_lo
  clc
  adc temp1
  sta alltime_lo
  lda alltime_hi
  adc #$00
  sta alltime_hi
  bcc @at2_ok
  lda #$FF
  sta alltime_lo
  sta alltime_hi
@at2_ok:

  lda p2_score_hi
  cmp high_score_hi
  bcc @ret
  bne @set
  lda p2_score_lo
  cmp high_score_lo
  bcc @ret
@set:
  lda p2_score_lo
  sta high_score_lo
  lda p2_score_hi
  sta high_score_hi
@ret:
  rts

HitBee1:
  dec bee1_lives
  bne @r
  lda #$00
  sta bee1_alive
  lda game_mode
  bne @over
  lda bee2_alive
  bne @r
@over:
  lda #$04
  sta game_state
  lda #$04
  sta ppu_draw_req
  jsr HideAllSprites
@r:
  rts

HitBee2:
  dec bee2_lives
  bne @r
  lda #$00
  sta bee2_alive
  lda game_mode
  bne @over
  lda bee1_alive
  bne @r
@over:
  lda #$04
  sta game_state
  lda #$04
  sta ppu_draw_req
  jsr HideAllSprites
@r:
  rts

RenderSprites:
  jsr HideAllSprites
  ldy #$00

  lda bee1_alive
  beq @rb2
  lda bee1_x
  sta temp2
  lda bee1_y
  sta temp3
  lda bee1_pattern
  jsr DrawBeeOAM

@rb2:
  lda bee2_alive
  beq @ritems
  lda bee2_x
  sta temp2
  lda bee2_y
  sta temp3
  lda bee2_pattern
  jsr DrawBeeOAM

@ritems:
  ldx #$03
@il:
  lda item_active, x
  beq @in
  lda item_y, x
  sta oam_buf, y
  lda item_type, x
  clc
  adc #$05
  sta oam_buf+1, y
  lda #$02
  sta oam_buf+2, y
  lda item_x, x
  sta oam_buf+3, y
  iny
  iny
  iny
  iny
@in:
  dex
  bpl @il

@rflies:
  ldx #$02
@fl:
  lda fly_active, x
  beq @fn
  lda fly_x, x
  sta temp2
  lda fly_y, x
  sta temp3
  jsr DrawRealisticFlyOAM
@fn:
  dex
  bpl @fl
  rts

DrawBeeOAM:
  sta temp1
  lda anim_tick
  and #$04
  lsr a
  lsr a
  sta val_lo

  lda temp3
  sec
  sbc #$08
  clc
  adc val_lo
  sta oam_buf, y
  lda #$01
  sta oam_buf+1, y
  lda temp1
  sta oam_buf+2, y
  lda temp2
  sta oam_buf+3, y
  iny
  iny
  iny
  iny

  lda temp3
  sec
  sbc #$08
  clc
  adc val_lo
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

  lda temp3
  sta oam_buf, y
  lda #$03
  sta oam_buf+1, y
  lda temp1
  sta oam_buf+2, y
  lda temp2
  sta oam_buf+3, y
  iny
  iny
  iny
  iny

  lda temp3
  sta oam_buf, y
  lda #$04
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

DrawRealisticFlyOAM:
  lda anim_tick
  and #$02
  lsr a
  sta val_lo

  lda temp3
  sec
  sbc #$08
  sta oam_buf, y
  lda #$0A
  sta oam_buf+1, y
  lda #$03
  sta oam_buf+2, y
  lda temp2
  sta oam_buf+3, y
  iny
  iny
  iny
  iny

  lda temp3
  sec
  sbc #$08
  clc
  adc val_lo
  sta oam_buf, y
  lda #$0B
  sta oam_buf+1, y
  lda #$03
  sta oam_buf+2, y
  lda temp2
  clc
  adc #$08
  sta oam_buf+3, y
  iny
  iny
  iny
  iny

  lda temp3
  sta oam_buf, y
  lda #$0C
  sta oam_buf+1, y
  lda #$03
  sta oam_buf+2, y
  lda temp2
  sta oam_buf+3, y
  iny
  iny
  iny
  iny

  lda temp3
  sta oam_buf, y
  lda #$0D
  sta oam_buf+1, y
  lda #$03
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
@l:
  sta oam_buf, x
  inx
  inx
  inx
  inx
  bne @l
  rts

LoadPalettes:
  lda $2002
  lda #$3F
  sta $2006
  lda #$00
  sta $2006
  ldx #$00
@l:
  lda PaletteTable, x
  sta $2007
  inx
  cpx #32
  bne @l
  rts

DrawBootScreen:
  jsr ClearNametable
  ldx #4
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@b1:
  lda STR_ORIGINAL_COPY, x
  sta $2007
  inx
  cpx #28
  bne @b1

  ldx #7
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@b2:
  lda STR_KGAMER, x
  sta $2007
  inx
  cpx #28
  bne @b2

  lda IS_ORIGINAL_COPY
  bne @skip_patch_boot

  ldx #10
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@b3:
  lda PATCH_AUTHOR_SLOT, x
  sta $2007
  inx
  cpx #28
  bne @b3

@skip_patch_boot:
  ldx #13
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@b5:
  lda STR_VER, x
  sta $2007
  inx
  cpx #28
  bne @b5

  ldx #18
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@b6:
  lda StrPressStart, x
  sta $2007
  inx
  cpx #28
  bne @b6
  rts

UpdateMenuDynamicRows:
  ldx #13
  ldy #2
  jsr SetPPUAddr
  lda game_mode
  bne @show_race
  ldx #$00
@mn2:
  lda LblModeNorm, x
  sta $2007
  inx
  cpx #28
  bne @mn2
  jmp @mp
@show_race:
  ldx #$00
@mr:
  lda LblModeRace, x
  sta $2007
  inx
  cpx #28
  bne @mr

@mp:
  ldx #15
  ldy #2
  jsr SetPPUAddr
  lda game_mode
  bne @mp_race
  lda bee1_pattern
  bne @show_by
  ldx #$00
@pyb2:
  lda STR_PATTERN_YB, x
  sta $2007
  inx
  cpx #28
  bne @pyb2
  jmp @done_dyn
@show_by:
  ldx #$00
@pby:
  lda STR_PATTERN_BY, x
  sta $2007
  inx
  cpx #28
  bne @pby
  jmp @done_dyn

@mp_race:
  lda bee1_pattern
  bne @show_rby
  ldx #$00
@ryb:
  lda STR_RACE_YB, x
  sta $2007
  inx
  cpx #28
  bne @ryb
  jmp @done_dyn
@show_rby:
  ldx #$00
@rby:
  lda STR_RACE_BY, x
  sta $2007
  inx
  cpx #28
  bne @rby

@done_dyn:
  jsr ResetScrollZero
  rts

DrawMainMenu:
  jsr ClearNametable
  ldx #1
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@m0:
  lda STR_KGAMER, x
  sta $2007
  inx
  cpx #28
  bne @m0

  ldx #4
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@m1:
  lda STR_TITLE_1, x
  sta $2007
  inx
  cpx #28
  bne @m1

  ldx #5
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@m1b:
  lda STR_TITLE_2, x
  sta $2007
  inx
  cpx #28
  bne @m1b

  ldx #8
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@m2:
  lda LblHighScore, x
  sta $2007
  inx
  cpx #13
  bne @m2
  lda high_score_lo
  sta val_lo
  lda high_score_hi
  sta val_hi
  jsr PrintDec16

  ldx #10
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@m3:
  lda LblAllTime, x
  sta $2007
  inx
  cpx #15
  bne @m3
  lda alltime_lo
  sta val_lo
  lda alltime_hi
  sta val_hi
  jsr PrintDec16

  jsr UpdateMenuDynamicRows

  lda IS_ORIGINAL_COPY
  bne @skip_menu_user
  ldx #18
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@ml:
  lda PATCH_USER_SLOT, x
  sta $2007
  inx
  cpx #28
  bne @ml

@skip_menu_user:
  ldx #21
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@mh:
  lda StrMenuHelp, x
  sta $2007
  inx
  cpx #28
  bne @mh
  rts

DrawHudBase:
  jsr ClearNametable
  ldx #1
  ldy #1
  jsr SetPPUAddr
  ldx #$00
@h1:
  lda HudLine1, x
  sta $2007
  inx
  cpx #29
  bne @h1

  lda game_mode
  beq @done
  ldx #2
  ldy #1
  jsr SetPPUAddr
  lda bee1_pattern
  bne @h2_by
  ldx #$00
@h2_yb:
  lda STR_RACE_YB, x
  sta $2007
  inx
  cpx #28
  bne @h2_yb
  jmp @done
@h2_by:
  ldx #$00
@h2_byl:
  lda STR_RACE_BY, x
  sta $2007
  inx
  cpx #28
  bne @h2_byl
@done:
  rts

UpdateLiveHud:
  ldx #1
  ldy #5
  jsr SetPPUAddr
  lda p1_score_lo
  sta val_lo
  lda p1_score_hi
  sta val_hi
  jsr PrintDec16

  ldx #1
  ldy #16
  jsr SetPPUAddr
  lda bee1_lives
  cmp #10
  bcc @l1_ok
  lda #9
@l1_ok:
  clc
  adc #'0'
  sta $2007

  ldx #1
  ldy #24
  jsr SetPPUAddr
  jsr CalcRegenSeconds
  sta val_lo
  lda #$00
  sta val_hi
  jsr PrintDec2

  lda game_mode
  beq @end_hud
  ldx #2
  ldy #14
  jsr SetPPUAddr
  lda #'P'
  sta $2007
  lda #'2'
  sta $2007
  lda #':'
  sta $2007
  lda bee2_lives
  cmp #10
  bcc @l2_ok
  lda #9
@l2_ok:
  clc
  adc #'0'
  sta $2007
  lda #' '
  sta $2007
  lda p2_score_lo
  sta val_lo
  lda p2_score_hi
  sta val_hi
  jsr PrintDec16
@end_hud:
  jsr ResetScrollZero
  rts

CalcRegenSeconds:
  lda regen_ticks
  sta temp1
  lda regen_ticks+1
  sta temp2
  ldx #$00
@sub60_r:
  lda temp1
  sec
  sbc #60
  sta temp3
  lda temp2
  sbc #$00
  bcc @done_sr
  sta temp2
  lda temp3
  sta temp1
  inx
  jmp @sub60_r
@done_sr:
  txa
  rts

PrintDec16:
  ldx #$04
@clr_d:
  lda #'0'
  sta dec_buf, x
  dex
  bpl @clr_d

@d10000:
  lda val_lo
  sec
  sbc #<10000
  sta temp1
  lda val_hi
  sbc #>10000
  bcc @d1000
  sta val_hi
  lda temp1
  sta val_lo
  inc dec_buf
  jmp @d10000

@d1000:
  lda val_lo
  sec
  sbc #<1000
  sta temp1
  lda val_hi
  sbc #>1000
  bcc @d100
  sta val_hi
  lda temp1
  sta val_lo
  inc dec_buf+1
  jmp @d1000

@d100:
  lda val_lo
  sec
  sbc #100
  sta temp1
  lda val_hi
  sbc #$00
  bcc @d10
  sta val_hi
  lda temp1
  sta val_lo
  inc dec_buf+2
  jmp @d100

@d10:
  lda val_lo
  sec
  sbc #10
  bcc @d1
  sta val_lo
  inc dec_buf+3
  jmp @d10
@d1:
  lda val_lo
  clc
  adc #'0'
  sta dec_buf+4

  ldx #$00
@out_d:
  lda dec_buf, x
  sta $2007
  inx
  cpx #$05
  bne @out_d
  rts

PrintDec2:
  ldx #'0'
@t10:
  lda val_lo
  cmp #10
  bcc @t1
  sec
  sbc #10
  sta val_lo
  inx
  jmp @t10
@t1:
  stx $2007
  lda val_lo
  clc
  adc #'0'
  sta $2007
  rts

DrawPauseOverlay:
  ldx #12
  ldy #2
  jsr SetPPUAddr
  lda pause_sel
  bne @p_menu
  ldx #$00
@p1:
  lda PauseOptResume, x
  sta $2007
  inx
  cpx #28
  bne @p1
  jsr ResetScrollZero
  rts
@p_menu:
  ldx #$00
@p2:
  lda PauseOptMenu, x
  sta $2007
  inx
  cpx #28
  bne @p2
  jsr ResetScrollZero
  rts

ClearPauseOverlay:
  ldx #12
  ldy #2
  jsr SetPPUAddr
  ldx #28
  lda #' '
@cp:
  sta $2007
  dex
  bne @cp
  jsr ResetScrollZero
  rts

DrawGameOver:
  ldx #14
  ldy #2
  jsr SetPPUAddr
  ldx #$00
@go:
  lda GameOverText, x
  sta $2007
  inx
  cpx #28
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
  lda #' '
@cn:
  sta $2007
  inx
  bne @cn
  dey
  bne @cn
  rts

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
@r:
  lda $4016
  lsr a
  rol pad1
  lda $4017
  lsr a
  rol pad2
  dex
  bne @r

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

ItemPointsTable:
  .byte 15, 25, 50, 75, 100

PaletteTable:
  .byte $0F, $30, $28, $16,  $0F, $2A, $1A, $30,  $0F, $27, $38, $30,  $0F, $11, $21, $30
  .byte $0F, $28, $0F, $30,  $0F, $0F, $28, $30,  $0F, $27, $38, $21,  $0F, $0F, $16, $20

LblHighScore:
  .byte "HIGH SCORE:  "
LblAllTime:
  .byte "ALL-TIME SUM:  "
LblModeNorm:
  .byte "MODE: ENDLESS SURVIVAL - 1P "
LblModeRace:
  .byte "MODE: ENDLESS BEE RACE - 2P "
HudLine1:
  .byte "SCR:00000  LIFE:3  NEXT:+05S"
PauseOptResume:
  .byte "[RESUME]  MAIN MENU         "
PauseOptMenu:
  .byte " RESUME  [MAIN MENU]        "
GameOverText:
  .byte "GAME OVER - START FOR MENU  "
StrPressStart:
  .byte "PRESS START - OPEN MENU     "
StrMenuHelp:
  .byte "SEL:MODE A:STRP START:PLAY  "

.segment "VECTORS"
  .word NMI
  .word RESET
  .word 0

.segment "CHARS"
  .res 16
  .byte %00010000, %00100000, %01001100, %00010010, %00010010, %00001100, %00000000, %00000000
  .byte %00010000, %00100000, %01001100, %00011110, %00011110, %00001100, %00000000, %00000000
  .byte %00001000, %00000100, %00110010, %01001000, %01001000, %00110000, %00000000, %00000000
  .byte %00001000, %00000100, %00110010, %01111000, %01111000, %00110000, %00000000, %00000000
  .byte %00111100, %01100110, %01111110, %01011010, %01111110, %00111100, %00100100, %01000010
  .byte %00111100, %01100110, %01000010, %01111110, %01000010, %00111100, %00100100, %01000010
  .byte %01110000, %01111000, %01111100, %01111000, %01110000, %00000000, %00000000, %00000000
  .byte %01010000, %01111000, %01011100, %01111000, %01010000, %00000000, %00000000, %00000000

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

  .byte %00000000, %00010000, %00111100, %01111110, %01111110, %00111111, %00001111, %00010011
  .byte %00000000, %00000000, %00111100, %01101110, %01101110, %00111100, %00000000, %00000000
  .byte %00000000, %01111100, %10010010, %10101001, %11010101, %11111110, %01111100, %00000000
  .byte %00000000, %01111100, %11111110, %11111111, %11111111, %11111110, %01111100, %00000000
  .byte %00111111, %01111111, %10111111, %00101011, %01001000, %10010000, %00100000, %00000000
  .byte %00011111, %00101011, %00111111, %00000011, %00000000, %00000000, %00000000, %00000000
  .byte %11111100, %11111110, %11111111, %11111110, %01111100, %00101000, %00010100, %00000010
  .byte %11011000, %11111110, %11011011, %11111110, %01111100, %00000000, %00000000, %00000000

  .res ($20 - $0E) * 16

  .macro GLYPH r0,r1,r2,r3,r4,r5,r6,r7
    .byte r0,r1,r2,r3,r4,r5,r6,r7
    .byte 0,0,0,0,0,0,0,0
  .endmacro

  GLYPH $00,$00,$00,$00,$00,$00,$00,$00
  GLYPH $18,$18,$18,$18,$18,$00,$18,$00
  GLYPH $66,$66,$24,$00,$00,$00,$00,$00
  GLYPH $24,$7E,$24,$24,$7E,$24,$00,$00
  GLYPH $18,$3E,$58,$3C,$1A,$7C,$18,$00
  GLYPH $62,$64,$08,$10,$26,$46,$00,$00
  GLYPH $30,$48,$30,$52,$4C,$36,$00,$00
  GLYPH $18,$18,$10,$00,$00,$00,$00,$00
  GLYPH $0C,$18,$30,$30,$30,$18,$0C,$00
  GLYPH $30,$18,$0C,$0C,$0C,$18,$30,$00
  GLYPH $00,$24,$18,$7E,$18,$24,$00,$00
  GLYPH $00,$18,$18,$7E,$18,$18,$00,$00
  GLYPH $00,$00,$00,$00,$18,$18,$30,$00
  GLYPH $00,$00,$00,$7E,$00,$00,$00,$00
  GLYPH $00,$00,$00,$00,$00,$18,$18,$00
  GLYPH $02,$04,$08,$10,$20,$40,$00,$00

  GLYPH $3C,$66,$6E,$76,$66,$3C,$00,$00
  GLYPH $18,$38,$18,$18,$18,$7E,$00,$00
  GLYPH $3C,$66,$0C,$18,$30,$7E,$00,$00
  GLYPH $3C,$66,$1C,$06,$66,$3C,$00,$00
  GLYPH $0C,$1C,$3C,$6C,$7E,$0C,$00,$00
  GLYPH $7E,$60,$7C,$06,$66,$3C,$00,$00
  GLYPH $3C,$60,$7C,$66,$66,$3C,$00,$00
  GLYPH $7E,$06,$0C,$18,$30,$30,$00,$00
  GLYPH $3C,$66,$3C,$66,$66,$3C,$00,$00
  GLYPH $3C,$66,$3E,$06,$0C,$38,$00,$00

  GLYPH $00,$18,$18,$00,$18,$18,$00,$00
  GLYPH $00,$18,$18,$00,$18,$18,$30,$00
  GLYPH $06,$0C,$18,$30,$18,$0C,$06,$00
  GLYPH $00,$00,$7E,$00,$7E,$00,$00,$00
  GLYPH $60,$30,$18,$0C,$18,$30,$60,$00
  GLYPH $3C,$66,$0C,$18,$00,$18,$00,$00
  GLYPH $3C,$66,$6E,$6A,$6E,$60,$3C,$00

  GLYPH $18,$3C,$66,$7E,$66,$66,$00,$00
  GLYPH $7C,$66,$7C,$66,$66,$7C,$00,$00
  GLYPH $3C,$66,$60,$60,$66,$3C,$00,$00
  GLYPH $78,$6C,$66,$66,$6C,$78,$00,$00
  GLYPH $7E,$60,$7C,$60,$60,$7E,$00,$00
  GLYPH $7E,$60,$7C,$60,$60,$60,$00,$00
  GLYPH $3C,$66,$60,$6E,$66,$3E,$00,$00
  GLYPH $66,$66,$7E,$66,$66,$66,$00,$00
  GLYPH $7E,$18,$18,$18,$18,$7E,$00,$00
  GLYPH $1E,$06,$06,$66,$66,$3C,$00,$00
  GLYPH $66,$6C,$78,$6C,$66,$66,$00,$00
  GLYPH $60,$60,$60,$60,$60,$7E,$00,$00
  GLYPH $63,$77,$7F,$6B,$63,$63,$00,$00
  GLYPH $66,$76,$7E,$6E,$66,$66,$00,$00
  GLYPH $3C,$66,$66,$66,$66,$3C,$00,$00
  GLYPH $7C,$66,$7C,$60,$60,$60,$00,$00
  GLYPH $3C,$66,$66,$6E,$3C,$0E,$00,$00
  GLYPH $7C,$66,$7C,$6C,$66,$66,$00,$00
  GLYPH $3C,$60,$3C,$06,$66,$3C,$00,$00
  GLYPH $7E,$18,$18,$18,$18,$18,$00,$00
  GLYPH $66,$66,$66,$66,$66,$3C,$00,$00
  GLYPH $66,$66,$66,$3C,$3C,$18,$00,$00
  GLYPH $63,$63,$6B,$7F,$77,$63,$00,$00
  GLYPH $66,$3C,$18,$3C,$66,$66,$00,$00
  GLYPH $66,$66,$3C,$18,$18,$18,$00,$00
  GLYPH $7E,$0C,$18,$30,$60,$7E,$00,$00

  GLYPH $3C,$30,$30,$30,$30,$3C,$00,$00
  GLYPH $40,$20,$10,$08,$04,$02,$00,$00
  GLYPH $3C,$0C,$0C,$0C,$0C,$3C,$00,$00
  GLYPH $18,$3C,$66,$00,$00,$00,$00,$00
  GLYPH $00,$00,$00,$00,$00,$00,$7E,$00

  .res $2000 - ($60 * 16)
