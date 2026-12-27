; ============================================================================
; BEE GOLD COLLECTOR LEGACY CONSOLE EDITION - VERSION: 1.0-LCE-FC
; Target: Family Computer (Famicom - iNES Mapper 0)
; Assembler: ca65 / ld65
; ============================================================================

.segment "HEADER"
  .byte "NES", $1A        ; iNES magic
  .byte $02              ; 2 x 16KB PRG-ROM
  .byte $01              ; 1 x 8KB CHR-ROM
  .byte $00              ; Horizontal mirroring for Famicom classic layout, Mapper 0
  .byte $00
  .byte $00, $00, $00, $00, $00, $00, $00

; ----------------------------------------------------------------------------
; ZEROPAGE VARIABLES ($00-$FF)
; ----------------------------------------------------------------------------
.segment "ZEROPAGE"
fc_state:        .res 1  ; 0=Boot/License, 1=Main Menu, 2=Playing, 3=Paused, 4=GameOver
fc_mode:         .res 1  ; 0=Normal (15.0s), 1=BeeRace (17.5s, 2P auto)
fc_pause_sel:    .res 1  ; 0=Resume, 1=Main Menu

fc_pad1:         .res 1
fc_pad1_prev:    .res 1
fc_pad1_new:     .res 1
fc_pad2:         .res 1
fc_pad2_prev:    .res 1
fc_pad2_new:     .res 1

fc_rng:          .res 2
fc_p1_random:    .res 1
fc_bee1_pat:     .res 1  ; 0=Yellow-Black, 1=Black-Yellow
fc_bee2_pat:     .res 1  ; 1=Black-Yellow, 0=Yellow-Black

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

fc_timer:        .res 2  ; 15.0s = 900 ticks, 17.5s = 1050 ticks
fc_anim:         .res 1
fc_drift:        .res 1
fc_t1:           .res 1
fc_t2:           .res 1
fc_t3:           .res 1

fc_score_lo:     .res 1
fc_score_hi:     .res 1
fc_high_lo:      .res 1
fc_high_hi:      .res 1
fc_alltime_lo:   .res 1  ; Persistent total score across all runs
fc_alltime_hi:   .res 1

fc_item_act:     .res 4
fc_item_x:       .res 4
fc_item_y:       .res 4
fc_item_kind:    .res 4  ; 0=Bronze(15), 1=Silver(25), 2=Gold(50), 3=Ingot(75), 4=Diamond(100)

fc_fly_act:      .res 4
fc_fly_x:        .res 4
fc_fly_y:        .res 4
fc_fly_spd:      .res 4

; ----------------------------------------------------------------------------
; OAM BUFFER ($0200-$02FF)
; ----------------------------------------------------------------------------
.segment "OAM"
fc_oam:          .res 256

; ----------------------------------------------------------------------------
; PRG-ROM CODE
; ----------------------------------------------------------------------------
.segment "CODE"

; Direct patch slots for Famicom ROM patcher
FC_PATCH_AUTHOR:
  .byte "PATCHER:NONE"
FC_PATCH_USER:
  .byte "USER:NONE   "

FC_STR_ORIG:
  .byte "ORIGINAL COPY"
FC_STR_KGAMER:
  .byte "KGAMER GAMES"
FC_STR_TITLE:
  .byte "BEE GOLD COLLECTOR LEGACY CONSOLE EDITION"
FC_STR_VER:
  .byte "VER 1.0-LCE-FC"
FC_STR_PAT_YB:
  .byte "DESEN: SARI-SIYAH"
FC_STR_PAT_BY:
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

@fc_wb1:
  bit $2002
  bpl @fc_wb1

  lda #$00
@fc_clr:
  sta $0000, x
  sta $0100, x
  sta $0300, x
  sta $0400, x
  sta $0500, x
  sta $0600, x
  sta $0700, x
  inx
  bne @fc_clr

  jsr FC_HideSprites

