; ============================================================================
; BEE GOLD COLLECTOR LEGACY CONSOLE EDITION - VERSION: 1.0-LCE-FC
; Target: Family Computer / Famicom (NROM / Mapper 0)
; Build:
;   ca65 bee_gold_famicom.asm -o bee_gold_famicom.o
;   ld65 bee_gold_famicom.o -C nrom.cfg -o BeeGold_1.0-LCE-FC.nes
; ============================================================================

.segment "HEADER"
  .byte "NES", $1A
  .byte $02              ; 32KB PRG-ROM
  .byte $01              ; 8KB CHR-ROM
  .byte $00              ; Horizontal mirroring (Famicom), Mapper 0
  .byte $00
  .byte $00, $00, $00, $00, $00, $00, $00

.segment "ZEROPAGE"
fc_state:        .res 1
fc_mode:         .res 1
fc_pause_sel:    .res 1
fc_nmi_ready:    .res 1
fc_draw_req:     .res 1

fc_pad1:         .res 1
fc_pad1_prev:    .res 1
fc_pad1_new:     .res 1
fc_pad2:         .res 1
fc_pad2_prev:    .res 1
fc_pad2_new:     .res 1

fc_rng:          .res 2
fc_p1_random:    .res 1
fc_bee1_pat:     .res 1
fc_bee2_pat:     .res 1

fc_b1_x:         .res 1
fc_b1_y:         .res 1
fc_b1_alive:     .res 1
fc_b1_lives:     .res 1
fc_b1_meter:     .res 1

fc_b2_x:         .res 1
fc_b2_y:         .res 1
fc_b2_alive:     .res 1
fc_b2_lives:     .res 1
fc_b2_meter:     .res 1

fc_timer:        .res 2
fc_regen_ticks:  .res 2  ; 300 frames = 5.0s -> grants +1 life
fc_anim:         .res 1
fc_t1:           .res 1
fc_t2:           .res 1
fc_t3:           .res 1

fc_p1_score_lo:  .res 1
fc_p1_score_hi:  .res 1
fc_p2_score_lo:  .res 1
fc_p2_score_hi:  .res 1
fc_high_lo:      .res 1
fc_high_hi:      .res 1
fc_alltime_lo:   .res 1
fc_alltime_hi:   .res 1

fc_dec_buf:      .res 5
fc_val_lo:       .res 1
fc_val_hi:       .res 1

fc_item_act:     .res 4
fc_item_x:       .res 4
fc_item_y:       .res 4
fc_item_kind:    .res 4

fc_fly_act:      .res 3
fc_fly_x:        .res 3
fc_fly_y:        .res 3
fc_fly_spd:      .res 3

.segment "OAM"
fc_oam:          .res 256

.segment "CODE"

FC_IS_ORIGINAL_COPY:
  .byte $01

FC_PATCH_AUTHOR:
  .byte "PATCHER SLOT: PATCH AUTHOR  "
FC_PATCH_USER:
  .byte "USER SLOT: PATCHED USER     "

FC_STR_ORIG:
  .byte "ORIGINAL COPY - RETAIL ROM  "
FC_STR_KGAMER:
  .byte "KGAMER GAMES - PUBLISHER    "
FC_STR_TITLE_1:
  .byte "BEE GOLD COLLECTOR          "
FC_STR_TITLE_2:
  .byte "LEGACY CONSOLE EDITION      "
FC_STR_VER:
  .byte "VER 1.0-LCE-FC              "
FC_STR_PAT_YB:
  .byte "PATTERN: YELLOW-BLACK       "
FC_STR_PAT_BY:
  .byte "PATTERN: BLACK-YELLOW       "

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
@clr:
  sta $0000, x
  sta $0100, x
  sta $0300, x
  sta $0400, x
  sta $0500, x
  sta $0600, x
  sta $0700, x
  inx
  bne @clr

  jsr FC_HideSprites

@wb2:
  bit $2002
  bpl @wb2

  lda #$C3
  sta fc_rng
  lda #$79
  sta fc_rng+1
  lda #$00
  sta fc_bee1_pat
  lda #$01
  sta fc_bee2_pat

  jsr FC_PpuOff
  jsr FC_LoadPalettes
  jsr FC_DrawBoot
  jsr FC_PpuOn

  lda #%10001000
  sta $2000

FC_Loop:
  lda fc_nmi_ready
  beq FC_Loop
  lda #$00
  sta fc_nmi_ready

  lda fc_draw_req
  beq @loop_end
  sta fc_t1
  lda #$00
  sta fc_draw_req

  lda fc_t1
  cmp #$01
  beq @do_boot
  cmp #$02
  beq @do_menu
  cmp #$03
  beq @do_hud
  cmp #$04
  beq @do_over
  cmp #$05
  beq @do_pause
  cmp #$06
  beq @do_clrp
  jmp @loop_end