@fc_wb2:
  bit $2002
  bpl @fc_wb2

  lda #$00
  sta fc_alltime_lo
  sta fc_alltime_hi
  sta fc_high_lo
  sta fc_high_hi
  lda #$C3
  sta fc_rng
  lda #$79
  sta fc_rng+1

  lda #$00
  sta fc_state
  jsr FC_LoadPalettes
  jsr FC_DrawBoot

  lda #%10001000
  sta $2000
  lda #%00011110
  sta $2001

FC_Loop:
  jmp FC_Loop

; ----------------------------------------------------------------------------
; FAMICOM NMI HANDLER
; ----------------------------------------------------------------------------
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
  cmp #$00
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
  and #%00010000 ; Start
  beq @nmi_exit
  lda #$01
  sta fc_state
  jsr FC_DrawMenu
  jmp @nmi_exit

@st_menu:
  lda fc_pad1_new
  and #%00100000 ; Select switches Normal / BeeRace
  beq @m_start
  lda fc_mode
  eor #$01
  sta fc_mode
  jsr FC_DrawMenu
@m_start:
  lda fc_pad1_new
  and #%00010000 ; Start
  beq @nmi_exit
  jsr FC_StartGame
  jmp @nmi_exit

@st_play:
  lda fc_pad1_new
  and #%00010000 ; Start opens/closes Pause Menu
  beq @p_step
  lda #$03
  sta fc_state
  jsr FC_DrawPause
  jmp @nmi_exit

@p_step:
  jsr FC_UpdateTimer
  jsr FC_UpdateBees
  jsr FC_UpdateItems
  jsr FC_UpdateFlies
  jsr FC_CheckHits
  jsr FC_RenderAll
  jmp @nmi_exit

@st_pause:
  lda fc_pad1_new
  and #%00100000 ; Select toggles Resume (0) / Main Menu (1)
  beq @ps_ok
  lda fc_pause_sel
  eor #$01
  sta fc_pause_sel
  jsr FC_DrawPause
@ps_ok:
  lda fc_pad1_new
  and #%00010000 ; Start confirms
  beq @nmi_exit
  lda fc_pause_sel
  beq @ps_resume
  lda #$01
  sta fc_state
  jsr FC_HideSprites
  jsr FC_DrawMenu
  jmp @nmi_exit
@ps_resume:
  lda #$02
  sta fc_state
  jsr FC_ClearPause
  jmp @nmi_exit

@st_over:
  lda fc_pad1_new
  and #%00010000
  beq @nmi_exit
  lda #$01
  sta fc_state
  jsr FC_HideSprites
  jsr FC_DrawMenu

@nmi_exit:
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
; FAMICOM GAME FLOW & MECHANICS
; ----------------------------------------------------------------------------
FC_StartGame:
  lda #$02
  sta fc_state
  lda #$00
  sta fc_score_lo
  sta fc_score_hi
  sta fc_drift
  sta fc_b1_meter
  sta fc_b2_meter

  ; Start with 3 lives
  lda #$03
  sta fc_b1_lives
  lda #$01
  sta fc_b1_alive
  lda #64
  sta fc_b1_x
  lda #100
  sta fc_b1_y

  lda fc_mode
  bne @fc_race_setup

  ; Normal mode: 15.0s = 900 frames (NTSC)
  lda #$00
  sta fc_b2_alive
  lda #<900
  sta fc_timer
  lda #>900
  sta fc_timer+1
  jmp @fc_spawn_all

@fc_race_setup:
  ; Auto 2-player, random P1/P2 assignment, Yellow-Black & Black-Yellow patterns
  lda #$01
  sta fc_b2_alive
  lda #$03
  sta fc_b2_lives
  lda #64
  sta fc_b1_x
  lda #76
  sta fc_b1_y
  lda #64
  sta fc_b2_x
  lda #148
  sta fc_b2_y

  jsr FC_NextRNG
  and #$01
  sta fc_p1_random

  jsr FC_NextRNG
  and #$01
  sta fc_bee1_pat
  eor #$01
  sta fc_bee2_pat

  ; BeeRace timer: 17.5s = 1050 frames (NTSC)
  lda #<1050
  sta fc_timer
  lda #>1050
  sta fc_timer+1

@fc_spawn_all:
  ldx #$03
@sloop:
  lda #$01
  sta fc_item_act, x
  sta fc_fly_act, x
  jsr FC_SpawnItem
  jsr FC_SpawnFly
  dex
  bpl @sloop
  jsr FC_DrawHud
  rts

FC_SpawnItem:
  jsr FC_NextRNG
  and #$7F
  clc
  adc #110
  sta fc_item_x, x
  jsr FC_NextRNG
  and #$7F
  clc
  adc #44
  sta fc_item_y, x

  ; Rare loot probabilities: Diamond(100) <2%, Ingot(75) <5%, Gold(50) <23%, Silver(25) <30%, Bronze(15) 40%
  jsr FC_NextRNG
  sta fc_t1
  lda #$00
@m100:
  cmp #100
  bcc @got_m
  sec
  sbc #100
  jmp @m100
@got_m:
  cmp #2
  bcc @k_dia
  cmp #7
  bcc @k_ing
  cmp #30
  bcc @k_gld
  cmp #60
  bcc @k_slv
  lda #$00
  jmp @k_save
@k_dia:
  lda #$04
  jmp @k_save
@k_ing:
  lda #$03
  jmp @k_save
@k_gld:
  lda #$02
  jmp @k_save
@k_slv:
  lda #$01
@k_save:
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
  adc #40
  sta fc_fly_y, x
  jsr FC_NextRNG
  and #$01
  clc
  adc #$01
  sta fc_fly_spd, x
  rts

FC_UpdateTimer:
  lda fc_timer
  bne @dec_t
  lda fc_timer+1
  beq @over_t
  dec fc_timer+1
@dec_t:
  dec fc_timer
  rts
@over_t:
  lda #$04
  sta fc_state
  jsr FC_DrawOver
  rts

FC_UpdateBees:
  lda fc_anim
  and #$03
  bne @b1_step
  inc fc_drift

@b1_step:
  lda fc_b1_alive
  beq @b2_step

  lda fc_mode
  beq @p1_b1
  lda fc_p1_random
  bne @p1_b1
  lda fc_pad2
  jmp @mv_b1
@p1_b1:
  lda fc_pad1
@mv_b1:
  sta fc_t1

  lda fc_anim
  and #$03
  bne @d1
  inc fc_b1_x
@d1:
  lda fc_t1
  and #%00001000
  beq @d1_dn
  dec fc_b1_y
  dec fc_b1_y
@d1_dn:
  lda fc_t1
  and #%00000100
  beq @d1_lt
  inc fc_b1_y
  inc fc_b1_y
@d1_lt:
  lda fc_t1
  and #%00000010
  beq @d1_rt
  dec fc_b1_x
  dec fc_b1_x
@d1_rt:
  lda fc_t1
  and #%00000001
  beq @cl1
  inc fc_b1_x
  inc fc_b1_x

@cl1:
  lda fc_b1_x
  cmp #16
  bcs @c1x
  lda #16
@c1x:
  cmp #232
  bcc @s1x
  lda #232
@s1x:
  sta fc_b1_x

  lda fc_b1_y
  cmp #36
  bcs @c1y
  lda #36
@c1y:
  cmp #216
  bcc @s1y
  lda #216
@s1y:
  sta fc_b1_y

@b2_step:
  lda fc_b2_alive
  beq @b_done

  lda fc_p1_random
  bne @p2_b2
  lda fc_pad1
  jmp @mv_b2
@p2_b2:
  lda fc_pad2
@mv_b2:
  sta fc_t1

  lda fc_anim
  and #$03
  bne @d2
  inc fc_b2_x
@d2:
  lda fc_t1
  and #%00001000
  beq @d2_dn
  dec fc_b2_y
  dec fc_b2_y