@do_boot:
  jsr FC_PpuOff
  jsr FC_DrawBoot
  jsr FC_PpuOn
  jmp @loop_end

@do_menu:
  jsr FC_PpuOff
  jsr FC_DrawMenu
  jsr FC_PpuOn
  jmp @loop_end

@do_hud:
  jsr FC_PpuOff
  jsr FC_DrawHudBase
  jsr FC_UpdateLiveHud
  jsr FC_PpuOn
  jmp @loop_end

@do_over:
  jsr FC_PpuOff
  jsr FC_DrawOver
  jsr FC_PpuOn
  jmp @loop_end

@do_pause:
  jsr FC_PpuOff
  jsr FC_DrawPause
  jsr FC_PpuOn
  jmp @loop_end

@do_clrp:
  jsr FC_PpuOff
  jsr FC_ClearPause
  jsr FC_PpuOn

@loop_end:
  jmp FC_Loop

NMI:
  pha
  txa
  pha
  tya
  pha

  lda #$00
  sta $2003
  lda #>fc_oam
  sta $4014

  inc fc_anim
  jsr FC_NextRNG
  jsr FC_ReadPads

  lda fc_state
  beq @st_boot
  cmp #$01
  beq @st_menu
  cmp #$02
  beq @st_play
  cmp #$03
  beq @st_pause
  jmp @st_over

@st_boot:
  lda fc_pad1_new
  and #%00010000
  beq @exit
  lda #$01
  sta fc_state
  lda #$02
  sta fc_draw_req
  jmp @exit

@st_menu:
  lda fc_pad1_new
  and #%00100000
  beq @m_pat
  lda fc_mode
  eor #$01
  sta fc_mode
  lda #$02
  sta fc_draw_req
@m_pat:
  lda fc_pad1_new
  and #%10000000
  beq @m_go
  lda fc_bee1_pat
  eor #$01
  sta fc_bee1_pat
  lda #$02
  sta fc_draw_req
@m_go:
  lda fc_pad1_new
  and #%00010000
  beq @exit
  jsr FC_StartGame
  jmp @exit

@st_play:
  lda fc_pad1_new
  and #%00010000
  beq @run
  lda #$03
  sta fc_state
  lda #$00
  sta fc_pause_sel
  lda #$05
  sta fc_draw_req
  jmp @exit

@run:
  jsr FC_UpdateTimer
  jsr FC_UpdateLifeRegen
  lda fc_state
  cmp #$02
  bne @exit
  jsr FC_UpdateBees
  jsr FC_UpdateItems
  jsr FC_UpdateFlies
  jsr FC_CheckHits
  jsr FC_RenderAll
  lda fc_anim
  and #$07
  bne @exit
  jsr FC_UpdateLiveHud
  jmp @exit

@st_pause:
  lda fc_pad1_new
  and #%00100000
  beq @p_ok
  lda fc_pause_sel
  eor #$01
  sta fc_pause_sel
  lda #$05
  sta fc_draw_req
@p_ok:
  lda fc_pad1_new
  and #%00010000
  beq @exit
  lda fc_pause_sel
  beq @p_res
  lda #$01
  sta fc_state
  jsr FC_HideSprites
  lda #$02
  sta fc_draw_req
  jmp @exit
@p_res:
  lda #$02
  sta fc_state
  lda #$06
  sta fc_draw_req
  jmp @exit

@st_over:
  lda fc_pad1_new
  and #%00010000
  beq @exit
  lda #$01
  sta fc_state
  jsr FC_HideSprites
  lda #$02
  sta fc_draw_req

@exit:
  lda $2002
  lda #$00
  sta $2005
  sta $2005
  lda #$01
  sta fc_nmi_ready
  pla
  tay
  pla
  tax
  pla
  rti

FC_PpuOff:
  lda #$00
  sta $2001
  rts

FC_PpuOn:
  lda $2002
  lda #$00
  sta $2005
  sta $2005
  lda #%00011110
  sta $2001
  rts

FC_ResetLifeRegen:
  lda #<300
  sta fc_regen_ticks
  lda #>300
  sta fc_regen_ticks+1
  rts

FC_UpdateLifeRegen:
  lda fc_regen_ticks
  bne @dec_r
  lda fc_regen_ticks+1
  beq @give_life
  dec fc_regen_ticks+1
@dec_r:
  dec fc_regen_ticks
  rts
@give_life:
  lda fc_b1_alive
  beq @chk_b2
  lda fc_b1_lives
  cmp #9
  bcs @chk_b2
  inc fc_b1_lives
@chk_b2:
  lda fc_b2_alive
  beq @reset_r
  lda fc_b2_lives
  cmp #9
  bcs @reset_r
  inc fc_b2_lives
@reset_r:
  jsr FC_ResetLifeRegen
  rts

FC_StartGame:
  lda #$02
  sta fc_state
  lda #$00
  sta fc_p1_score_lo
  sta fc_p1_score_hi
  sta fc_p2_score_lo
  sta fc_p2_score_hi
  sta fc_b1_meter
  sta fc_b2_meter
  jsr FC_ResetLifeRegen

  lda #$03
  sta fc_b1_lives
  lda #$01
  sta fc_b1_alive
  lda #56
  sta fc_b1_x
  lda #104
  sta fc_b1_y

  lda fc_mode
  bne @race_init

  lda #$00
  sta fc_b2_alive
  sta fc_b2_lives
  lda #<900
  sta fc_timer
  lda #>900
  sta fc_timer+1
  jmp @spawn_all

@race_init:
  lda #$01
  sta fc_b2_alive
  lda #$03
  sta fc_b2_lives
  lda #56
  sta fc_b1_x
  lda #80
  sta fc_b1_y
  lda #56
  sta fc_b2_x
  lda #152
  sta fc_b2_y

  jsr FC_NextRNG
  and #$01
  sta fc_p1_random

  jsr FC_NextRNG
  and #$01
  sta fc_bee1_pat
  eor #$01
  sta fc_bee2_pat

  lda #<1050
  sta fc_timer
  lda #>1050
  sta fc_timer+1

@spawn_all:
  ldx #$03
@il:
  lda #$01
  sta fc_item_act, x
  jsr FC_SpawnItem
  dex
  bpl @il

  ldx #$02
@fl:
  lda #$01
  sta fc_fly_act, x
  jsr FC_SpawnFly
  dex
  bpl @fl

  lda #$03
  sta fc_draw_req
  rts

FC_SpawnItem:
  jsr FC_NextRNG
  and #$7F
  clc
  adc #112
  sta fc_item_x, x
  jsr FC_NextRNG
  and #$7F
  clc
  adc #48
  sta fc_item_y, x

  jsr FC_NextRNG
@m100:
  cmp #100
  bcc @rolled
  sec
  sbc #100
  jmp @m100
@rolled:
  cmp #2
  bcc @dia
  cmp #7
  bcc @ing
  cmp #30
  bcc @gld
  cmp #60
  bcc @slv
  lda #$00
  jmp @save
@dia:
  lda #$04
  jmp @save
@ing:
  lda #$03
  jmp @save
@gld:
  lda #$02
  jmp @save
@slv:
  lda #$01
@save:
  sta fc_item_kind, x
  rts

FC_SpawnFly:
  jsr FC_NextRNG
  and #$7F
  clc
  adc #120
  sta fc_fly_x, x
  jsr FC_NextRNG
  and #$7F
  clc
  adc #48
  sta fc_fly_y, x
  jsr FC_NextRNG
  and #$01
  clc
  adc #$01
  sta fc_fly_spd, x
  rts

FC_UpdateTimer:
  lda fc_timer
  bne @dec
  lda fc_timer+1
  beq @exp
  dec fc_timer+1
@dec:
  dec fc_timer
  rts
@exp:
  lda #$04
  sta fc_state
  lda #$04
  sta fc_draw_req
  rts

FC_UpdateBees:
  lda fc_b1_alive
  bne @do_b1
  jmp @b2

@do_b1:
  lda fc_mode
  beq @p1_1
  lda fc_p1_random
  bne @p1_1
  lda fc_pad2
  jmp @c1
@p1_1:
  lda fc_pad1
@c1:
  sta fc_t1

  lda fc_anim
  and #$03
  bne @d1
  inc fc_b1_x
@d1:
  lda fc_t1
  and #%00001000
  beq @d1_d
  dec fc_b1_y
  dec fc_b1_y
@d1_d:
  lda fc_t1
  and #%00000100
  beq @d1_l
  inc fc_b1_y
  inc fc_b1_y
@d1_l:
  lda fc_t1
  and #%00000010
  beq @d1_r
  dec fc_b1_x
  dec fc_b1_x
@d1_r:
  lda fc_t1
  and #%00000001
  beq @cl1
  inc fc_b1_x
  inc fc_b1_x