@d2_dn:
  lda fc_t1
  and #%00000100
  beq @d2_lt
  inc fc_b2_y
  inc fc_b2_y
@d2_lt:
  lda fc_t1
  and #%00000010
  beq @d2_rt
  dec fc_b2_x
  dec fc_b2_x
@d2_rt:
  lda fc_t1
  and #%00000001
  beq @cl2
  inc fc_b2_x
  inc fc_b2_x

@cl2:
  lda fc_b2_x
  cmp #16
  bcs @c2x
  lda #16
@c2x:
  cmp #232
  bcc @s2x
  lda #232
@s2x:
  sta fc_b2_x

  lda fc_b2_y
  cmp #36
  bcs @c2y
  lda #36
@c2y:
  cmp #216
  bcc @s2y
  lda #216
@s2y:
  sta fc_b2_y

@b_done:
  rts

FC_UpdateItems:
  ldx #$03
@il:
  lda fc_item_act, x
  beq @in
  dec fc_item_x, x
  lda fc_item_x, x
  cmp #12
  bcs @in
  jsr FC_SpawnItem
@in:
  dex
  bpl @il
  rts

FC_UpdateFlies:
  ldx #$03
@fl:
  lda fc_fly_act, x
  beq @fn
  lda fc_fly_x, x
  sec
  sbc fc_fly_spd, x
  sta fc_fly_x, x
  lda fc_fly_x, x
  cmp #12
  bcs @fn
  jsr FC_SpawnFly
@fn:
  dex
  bpl @fl
  rts

FC_CheckHits:
  lda fc_b1_alive
  beq @ch2
  lda fc_b1_x
  sta fc_t2
  lda fc_b1_y
  sta fc_t3
  ldx #$03
@c1i:
  lda fc_item_x, x
  sec
  sbc fc_t2
  clc
  adc #8
  cmp #16
  bcs @c1in
  lda fc_item_y, x
  sec
  sbc fc_t3
  clc
  adc #8
  cmp #16
  bcs @c1in
  jsr FC_AddLoot
  jsr FC_SpawnItem
@c1in:
  dex
  bpl @c1i

  ldx #$03
@c1f:
  lda fc_fly_x, x
  sec
  sbc fc_t2
  clc
  adc #8
  cmp #16
  bcs @c1fn
  lda fc_fly_y, x
  sec
  sbc fc_t3
  clc
  adc #8
  cmp #16
  bcs @c1fn
  jsr FC_HitB1
  jsr FC_SpawnFly
@c1fn:
  dex
  bpl @c1f

@ch2:
  lda fc_b2_alive
  beq @ch_end
  lda fc_b2_x
  sta fc_t2
  lda fc_b2_y
  sta fc_t3
  ldx #$03
@c2i:
  lda fc_item_x, x
  sec
  sbc fc_t2
  clc
  adc #8
  cmp #16
  bcs @c2in
  lda fc_item_y, x
  sec
  sbc fc_t3
  clc
  adc #8
  cmp #16
  bcs @c2in
  jsr FC_AddLoot
  jsr FC_SpawnItem
@c2in:
  dex
  bpl @c2i

  ldx #$03
@c2f:
  lda fc_fly_x, x
  sec
  sbc fc_t2
  clc
  adc #8
  cmp #16
  bcs @c2fn
  lda fc_fly_y, x
  sec
  sbc fc_t3
  clc
  adc #8
  cmp #16
  bcs @c2fn
  jsr FC_HitB2
  jsr FC_SpawnFly
@c2fn:
  dex
  bpl @c2f

@ch_end:
  rts

FC_AddLoot:
  ldy fc_item_kind, x
  lda FC_LootPts, y
  sta fc_t1

  lda fc_score_lo
  clc
  adc fc_t1
  sta fc_score_lo
  lda fc_score_hi
  adc #$00
  sta fc_score_hi

  ; All-time sum never resets
  lda fc_alltime_lo
  clc
  adc fc_t1
  sta fc_alltime_lo
  lda fc_alltime_hi
  adc #$00
  sta fc_alltime_hi

  lda fc_score_hi
  cmp fc_high_hi
  bcc @chk_life
  bne @upd_hi
  lda fc_score_lo
  cmp fc_high_lo
  bcc @chk_life