@cl1:
  lda fc_b1_x
  cmp #16
  bcs @x1m
  lda #16
@x1m:
  cmp #232
  bcc @x1o
  lda #232
@x1o:
  sta fc_b1_x

  lda fc_b1_y
  cmp #40
  bcs @y1m
  lda #40
@y1m:
  cmp #214
  bcc @y1o
  lda #214
@y1o:
  sta fc_b1_y

@b2:
  lda fc_b2_alive
  bne @do_b2
  jmp @done

@do_b2:
  lda fc_p1_random
  bne @p2_2
  lda fc_pad1
  jmp @c2
@p2_2:
  lda fc_pad2
@c2:
  sta fc_t1

  lda fc_anim
  and #$03
  bne @d2
  inc fc_b2_x
@d2:
  lda fc_t1
  and #%00001000
  beq @d2_d
  dec fc_b2_y
  dec fc_b2_y
@d2_d:
  lda fc_t1
  and #%00000100
  beq @d2_l
  inc fc_b2_y
  inc fc_b2_y
@d2_l:
  lda fc_t1
  and #%00000010
  beq @d2_r
  dec fc_b2_x
  dec fc_b2_x
@d2_r:
  lda fc_t1
  and #%00000001
  beq @cl2
  inc fc_b2_x
  inc fc_b2_x

@cl2:
  lda fc_b2_x
  cmp #16
  bcs @x2m
  lda #16
@x2m:
  cmp #232
  bcc @x2o
  lda #232
@x2o:
  sta fc_b2_x

  lda fc_b2_y
  cmp #40
  bcs @y2m
  lda #40
@y2m:
  cmp #214
  bcc @y2o
  lda #214
@y2o:
  sta fc_b2_y

@done:
  rts

FC_UpdateItems:
  ldx #$03
@l:
  dec fc_item_x, x
  lda fc_item_x, x
  cmp #12
  bcs @n
  jsr FC_SpawnItem
@n:
  dex
  bpl @l
  rts

FC_UpdateFlies:
  ldx #$02
@l:
  lda fc_fly_x, x
  sec
  sbc fc_fly_spd, x
  sta fc_fly_x, x

  lda fc_anim
  lsr a
  clc
  adc fc_fly_x, x
  and #$03
  beq @up
  cmp #$02
  bne @edge
  inc fc_fly_y, x
  jmp @edge
@up:
  dec fc_fly_y, x
@edge:
  lda fc_fly_y, x
  cmp #40
  bcs @ym
  lda #40
@ym:
  cmp #212
  bcc @yo
  lda #212
@yo:
  sta fc_fly_y, x

  lda fc_fly_x, x
  cmp #12
  bcs @n
  jsr FC_SpawnFly
@n:
  dex
  bpl @l
  rts

FC_CheckHits:
  lda fc_b1_alive
  beq @ch2
  lda fc_b1_x
  sta fc_t2
  lda fc_b1_y
  sta fc_t3

  ldx #$03
@i1:
  lda fc_item_x, x
  sec
  sbc fc_t2
  clc
  adc #8
  cmp #18
  bcs @i1n
  lda fc_item_y, x
  sec
  sbc fc_t3
  clc
  adc #8
  cmp #18
  bcs @i1n
  jsr FC_AddB1
  jsr FC_SpawnItem
@i1n:
  dex
  bpl @i1

  ldx #$02
@f1:
  lda fc_fly_x, x
  sec
  sbc fc_t2
  clc
  adc #10
  cmp #20
  bcs @f1n
  lda fc_fly_y, x
  sec
  sbc fc_t3
  clc
  adc #10
  cmp #20
  bcs @f1n
  jsr FC_HitB1
  jsr FC_SpawnFly
@f1n:
  dex
  bpl @f1

@ch2:
  lda fc_b2_alive
  beq @end
  lda fc_b2_x
  sta fc_t2
  lda fc_b2_y
  sta fc_t3

  ldx #$03
@i2:
  lda fc_item_x, x
  sec
  sbc fc_t2
  clc
  adc #8
  cmp #18
  bcs @i2n
  lda fc_item_y, x
  sec
  sbc fc_t3
  clc
  adc #8
  cmp #18
  bcs @i2n
  jsr FC_AddB2
  jsr FC_SpawnItem
@i2n:
  dex
  bpl @i2

  ldx #$02
@f2:
  lda fc_fly_x, x
  sec
  sbc fc_t2
  clc
  adc #10
  cmp #20
  bcs @f2n
  lda fc_fly_y, x
  sec
  sbc fc_t3
  clc
  adc #10
  cmp #20
  bcs @f2n
  jsr FC_HitB2
  jsr FC_SpawnFly
@f2n:
  dex
  bpl @f2

@end:
  rts

FC_AddB1:
  ldy fc_item_kind, x
  lda FC_LootPts, y
  sta fc_t1

  lda fc_p1_score_lo
  clc
  adc fc_t1
  sta fc_p1_score_lo
  lda fc_p1_score_hi
  adc #$00
  sta fc_p1_score_hi

  lda fc_alltime_lo
  clc
  adc fc_t1
  sta fc_alltime_lo
  lda fc_alltime_hi
  adc #$00
  sta fc_alltime_hi

  lda fc_p1_score_hi
  cmp fc_high_hi
  bcc @m1
  bne @s1
  lda fc_p1_score_lo
  cmp fc_high_lo
  bcc @m1
@s1:
  lda fc_p1_score_lo
  sta fc_high_lo
  lda fc_p1_score_hi
  sta fc_high_hi
@m1:
  inc fc_b1_meter
  lda fc_b1_meter
  cmp #5
  bcc @r
  lda #$00
  sta fc_b1_meter
  lda fc_b1_lives
  clc
  adc #$02
  cmp #10
  bcc @st_l1
  lda #9
@st_l1:
  sta fc_b1_lives
@r:
  rts

FC_AddB2:
  ldy fc_item_kind, x
  lda FC_LootPts, y
  sta fc_t1

  lda fc_p2_score_lo
  clc
  adc fc_t1
  sta fc_p2_score_lo
  lda fc_p2_score_hi
  adc #$00
  sta fc_p2_score_hi

  lda fc_alltime_lo
  clc
  adc fc_t1
  sta fc_alltime_lo
  lda fc_alltime_hi
  adc #$00
  sta fc_alltime_hi

  lda fc_p2_score_hi
  cmp fc_high_hi
  bcc @m2
  bne @s2
  lda fc_p2_score_lo
  cmp fc_high_lo
  bcc @m2
@s2:
  lda fc_p2_score_lo
  sta fc_high_lo
  lda fc_p2_score_hi
  sta fc_high_hi
@m2:
  inc fc_b2_meter
  lda fc_b2_meter
  cmp #5
  bcc @r
  lda #$00
  sta fc_b2_meter
  lda fc_b2_lives
  clc
  adc #$02
  cmp #10
  bcc @st_l2
  lda #9
@st_l2:
  sta fc_b2_lives
@r:
  rts

FC_HitB1:
  dec fc_b1_lives
  bne @r
  lda #$00
  sta fc_b1_alive
  lda fc_mode
  bne @ov
  lda fc_b2_alive
  bne @r
@ov:
  lda #$04
  sta fc_state
  lda #$04
  sta fc_draw_req
@r:
  rts

FC_HitB2:
  dec fc_b2_lives
  bne @r
  lda #$00
  sta fc_b2_alive
  lda fc_mode
  bne @ov
  lda fc_b1_alive
  bne @r
@ov:
  lda #$04
  sta fc_state
  lda #$04
  sta fc_draw_req
@r:
  rts

FC_RenderAll:
  jsr FC_HideSprites
  ldy #$00

  lda fc_b1_alive
  beq @rb2
  lda fc_b1_x
  sta fc_t2
  lda fc_b1_y
  sta fc_t3
  lda fc_bee1_pat
  jsr FC_PutBee

@rb2:
  lda fc_b2_alive
  beq @ri
  lda fc_b2_x
  sta fc_t2
  lda fc_b2_y
  sta fc_t3
  lda fc_bee2_pat
  jsr FC_PutBee

@ri:
  ldx #$03
@il:
  lda fc_item_act, x
  beq @in
  lda fc_item_y, x
  sta fc_oam, y
  lda fc_item_kind, x
  clc
  adc #$05
  sta fc_oam+1, y
  lda #$02
  sta fc_oam+2, y
  lda fc_item_x, x
  sta fc_oam+3, y
  iny
  iny
  iny
  iny
@in:
  dex
  bpl @il

@rf:
  ldx #$02
@fl:
  lda fc_fly_act, x
  beq @fn
  lda fc_fly_x, x
  sta fc_t2
  lda fc_fly_y, x
  sta fc_t3
  jsr FC_PutRealisticFly
@fn:
  dex
  bpl @fl
  rts