@upd_hi:
  lda fc_score_lo
  sta fc_high_lo
  lda fc_score_hi
  sta fc_high_hi

@chk_life:
  inc fc_b1_meter
  lda fc_b1_meter
  cmp #5
  bcc @ldone
  lda #$00
  sta fc_b1_meter
  lda fc_b1_lives
  clc
  adc #$02 ; Stack +2 lives when life meter fills
  sta fc_b1_lives
  lda fc_b2_alive
  beq @ldone
  lda fc_b2_lives
  clc
  adc #$02
  sta fc_b2_lives
@ldone:
  rts

FC_HitB1:
  dec fc_b1_lives
  bne @h1r
  lda #$00
  sta fc_b1_alive
  lda fc_mode
  bne @end_now1
  lda fc_b2_alive
  bne @h1r
@end_now1:
  lda #$04
  sta fc_state
  jsr FC_DrawOver
@h1r:
  rts

FC_HitB2:
  dec fc_b2_lives
  bne @h2r
  lda #$00
  sta fc_b2_alive
  lda fc_mode
  bne @end_now2
  lda fc_b1_alive
  bne @h2r
@end_now2:
  lda #$04
  sta fc_state
  jsr FC_DrawOver
@h2r:
  rts

; ----------------------------------------------------------------------------
; FAMICOM RENDERING
; ----------------------------------------------------------------------------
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
  beq @ritems
  lda fc_b2_x
  sta fc_t2
  lda fc_b2_y
  sta fc_t3
  lda fc_bee2_pat
  jsr FC_PutBee

@ritems:
  ldx #$03
@ril:
  lda fc_item_act, x
  beq @rin
  lda fc_item_y, x
  sta fc_oam, y
  lda fc_item_kind, x
  clc
  adc #$10
  sta fc_oam+1, y
  lda #$02
  sta fc_oam+2, y
  lda fc_item_x, x
  sta fc_oam+3, y
  iny
  iny
  iny
  iny
@rin:
  dex
  bpl @ril

@rflies:
  ldx #$03
@rfl:
  lda fc_fly_act, x
  beq @rfn
  lda fc_fly_y, x
  sta fc_oam, y
  lda #$15
  sta fc_oam+1, y
  lda #$03
  sta fc_oam+2, y
  lda fc_fly_x, x
  sta fc_oam+3, y
  iny
  iny
  iny
  iny
@rfn:
  dex
  bpl @rfl
  rts

FC_PutBee:
  sta fc_t1
  ; Wing/Antennae left
  lda fc_t3
  sec
  sbc #$08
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

  ; Wing/Antennae right
  lda fc_t3
  sec
  sbc #$08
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

  ; Body + Eyes + Stripes + Legs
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

  ; Stinger + Rear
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

FC_HideSprites:
  ldx #$00
  lda #$FE
@hs:
  sta fc_oam, x
  inx
  inx
  inx
  inx
  bne @hs
  rts

FC_LoadPalettes:
  lda $2002
  lda #$3F
  sta $2006
  lda #$00
  sta $2006
  ldx #$00
@lp:
  lda FC_Palette, x
  sta $2007
  inx
  cpx #32
  bne @lp
  rts

FC_ClrNT:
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

FC_DrawBoot:
  jsr FC_ClrNT
  ldx #4
  ldy #9
  jsr FC_AddrXY
  ldx #$00
@b1:
  lda FC_STR_ORIG, x
  sta $2007
  inx
  cpx #13
  bne @b1

  ldx #7
  ldy #10
  jsr FC_AddrXY
  ldx #$00
@b2:
  lda FC_STR_KGAMER, x
  sta $2007
  inx
  cpx #12
  bne @b2

  ldx #10
  ldy #10
  jsr FC_AddrXY
  ldx #$00