FC_PutBee:
  sta fc_t1
  lda fc_anim
  and #$04
  lsr a
  lsr a
  sta fc_val_lo

  lda fc_t3
  sec
  sbc #$08
  clc
  adc fc_val_lo
  sta fc_oam, y
  lda #$01
  sta fc_oam+1, y
  lda fc_t1
  sta fc_oam+2, y
  lda fc_t2
  sta fc_oam+3, y
  iny
  iny
  iny
  iny

  lda fc_t3
  sec
  sbc #$08
  clc
  adc fc_val_lo
  sta fc_oam, y
  lda #$02
  sta fc_oam+1, y
  lda fc_t1
  sta fc_oam+2, y
  lda fc_t2
  clc
  adc #$08
  sta fc_oam+3, y
  iny
  iny
  iny
  iny

  lda fc_t3
  sta fc_oam, y
  lda #$03
  sta fc_oam+1, y
  lda fc_t1
  sta fc_oam+2, y
  lda fc_t2
  sta fc_oam+3, y
  iny
  iny
  iny
  iny

  lda fc_t3
  sta fc_oam, y
  lda #$04
  sta fc_oam+1, y
  lda fc_t1
  sta fc_oam+2, y
  lda fc_t2
  clc
  adc #$08
  sta fc_oam+3, y
  iny
  iny
  iny
  iny
  rts

FC_PutRealisticFly:
  lda fc_anim
  and #$02
  lsr a
  sta fc_val_lo

  lda fc_t3
  sec
  sbc #$08
  sta fc_oam, y
  lda #$0A
  sta fc_oam+1, y
  lda #$03
  sta fc_oam+2, y
  lda fc_t2
  sta fc_oam+3, y
  iny
  iny
  iny
  iny

  lda fc_t3
  sec
  sbc #$08
  clc
  adc fc_val_lo
  sta fc_oam, y
  lda #$0B
  sta fc_oam+1, y
  lda #$03
  sta fc_oam+2, y
  lda fc_t2
  clc
  adc #$08
  sta fc_oam+3, y
  iny
  iny
  iny
  iny

  lda fc_t3
  sta fc_oam, y
  lda #$0C
  sta fc_oam+1, y
  lda #$03
  sta fc_oam+2, y
  lda fc_t2
  sta fc_oam+3, y
  iny
  iny
  iny
  iny

  lda fc_t3
  sta fc_oam, y
  lda #$0D
  sta fc_oam+1, y
  lda #$03
  sta fc_oam+2, y
  lda fc_t2
  clc
  adc #$08
  sta fc_oam+3, y
  iny
  iny
  iny
  iny
  rts

FC_HideSprites:
  ldx #$00
  lda #$FE
@l:
  sta fc_oam, x
  inx
  inx
  inx
  inx
  bne @l
  rts

FC_LoadPalettes:
  lda $2002
  lda #$3F
  sta $2006
  lda #$00
  sta $2006
  ldx #$00
@l:
  lda FC_Palette, x
  sta $2007
  inx
  cpx #32
  bne @l
  rts

FC_DrawBoot:
  jsr FC_ClrNT
  ldx #4
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@b1:
  lda FC_STR_ORIG, x
  sta $2007
  inx
  cpx #28
  bne @b1

  ldx #7
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@b2:
  lda FC_STR_KGAMER, x
  sta $2007
  inx
  cpx #28
  bne @b2

  lda FC_IS_ORIGINAL_COPY
  bne @skip_fc_patch

  ldx #10
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@b3:
  lda FC_PATCH_AUTHOR, x
  sta $2007
  inx
  cpx #28
  bne @b3

@skip_fc_patch:
  ldx #13
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@b5:
  lda FC_STR_VER, x
  sta $2007
  inx
  cpx #28
  bne @b5

  ldx #18
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@b6:
  lda FC_StrStart, x
  sta $2007
  inx
  cpx #28
  bne @b6
  rts

FC_DrawMenu:
  jsr FC_ClrNT
  ldx #1
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@m0:
  lda FC_STR_KGAMER, x
  sta $2007
  inx
  cpx #28
  bne @m0

  ldx #4
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@m1:
  lda FC_STR_TITLE_1, x
  sta $2007
  inx
  cpx #28
  bne @m1

  ldx #5
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@m1b:
  lda FC_STR_TITLE_2, x
  sta $2007
  inx
  cpx #28
  bne @m1b

  ldx #8
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@m2:
  lda FC_LblHigh, x
  sta $2007
  inx
  cpx #13
  bne @m2
  lda fc_high_lo
  sta fc_val_lo
  lda fc_high_hi
  sta fc_val_hi
  jsr FC_PrintDec16

  ldx #10
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@m3:
  lda FC_LblAllTime, x
  sta $2007
  inx
  cpx #15
  bne @m3
  lda fc_alltime_lo
  sta fc_val_lo
  lda fc_alltime_hi
  sta fc_val_hi
  jsr FC_PrintDec16

  ldx #13
  ldy #2
  jsr FC_AddrXY
  lda fc_mode
  bne @show_race
  ldx #$00