@b3:
  lda FC_PATCH_AUTHOR, x
  sta $2007
  inx
  cpx #12
  bne @b3

  ldx #12
  ldy #10
  jsr FC_AddrXY
  ldx #$00
@b4:
  lda FC_PATCH_USER, x
  sta $2007
  inx
  cpx #12
  bne @b4

  ldx #15
  ldy #9
  jsr FC_AddrXY
  ldx #$00
@b5:
  lda FC_STR_VER, x
  sta $2007
  inx
  cpx #14
  bne @b5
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
  cpx #12
  bne @m0

  ldx #4
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@m1:
  lda FC_STR_TITLE, x
  sta $2007
  inx
  cpx #41
  bne @m1

  ldx #13
  ldy #4
  jsr FC_AddrXY
  lda fc_mode
  beq @mn
  ldx #$00
@mr:
  lda FC_LblRace, x
  sta $2007
  inx
  cpx #16
  bne @mr
  jmp @mp
@mn:
  ldx #$00
@mn2:
  lda FC_LblNorm, x
  sta $2007
  inx
  cpx #16
  bne @mn2

@mp:
  ldx #15
  ldy #4
  jsr FC_AddrXY
  lda fc_bee1_pat
  beq @pyb
  ldx #$00
@pby:
  lda FC_STR_PAT_BY, x
  sta $2007
  inx
  cpx #18
  bne @pby
  jmp @ml
@pyb:
  ldx #$00
@pyb2:
  lda FC_STR_PAT_YB, x
  sta $2007
  inx
  cpx #18
  bne @pyb2

@ml:
  ldx #18
  ldy #4
  jsr FC_AddrXY
  ldx #$00
@ml2:
  lda FC_PATCH_USER, x
  sta $2007
  inx
  cpx #12
  bne @ml2
  rts

FC_DrawHud:
  jsr FC_ClrNT
  ldx #1
  ldy #2
  jsr FC_AddrXY
  ldx #$00
@h1:
  lda FC_HudTxt, x
  sta $2007
  inx
  cpx #28
  bne @h1
  rts

FC_DrawPause:
  ldx #12
  ldy #10
  jsr FC_AddrXY
  ldx #$00
@dp1:
  lda FC_PauseTxt, x
  sta $2007
  inx
  cpx #28
  bne @dp1
  rts

FC_ClearPause:
  ldx #12
  ldy #10
  jsr FC_AddrXY
  ldx #28
  lda #$00
@dp2:
  sta $2007
  dex
  bne @dp2
  rts

FC_DrawOver:
  ldx #14
  ldy #10
  jsr FC_AddrXY
  ldx #$00
@do1:
  lda FC_OverTxt, x
  sta $2007
  inx
  cpx #18
  bne @do1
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
@rp:
  lda $4016
  lsr a
  rol fc_pad1
  lda $4017
  lsr a
  rol fc_pad2
  dex
  bne @rp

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
  .byte $0F, $28, $16, $30,  $0F, $1A, $2A, $30,  $0F, $27, $38, $30,  $0F, $11, $21, $30
  .byte $0F, $28, $0F, $30,  $0F, $0F, $28, $30,  $0F, $27, $38, $21,  $0F, $00, $10, $30

FC_LblNorm:
  .byte "MODE: NORMAL 15S"
FC_LblRace:
  .byte "MODE: BEE RACE  "
FC_HudTxt:
  .byte "BEE GOLD FC LIVES:3 TIME:OK "
FC_PauseTxt:
  .byte "PAUSE [SEL] ANA MENU/DEVAM  "
FC_OverTxt:
  .byte "OYUN BITTI - START"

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

  .byte %01100110, %10011001, %00111100, %01111110, %00111100, %01011010, %10011001, %00000000
  .byte %01100110, %10011001, %00111100, %01111110, %00111100, %01111110, %00100100, %00000000

  .res $2000 - ($16 * 16)