@mn2:
  lda FC_LblNorm, x
  sta $2007
  inx
  cpx #28
  bne @mn2
  jmp @mp
@show_race:
  ldx #$00
@mr:
  lda FC_LblRace, x
  sta $2007
  inx
  cpx #28
  bne @mr

@mp:
  ldx #15
  ldy #2
  jsr FC_AddrXY
  lda fc_bee1_pat
  bne @show_by
  ldx #$00
@pyb2:
  lda FC_STR_PAT_YB, x
  sta $2007
  inx
  cpx #28
  bne @pyb2
  jmp @ml
@show_by:
  ldx #$00
@pby:
  lda FC_STR_PAT_BY, x
  sta $2007
  inx
  cpx #28
  bne @pby

@ml:
  lda FC_IS_ORIGINAL_COPY
  bne @skip_fc_user
  ldx #18
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@ml2:
  lda FC_PATCH_USER, x
  sta $2007
  inx
  cpx #28
  bne @ml2

@skip_fc_user:
  ldx #21
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@mh:
  lda FC_StrHelp, x
  sta $2007
  inx
  cpx #28
  bne @mh
  rts

FC_DrawHudBase:
  jsr FC_ClrNT
  ldx #1
  ldy #1
  jsr FC_AddrXY
  ldx #$00
@h1:
  lda FC_HudLine1, x
  sta $2007
  inx
  cpx #29
  bne @h1

  lda fc_mode
  beq @done
  ldx #2
  ldy #1
  jsr FC_AddrXY
  ldx #$00
@h2:
  lda FC_STR_PAT_YB, x
  sta $2007
  inx
  cpx #28
  bne @h2
@done:
  rts

FC_UpdateLiveHud:
  ldx #1
  ldy #5
  jsr FC_AddrXY
  lda fc_p1_score_lo
  sta fc_val_lo
  lda fc_p1_score_hi
  sta fc_val_hi
  jsr FC_PrintDec16

  ldx #1
  ldy #13
  jsr FC_AddrXY
  lda fc_b1_lives
  clc
  adc #'0'
  sta $2007

  ldx #1
  ldy #17
  jsr FC_AddrXY
  jsr FC_CalcRegenSec
  sta fc_val_lo
  lda #$00
  sta fc_val_hi
  jsr FC_PrintDec2

  ldx #1
  ldy #22
  jsr FC_AddrXY
  jsr FC_CalcSec
  sta fc_val_lo
  lda #$00
  sta fc_val_hi
  jsr FC_PrintDec2

  lda fc_mode
  beq @end_fc_hud
  ldx #2
  ldy #14
  jsr FC_AddrXY
  lda #'P'
  sta $2007
  lda #'2'
  sta $2007
  lda #':'
  sta $2007
  lda fc_b2_lives
  clc
  adc #'0'
  sta $2007
  lda #' '
  sta $2007
  lda fc_p2_score_lo
  sta fc_val_lo
  lda fc_p2_score_hi
  sta fc_val_hi
  jsr FC_PrintDec16
@end_fc_hud:
  rts

FC_CalcRegenSec:
  lda fc_regen_ticks
  sta fc_t1
  lda fc_regen_ticks+1
  sta fc_t2
  ldx #$00
@sub60_r:
  lda fc_t1
  sec
  sbc #60
  sta fc_t3
  lda fc_t2
  sbc #$00
  bcc @done_sr
  sta fc_t2
  lda fc_t3
  sta fc_t1
  inx
  jmp @sub60_r
@done_sr:
  txa
  rts

FC_CalcSec:
  lda fc_timer
  sta fc_t1
  lda fc_timer+1
  sta fc_t2
  ldx #$00
@sub60:
  lda fc_t1
  sec
  sbc #60
  sta fc_t3
  lda fc_t2
  sbc #$00
  bcc @done_s
  sta fc_t2
  lda fc_t3
  sta fc_t1
  inx
  jmp @sub60
@done_s:
  txa
  rts

FC_PrintDec16:
  ldx #$04
@clr_d:
  lda #'0'
  sta fc_dec_buf, x
  dex
  bpl @clr_d

@d10000:
  lda fc_val_lo
  sec
  sbc #<10000
  sta fc_t1
  lda fc_val_hi
  sbc #>10000
  bcc @d1000
  sta fc_val_hi
  lda fc_t1
  sta fc_val_lo
  inc fc_dec_buf
  jmp @d10000

@d1000:
  lda fc_val_lo
  sec
  sbc #<1000
  sta fc_t1
  lda fc_val_hi
  sbc #>1000
  bcc @d100
  sta fc_val_hi
  lda fc_t1
  sta fc_val_lo
  inc fc_dec_buf+1
  jmp @d1000

@d100:
  lda fc_val_lo
  sec
  sbc #100
  sta fc_t1
  lda fc_val_hi
  sbc #$00
  bcc @d10
  sta fc_val_hi
  lda fc_t1
  sta fc_val_lo
  inc fc_dec_buf+2
  jmp @d100

@d10:
  lda fc_val_lo
  sec
  sbc #10
  bcc @d1
  sta fc_val_lo
  inc fc_dec_buf+3
  jmp @d10
@d1:
  lda fc_val_lo
  clc
  adc #'0'
  sta fc_dec_buf+4

  ldx #$00
@out_d:
  lda fc_dec_buf, x
  sta $2007
  inx
  cpx #$05
  bne @out_d
  rts

FC_PrintDec2:
  ldx #'0'
@t10:
  lda fc_val_lo
  cmp #10
  bcc @t1
  sec
  sbc #10
  sta fc_val_lo
  inx
  jmp @t10
@t1:
  stx $2007
  lda fc_val_lo
  clc
  adc #'0'
  sta $2007
  rts

FC_DrawPause:
  ldx #12
  ldy #2
  jsr FC_AddrXY
  lda fc_pause_sel
  bne @p_menu
  ldx #$00
@p1:
  lda FC_PauseResume, x
  sta $2007
  inx
  cpx #28
  bne @p1
  rts
@p_menu:
  ldx #$00
@p2:
  lda FC_PauseMenu, x
  sta $2007
  inx
  cpx #28
  bne @p2
  rts

FC_ClearPause:
  ldx #12
  ldy #2
  jsr FC_AddrXY
  ldx #28
  lda #' '
@cp:
  sta $2007
  dex
  bne @cp
  rts

FC_DrawOver:
  ldx #14
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@go:
  lda FC_OverText, x
  sta $2007
  inx
  cpx #28
  bne @go
  rts

FC_ClrNT:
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

FC_AddrXY:
  lda $2002
  txa
  asl a
  asl a
  asl a
  asl a
  asl a
  sta fc_t1
  tya
  ora fc_t1
  sta fc_t1
  txa
  lsr a
  lsr a
  lsr a
  ora #$20
  sta $2006
  lda fc_t1
  sta $2006
  rts

FC_ReadPads:
  lda fc_pad1
  sta fc_pad1_prev
  lda fc_pad2
  sta fc_pad2_prev

  lda #$01
  sta $4016
  lda #$00
  sta $4016

  ldx #$08
@r:
  lda $4016
  lsr a
  rol fc_pad1
  lda $4017
  lsr a
  rol fc_pad2
  dex
  bne @r

  lda fc_pad1_prev
  eor #$FF
  and fc_pad1
  sta fc_pad1_new

  lda fc_pad2_prev
  eor #$FF
  and fc_pad2
  sta fc_pad2_new
  rts

FC_NextRNG:
  lda fc_rng+1
  lsr a
  lda fc_rng
  ror a
  eor fc_rng+1
  sta fc_rng+1
  ror a
  sta fc_rng
  rts

FC_LootPts:
  .byte 15, 25, 50, 75, 100

FC_Palette:
  .byte $0F, $30, $28, $16,  $0F, $2A, $1A, $30,  $0F, $27, $38, $30,  $0F, $11, $21, $30
  .byte $0F, $28, $0F, $30,  $0F, $0F, $28, $30,  $0F, $27, $38, $21,  $0F, $0F, $16, $20

FC_LblHigh:
  .byte "HIGH SCORE:  "
FC_LblAllTime:
  .byte "ALL-TIME SUM:  "
FC_LblNorm:
  .byte "MODE: NORMAL 15.0S - SOLO   "
FC_LblRace:
  .byte "MODE: BEE RACE 17.5S - 2P   "
FC_HudLine1:
  .byte "SCR:00000 L:3 R:05 T:15     "
FC_PauseResume:
  .byte "[RESUME]  MAIN MENU         "
FC_PauseMenu:
  .byte " RESUME  [MAIN MENU]        "
FC_OverText:
  .byte "GAME OVER - START FOR MENU  "
FC_StrStart:
  .byte "PRESS START - OPEN MENU     "
FC_StrHelp:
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
