; ============================================================================
; BEE GOLD COLLECTOR (BGC) - DÜZELTİLMİŞ SÜRÜM (RGBDS)
; ============================================================================

INCLUDE "hardware.inc"

STATE_MENU     EQU 0
STATE_PLAYING  EQU 1
STATE_GAMEOVER EQU 2

LOOT_SMALL_COIN  EQU 0 ; +10
LOOT_MED_COIN    EQU 1 ; +25
LOOT_BIG_COIN    EQU 2 ; +40
LOOT_GOLD_BAR    EQU 3 ; +50
LOOT_CAGED_BABY  EQU 4 ; +75

FRAMES_PER_SEC   EQU 60
START_SECS       EQU 18
OAM_BASE         EQU $FE00

; --- Kod ile 2BPP Pixel Art Makroları ---
; '.' -> Renk 0
; '1'/'Y'/'W' -> Renk 1
; '2'/'A'/'B' -> Renk 2
; '3'/'D'/'K' -> Renk 3
MACRO MakeRow2BPP
    DEF _p0 = 0
    DEF _p1 = 0
    FOR _idx, 8
        REDEF _ch EQUS STRSLICE(\1, _idx)
        DEF _b0 = 0
        DEF _b1 = 0
        IF STRCMP("{_ch}", "1") == 0 || STRCMP("{_ch}", "Y") == 0 || STRCMP("{_ch}", "W") == 0
            DEF _b0 = 1
        ELIF STRCMP("{_ch}", "2") == 0 || STRCMP("{_ch}", "A") == 0 || STRCMP("{_ch}", "B") == 0
            DEF _b1 = 1
        ELIF STRCMP("{_ch}", "3") == 0 || STRCMP("{_ch}", "D") == 0 || STRCMP("{_ch}", "K") == 0
            DEF _b0 = 1
            DEF _b1 = 1
        ENDC
        DEF _p0 = (_p0 << 1) | _b0
        DEF _p1 = (_p1 << 1) | _b1
    ENDR
    DB _p0, _p1
ENDM

MACRO DrawArt8x8
    MakeRow2BPP "\1"
    MakeRow2BPP "\2"
    MakeRow2BPP "\3"
    MakeRow2BPP "\4"
    MakeRow2BPP "\5"
    MakeRow2BPP "\6"
    MakeRow2BPP "\7"
    MakeRow2BPP "\8"
ENDM

; --- Değişkenler (WRAM) ---
SECTION "Variables", WRAM0
wIsGBC:          DB
wGameState:      DB
wJoypad:         DB
wPrevJoypad:     DB
wLCDCShadow:     DB

wScrollX:        DB
wBeeX:           DB
wBeeY:           DB

wLootX:          DB
wLootY:          DB
wLootType:       DB

wBugX:           DB
wBugY:           DB
wBugDir:         DB
wBugColor:       DB ; 0: Siyah, 1: Kahverengi (%50 / %50)

wLives:          DB
wFrameCounter:   DB
wSecsLeft:       DB

wCurrentScore:   DW ; 16-bit mevcut tur skoru
wHighScore:      DW ; 16-bit en yüksek skor
wTotalScoreLo:   DB ; 24-bit toplam skor
wTotalScoreMid:  DB
wTotalScoreHi:   DB

; 5 basamaklı ASCII/tile tamponu (00000..65535)
wDigits5:        DS 5

; --- Kesme Vektörleri ---
SECTION "VBlank", ROM0[$0040]
    jp VBlankHandler

SECTION "Header", ROM0[$0100]
    nop
    jp EntryPoint
    ds $150 - @, 0

; --- Başlangıç ---
SECTION "Main", ROM0[$0150]
EntryPoint:
    di
    ld sp, $FFFE

    cp $11
    jr z, .isGBC
    xor a
    jr .saveGBC
.isGBC:
    ld a, 1
.saveGBC:
    ld [wIsGBC], a

    call WaitVBlankSafe
    xor a
    ld [rLCDC], a

    call InitDMGPalettes
    call InitGBCPalettes

    ; Kodla üretilmiş tile verilerini VRAM'e kopyala ($8000)
    ld hl, GeneratedTiles
    ld de, $8000
    ld bc, GeneratedTilesEnd - GeneratedTiles
.copyTiles:
    ld a, [hli]
    ld [de], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, .copyTiles

    ; OAM temizle ($FE00)
    ld hl, OAM_BASE
    ld b, 160
    xor a
.clearOAM:
    ld [hli], a
    dec b
    jr nz, .clearOAM

    ; Değişkenleri sıfırla
    xor a
    ld [wScrollX], a
    ld [wJoypad], a
    ld [wPrevJoypad], a
    ld [wCurrentScore], a
    ld [wCurrentScore + 1], a
    ld [wHighScore], a
    ld [wHighScore + 1], a
    ld [wTotalScoreLo], a
    ld [wTotalScoreMid], a
    ld [wTotalScoreHi], a

    call StartNewRun
    call DrawStaticHUDLabels
    call RefreshHUDNumbers

    ld a, STATE_MENU
    ld [wGameState], a
    call DrawMenuScreen

    ld a, 7
    ld [rWX], a
    ld a, 128
    ld [rWY], a

    ld a, LCDCF_ON | LCDCF_BGON | LCDCF_OBJON | LCDCF_OBJ8 | LCDCF_WINON | LCDCF_WIN9C00
    ld [wLCDCShadow], a
    ld [rLCDC], a

    ld a, IEF_VBLANK
    ld [rIE], a
    ei

MainLoop:
    halt
    nop

    call ReadInputs
    ld a, [wGameState]

    cp STATE_MENU
    jr z, .doMenu

    cp STATE_PLAYING
    jr z, .doPlaying

    call UpdateGameOver
    jr MainLoop

.doMenu:
    call UpdateMenu
    jr MainLoop

.doPlaying:
    call UpdatePlaying
    jr MainLoop

; --- VBlank Bekleme (LCD Kapatma / Güvenli VRAM Geçişi İçin) ---
WaitVBlankSafe:
    ld a, [rLY]
    cp 144
    jr c, WaitVBlankSafe
    ret

; Ekran geçişinde tüm BG/Window haritasını güvenli yazmak için LCD'yi geçici kapatır
BeginBulkVRAMUpdate:
    call WaitVBlankSafe
    xor a
    ld [rLCDC], a
    ret

EndBulkVRAMUpdate:
    ld a, [wLCDCShadow]
    ld [rLCDC], a
    ret

; --- DMG Paletleri ---
InitDMGPalettes:
    ld a, %11100100
    ld [rBGP], a
    ld [rOBP0], a
    ld a, %11011000
    ld [rOBP1], a
    ret

; --- GBC Renk Paletleri ---
InitGBCPalettes:
    ld a, [wIsGBC]
    or a
    ret z

    ld a, $80
    ld [rBCPS], a
    ld hl, BGPal0Sky
    ld b, 8
.p0:
    ld a, [hli]
    ld [rBCPD], a
    dec b
    jr nz, .p0

    ld a, $88
    ld [rBCPS], a
    ld hl, BGPal1GrassTree
    ld b, 8
.p1:
    ld a, [hli]
    ld [rBCPD], a
    dec b
    jr nz, .p1

    ld a, $90
    ld [rBCPS], a
    ld hl, BGPal2Dirt
    ld b, 8
.p2:
    ld a, [hli]
    ld [rBCPD], a
    dec b
    jr nz, .p2

    ld a, $98
    ld [rBCPS], a
    ld hl, BGPal3FlowerRed
    ld b, 8
.p3:
    ld a, [hli]
    ld [rBCPD], a
    dec b
    jr nz, .p3

    ld a, $A0
    ld [rBCPS], a
    ld hl, BGPal4FlowerPurple
    ld b, 8
.p4:
    ld a, [hli]
    ld [rBCPD], a
    dec b
    jr nz, .p4

    ld a, $A8
    ld [rBCPS], a
    ld hl, BGPal5FlowerOrange
    ld b, 8
.p5:
    ld a, [hli]
    ld [rBCPD], a
    dec b
    jr nz, .p5

    ld a, $B0
    ld [rBCPS], a
    ld hl, BGPal6Cloud
    ld b, 8
.p6:
    ld a, [hli]
    ld [rBCPD], a
    dec b
    jr nz, .p6

    ld a, $80
    ld [rOCPS], a
    ld hl, ObjPal0Data
    ld b, 8
.o0:
    ld a, [hli]
    ld [rOCPD], a
    dec b
    jr nz, .o0

    ld a, $88
    ld [rOCPS], a
    ld hl, ObjPal1Data
    ld b, 8
.o1:
    ld a, [hli]
    ld [rOCPD], a
    dec b
    jr nz, .o1

    ld a, $90
    ld [rOCPS], a
    ld hl, ObjPal2Data
    ld b, 8
.o2:
    ld a, [hli]
    ld [rOCPD], a
    dec b
    jr nz, .o2
    ret

; --- Tek Hücre Tile ve GBC Palet Yazma ---
PutBGCell:
    ld a, d
    ld [hl], a
    ld a, [wIsGBC]
    or a
    ret z
    ld a, 1
    ld [rVBK], a
    ld a, e
    ld [hl], a
    xor a
    ld [rVBK], a
    ret

; --- 16-Bit Sayıyı (HL) 5 Basamaklı Tile Dizisine (wDigits5) Çevirir ---
; Onluk ağırlıklar: 10000 ($2710), 1000 ($03E8), 100 ($0064), 10 ($000A), 1
Format16BitTo5Tiles:
    push bc
    push de
    push hl

    ld de, wDigits5

    ; 10000
    ld bc, 10000
    call .extractDigit
    ld [de], a
    inc de

    ; 1000
    ld bc, 1000
    call .extractDigit
    ld [de], a
    inc de

    ; 100
    ld bc, 100
    call .extractDigit
    ld [de], a
    inc de

    ; 10
    ld bc, 10
    call .extractDigit
    ld [de], a
    inc de

    ; 1
    ld a, l
    add 8
    ld [de], a

    pop hl
    pop de
    pop bc
    ret

; HL içinden BC'yi tekrar çıkarır; bölüm + 8 (tile ID) A'da döner, kalan HL'de kalır
.extractDigit:
    ld a, 8              ; '0' tile indeksi
.subLoop:
    push hl
    ld a, l
    sub c
    ld l, a
    ld a, h
    sbc b
    ld h, a
    jr c, .restoreAndExit
    pop af               ; eski HL'yi at
    inc a
    ; A'yı korumak için stack kullan
    push af
    ld a, [wDigits5]     ; geçici kullanılmıyor; aşağıda tekrar ayarlanır
    pop af
    ; Daha temiz: sayacı C/B bozmadan E'de tutalım
    jr .subLoop

.restoreAndExit:
    pop hl
    ; Tam sayım için doğrudan 16-bit çıkarma döngüsü
    ld e, 8
.countLoop:
    ld a, l
    sub c
    ld d, a
    ld a, h
    sbc b
    jr c, .doneDigit
    ld h, a
    ld l, d
    inc e
    jr .countLoop
.doneDigit:
    ld a, e
    ret

; --- 2 Basamaklı (00..99) Tile Dönüşümü ---
SplitTwoDigits:
    ld b, 0
.tens:
    cp 10
    jr c, .ones
    sub 10
    inc b
    jr .tens
.ones:
    add 8
    ld c, a
    ld a, b
    add 8
    ld b, c
    ret

; --- Menü Ekranını Çiz ---
DrawMenuScreen:
    call BeginBulkVRAMUpdate
    xor a
    ld [wScrollX], a

    ld hl, _SCRN0
    ld bc, 32 * 13
.clearBG:
    ld a, 23
    ld [hli], a
    dec bc
    ld a, b
    or c
    jr nz, .clearBG

    ld c, 0
.mGrass:
    ld a, c
    cp 32
    jr nc, .mDirt
    ld hl, _SCRN0 + 32 * 13
    ld b, 0
    add hl, bc
    ld d, 46
    ld e, 1
    call PutBGCell
    inc c
    jr .mGrass

.mDirt:
    ld d, 14
.mDirtRow:
    ld a, d
    cp 18
    jr nc, .mTexts
    ld c, 0
.mDirtCol:
    ld a, c
    cp 32
    jr nc, .nextMRow
    call GetRowAddrHL
    ld b, 0
    add hl, bc
    push de
    ld d, 47
    ld e, 2
    call PutBGCell
    pop de
    inc c
    jr .mDirtCol
.nextMRow:
    inc d
    jr .mDirtRow

.mTexts:
    ; Satır 3: BEE GOLD COLLECTOR
    ld hl, _SCRN0 + 32 * 3 + 1
    ld a, 25 ; B
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 23
    ld [hli], a
    ld a, 30 ; G
    ld [hli], a
    ld a, 37 ; O
    ld [hli], a
    ld a, 34 ; L
    ld [hli], a
    ld a, 27 ; D
    ld [hli], a
    ld a, 23
    ld [hli], a
    ld a, 26 ; C
    ld [hli], a
    ld a, 37 ; O
    ld [hli], a
    ld a, 34 ; L
    ld [hli], a
    ld a, 34 ; L
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 26 ; C
    ld [hli], a
    ld a, 41 ; T
    ld [hli], a
    ld a, 37 ; O
    ld [hli], a
    ld a, 39 ; R
    ld [hli], a

    ; Satır 5: BGC
    ld hl, _SCRN0 + 32 * 5 + 8
    ld a, 25 ; B
    ld [hli], a
    ld a, 30 ; G
    ld [hli], a
    ld a, 26 ; C
    ld [hli], a

    ; Satır 7: arı ve altın ikonları
    ld hl, _SCRN0 + 32 * 7 + 8
    ld a, 0
    ld [hli], a
    ld a, 23
    ld [hli], a
    ld a, 4
    ld [hli], a

    ; Satır 10: PRESS START
    ld hl, _SCRN0 + 32 * 10 + 4
    ld a, 38 ; P
    ld [hli], a
    ld a, 39 ; R
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 40 ; S
    ld [hli], a
    ld a, 40 ; S
    ld [hli], a
    ld a, 23
    ld [hli], a
    ld a, 40 ; S
    ld [hli], a
    ld a, 41 ; T
    ld [hli], a
    ld a, 24 ; A
    ld [hli], a
    ld a, 39 ; R
    ld [hli], a
    ld a, 41 ; T
    ld [hli], a

    call EndBulkVRAMUpdate
    ret

; --- Oyun İçi Sahne: Bulut + 3 Ağaç + Çiçek + Çimen + Toprak ---
DrawPlayingBackground:
    call BeginBulkVRAMUpdate

    ld d, 0
.skyRow:
    ld a, d
    cp 13
    jr nc, .drawGrass
    ld c, 0
.skyCol:
    ld a, c
    cp 32
    jr nc, .nextSkyRow
    call GetRowAddrHL
    ld b, 0
    add hl, bc
    push de
    ld d, 7
    ld e, 0
    call PutBGCell
    pop de
    inc c
    jr .skyCol
.nextSkyRow:
    inc d
    jr .skyRow

.drawGrass:
    ld c, 0
.grassCol:
    ld a, c
    cp 32
    jr nc, .drawDirt
    ld hl, _SCRN0 + 32 * 13
    ld b, 0
    add hl, bc
    ld d, 46
    ld e, 1
    call PutBGCell
    inc c
    jr .grassCol

.drawDirt:
    ld d, 14
.dirtRow:
    ld a, d
    cp 18
    jr nc, .placeClouds
    ld c, 0
.dirtCol:
    ld a, c
    cp 32
    jr nc, .nextDirtRow
    call GetRowAddrHL
    ld b, 0
    add hl, bc
    push de
    ld d, 47
    ld e, 2
    call PutBGCell
    pop de
    inc c
    jr .dirtCol
.nextDirtRow:
    inc d
    jr .dirtRow

.placeClouds:
    ld hl, _SCRN0 + 32 * 2 + 2
    ld d, 54
    ld e, 6
    call PutBGCell

    ld hl, _SCRN0 + 32 * 2 + 3
    ld d, 55
    ld e, 6
    call PutBGCell

    ld hl, _SCRN0 + 32 * 4 + 12
    ld d, 55
    ld e, 6
    call PutBGCell

    ld hl, _SCRN0 + 32 * 4 + 13
    ld d, 54
    ld e, 6
    call PutBGCell

    ld hl, _SCRN0 + 32 * 2 + 22
    ld d, 54
    ld e, 6
    call PutBGCell

    ld hl, _SCRN0 + 32 * 3 + 27
    ld d, 55
    ld e, 6
    call PutBGCell

.placeTreesAndFlowers:
    ; 3 Farklı Ağaç Şekli (hasarsız)
    ld hl, _SCRN0 + 32 * 12 + 3
    ld d, 48
    ld e, 1
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 19
    ld d, 48
    ld e, 1
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 11
    ld d, 49
    ld e, 1
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 27
    ld d, 49
    ld e, 1
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 15
    ld d, 50
    ld e, 1
    call PutBGCell

    ; Farklı Şekillerde ve Renklerde Çiçekler (hasarsız)
    ld hl, _SCRN0 + 32 * 12 + 1
    ld d, 51
    ld e, 3
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 6
    ld d, 52
    ld e, 4
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 9
    ld d, 53
    ld e, 5
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 13
    ld d, 51
    ld e, 4
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 17
    ld d, 52
    ld e, 5
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 22
    ld d, 53
    ld e, 3
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 25
    ld d, 52
    ld e, 3
    call PutBGCell

    ld hl, _SCRN0 + 32 * 12 + 30
    ld d, 51
    ld e, 5
    call PutBGCell

    call EndBulkVRAMUpdate
    ret

GetRowAddrHL:
    push de
    ld hl, _SCRN0
    ld e, d
.loop:
    ld a, e
    or a
    jr z, .done
    ld a, 32
    add l
    ld l, a
    jr nc, .noCarry
    inc h
.noCarry:
    dec e
    jr .loop
.done:
    pop de
    ret

; --- Oyun Bitişi Ekranını Çiz (16-Bit Skorlar Dahil) ---
DrawGameOverScreen:
    call BeginBulkVRAMUpdate
    xor a
    ld [wScrollX], a

    ld hl, _SCRN0
    ld bc, 32 * 18
.clearGO:
    ld a, 23
    ld [hli], a
    dec bc
    ld a, b
    or c
    jr nz, .clearGO

    ; GAME OVER
    ld hl, _SCRN0 + 32 * 3 + 5
    ld a, 30 ; G
    ld [hli], a
    ld a, 24 ; A
    ld [hli], a
    ld a, 35 ; M
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 23
    ld [hli], a
    ld a, 37 ; O
    ld [hli], a
    ld a, 43 ; V
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 39 ; R
    ld [hli], a

    ; SCORE: xxxxx (16-bit)
    ld hl, _SCRN0 + 32 * 6 + 3
    ld a, 40 ; S
    ld [hli], a
    ld a, 26 ; C
    ld [hli], a
    ld a, 37 ; O
    ld [hli], a
    ld a, 39 ; R
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 22 ; :
    ld [hli], a

    ld a, [wCurrentScore]
    ld l, a
    ld a, [wCurrentScore + 1]
    ld h, a
    call Format16BitTo5Tiles
    ld de, wDigits5
    ld hl, _SCRN0 + 32 * 6 + 9
    ld b, 5
.copyCur5:
    ld a, [de]
    ld [hli], a
    inc de
    dec b
    jr nz, .copyCur5

    ; BEST: xxxxx (16-bit)
    ld hl, _SCRN0 + 32 * 8 + 3
    ld a, 25 ; B
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 40 ; S
    ld [hli], a
    ld a, 41 ; T
    ld [hli], a
    ld a, 22 ; :
    ld [hli], a
    ld a, 23
    ld [hli], a

    ld a, [wHighScore]
    ld l, a
    ld a, [wHighScore + 1]
    ld h, a
    call Format16BitTo5Tiles
    ld de, wDigits5
    ld hl, _SCRN0 + 32 * 8 + 9
    ld b, 5
.copyBest5:
    ld a, [de]
    ld [hli], a
    inc de
    dec b
    jr nz, .copyBest5

    ; TOTAL: xxxxx (alt 16-bit pencere/toplam)
    ld hl, _SCRN0 + 32 * 10 + 3
    ld a, 41 ; T
    ld [hli], a
    ld a, 37 ; O
    ld [hli], a
    ld a, 41 ; T
    ld [hli], a
    ld a, 24 ; A
    ld [hli], a
    ld a, 34 ; L
    ld [hli], a
    ld a, 22 ; :
    ld [hli], a

    ld a, [wTotalScoreLo]
    ld l, a
    ld a, [wTotalScoreMid]
    ld h, a
    call Format16BitTo5Tiles
    ld de, wDigits5
    ld hl, _SCRN0 + 32 * 10 + 9
    ld b, 5
.copyTot5:
    ld a, [de]
    ld [hli], a
    inc de
    dec b
    jr nz, .copyTot5

    ; PRESS START
    ld hl, _SCRN0 + 32 * 13 + 4
    ld a, 38 ; P
    ld [hli], a
    ld a, 39 ; R
    ld [hli], a
    ld a, 28 ; E
    ld [hli], a
    ld a, 40 ; S
    ld [hli], a
    ld a, 40 ; S
    ld [hli], a
    ld a, 23
    ld [hli], a
    ld a, 40 ; S
    ld [hli], a
    ld a, 41 ; T
    ld [hli], a
    ld a, 24 ; A
    ld [hli], a
    ld a, 39 ; R
    ld [hli], a
    ld a, 41 ; T
    ld [hli], a

    call EndBulkVRAMUpdate
    ret

; --- Alt HUD Etiketleri (_SCRN1) ---
DrawStaticHUDLabels:
    ld hl, _SCRN1
    ld bc, 32 * 4
.clearWin:
    ld a, 23
    ld [hli], a
    dec bc
    ld a, b
    or c
    jr nz, .clearWin

    ; Satır 0: L:xx 18S:xx S:xxxxx
    ld hl, _SCRN1 + 0
    ld [hl], 18 ; L
    inc hl
    ld [hl], 22 ; :

    ld hl, _SCRN1 + 5
    ld [hl], 9  ; 1
    inc hl
    ld [hl], 16 ; 8
    inc hl
    ld [hl], 19 ; S
    inc hl
    ld [hl], 22 ; :

    ld hl, _SCRN1 + 12
    ld [hl], 19 ; S
    inc hl
    ld [hl], 22 ; :

    ; Satır 1: H:xxxxx T:xxxxx
    ld hl, _SCRN1 + 32 + 0
    ld [hl], 20 ; H
    inc hl
    ld [hl], 22 ; :

    ld hl, _SCRN1 + 32 + 9
    ld [hl], 21 ; T
    inc hl
    ld [hl], 22 ; :
    ret

; --- Alt HUD 16-Bit Sayılarını Güncelle ---
RefreshHUDNumbers:
    ld a, [wLives]
    call SplitTwoDigits
    ld [_SCRN1 + 2], a
    ld a, b
    ld [_SCRN1 + 3], a

    ld a, [wSecsLeft]
    call SplitTwoDigits
    ld [_SCRN1 + 9], a
    ld a, b
    ld [_SCRN1 + 10], a

    ; Mevcut Skor (5 basamak)
    ld a, [wCurrentScore]
    ld l, a
    ld a, [wCurrentScore + 1]
    ld h, a
    call Format16BitTo5Tiles
    ld de, wDigits5
    ld hl, _SCRN1 + 14
    ld b, 5
.hudCur:
    ld a, [de]
    ld [hli], a
    inc de
    dec b
    jr nz, .hudCur

    ; En Yüksek Skor (5 basamak)
    ld a, [wHighScore]
    ld l, a
    ld a, [wHighScore + 1]
    ld h, a
    call Format16BitTo5Tiles
    ld de, wDigits5
    ld hl, _SCRN1 + 32 + 2
    ld b, 5
.hudHigh:
    ld a, [de]
    ld [hli], a
    inc de
    dec b
    jr nz, .hudHigh

    ; Toplam Skor (5 basamak)
    ld a, [wTotalScoreLo]
    ld l, a
    ld a, [wTotalScoreMid]
    ld h, a
    call Format16BitTo5Tiles
    ld de, wDigits5
    ld hl, _SCRN1 + 32 + 11
    ld b, 5
.hudTot:
    ld a, [de]
    ld [hli], a
    inc de
    dec b
    jr nz, .hudTot
    ret

; --- Yeni Tur Başlangıcı ---
StartNewRun:
    ld a, 3
    ld [wLives], a

    ld a, START_SECS
    ld [wSecsLeft], a

    xor a
    ld [wFrameCounter], a
    ld [wCurrentScore], a
    ld [wCurrentScore + 1], a

    ld a, 40
    ld [wBeeX], a
    ld a, 72
    ld [wBeeY], a

    call SpawnLoot
    call SpawnBug
    call RefreshHUDNumbers
    ret

; --- VBlank ---
VBlankHandler:
    push af
    push hl

    ld a, [wScrollX]
    ld [rSCX], a

    ld a, [wGameState]
    cp STATE_PLAYING
    jr nz, .hideSprites

    ld hl, OAM_BASE
    ld a, [wBeeY]
    ld [hli], a
    ld a, [wBeeX]
    ld [hli], a
    ld a, 0
    ld [hli], a
    xor a
    ld [hli], a

    ld a, [wLootY]
    ld [hli], a
    ld a, [wLootX]
    ld [hli], a
    call GetLootTileAndAttr
    ld [hli], a
    ld a, c
    ld [hli], a

    ld a, [wBugY]
    ld [hli], a
    ld a, [wBugX]
    ld [hli], a
    ld a, 6
    ld [hli], a
    ld a, [wBugColor]
    or a
    jr nz, .brownBug
    ld a, $12
    jr .setBugAttr
.brownBug:
    ld a, $11
.setBugAttr:
    ld [hli], a
    jr .done

.hideSprites:
    ld hl, OAM_BASE
    ld b, 12
    xor a
.hideLoop:
    ld [hli], a
    dec b
    jr nz, .hideLoop

.done:
    pop hl
    pop af
    reti

GetLootTileAndAttr:
    ld a, [wLootType]
    cp LOOT_SMALL_COIN
    jr z, .t1
    cp LOOT_MED_COIN
    jr z, .t2
    cp LOOT_BIG_COIN
    jr z, .t3
    cp LOOT_GOLD_BAR
    jr z, .t4

    ld a, 5
    ld c, $01
    ret
.t1:
    ld a, 1
    ld c, $00
    ret
.t2:
    ld a, 2
    ld c, $00
    ret
.t3:
    ld a, 3
    ld c, $00
    ret
.t4:
    ld a, 4
    ld c, $00
    ret

; --- Tuş Okuma ---
ReadInputs:
    ld a, [wJoypad]
    ld [wPrevJoypad], a

    ld a, P1F_GET_DPAD
    ld [rP1], a
    ld a, [rP1]
    ld a, [rP1]
    cpl
    and $0F
    ld b, a

    ld a, P1F_GET_BTN
    ld [rP1], a
    ld a, [rP1]
    ld a, [rP1]
    cpl
    and $0F
    swap a
    or b
    ld [wJoypad], a

    ld a, P1F_GET_NONE
    ld [rP1], a
    ret

; --- Menü Güncelleme ---
UpdateMenu:
    ld a, [wJoypad]
    ld b, a
    ld a, [wPrevJoypad]
    cpl
    and b
    ld c, a

    bit 7, c
    jr nz, .start
    bit 4, c
    ret z

.start:
    call StartNewRun
    call DrawPlayingBackground
    ld a, STATE_PLAYING
    ld [wGameState], a
    ret

; --- Oyun İçi Güncelleme ---
UpdatePlaying:
    ld a, [wScrollX]
    inc a
    ld [wScrollX], a

    call Update18SecLifeStack
    call MoveBee
    call MoveLootAndBug
    call CheckLootCollision
    call CheckBugCollision
    call RefreshHUDNumbers
    ret

; --- Oyun Sonu Güncelleme ---
UpdateGameOver:
    ld a, [wJoypad]
    ld b, a
    ld a, [wPrevJoypad]
    cpl
    and b
    bit 7, a
    ret z

    ld a, STATE_MENU
    ld [wGameState], a
    call DrawMenuScreen
    ret

; --- 18 Saniyede Bir +2 Can (Stacklenebilir) ---
Update18SecLifeStack:
    ld a, [wFrameCounter]
    inc a
    cp FRAMES_PER_SEC
    jr c, .saveFrames

    xor a
    ld [wFrameCounter], a

    ld a, [wSecsLeft]
    dec a
    jr nz, .saveSecs

    ld a, START_SECS
    ld [wSecsLeft], a

    ld a, [wLives]
    add 2
    jr nc, .saveLives
    ld a, 99
.saveLives:
    ld [wLives], a
    ret

.saveSecs:
    ld [wSecsLeft], a
    ret

.saveFrames:
    ld [wFrameCounter], a
    ret

; --- Arı Hareketi ---
MoveBee:
    ld a, [wJoypad]
    ld b, a

.right:
    bit 0, b
    jr z, .left
    ld a, [wBeeX]
    cp 152
    jr nc, .left
    add 2
    ld [wBeeX], a

.left:
    bit 1, b
    jr z, .up
    ld a, [wBeeX]
    cp 12
    jr c, .up
    sub 2
    ld [wBeeX], a

.up:
    bit 2, b
    jr z, .down
    ld a, [wBeeY]
    cp 20
    jr c, .down
    sub 2
    ld [wBeeY], a

.down:
    bit 3, b
    ret z
    ld a, [wBeeY]
    cp 112
    ret nc
    add 2
    ld [wBeeY], a
    ret

; --- Ganimet ve Böcek Hareketi ---
MoveLootAndBug:
    ld a, [wLootX]
    dec a
    cp 8
    jr nc, .saveLootX
    call SpawnLoot
    jr .moveBug

.saveLootX:
    ld [wLootX], a

.moveBug:
    ld a, [wBugX]
    dec a
    dec a
    cp 8
    jr nc, .saveBugX
    call SpawnBug
    ret

.saveBugX:
    ld [wBugX], a

    ld a, [wBugDir]
    or a
    jr nz, .bugUp
    ld a, [wBugY]
    inc a
    cp 108
    jr c, .saveBugY
    ld a, 1
    ld [wBugDir], a
    ret

.bugUp:
    ld a, [wBugY]
    dec a
    cp 24
    jr nc, .saveBugY
    xor a
    ld [wBugDir], a
    ret

.saveBugY:
    ld [wBugY], a
    ret

; --- Ganimet Üretimi ---
SpawnLoot:
    ld a, 160
    ld [wLootX], a

    ld a, [rDIV]
    and $3F
    add 32
    ld [wLootY], a

    ld a, [rDIV]
    and $0F
    jr nz, .coinsAndBar
    ld a, LOOT_CAGED_BABY
    ld [wLootType], a
    ret

.coinsAndBar:
    ld a, [rDIV]
    swap a
    and $03
    ld [wLootType], a
    ret

; --- Böcek Üretimi ---
SpawnBug:
    ld a, 164
    ld [wBugX], a

    ld a, [rDIV]
    add $29
    and $3F
    add 32
    ld [wBugY], a

    ld a, [rDIV]
    and $01
    ld [wBugColor], a

    ld a, [rDIV]
    and $01
    ld [wBugDir], a
    ret

; --- Ganimet Toplama ---
CheckLootCollision:
    ld a, [wBeeX]
    ld b, a
    ld a, [wLootX]
    sub b
    jr nc, .dx
    cpl
    inc a
.dx:
    cp 7
    ret nc

    ld a, [wBeeY]
    ld b, a
    ld a, [wLootY]
    sub b
    jr nc, .dy
    cpl
    inc a
.dy:
    cp 7
    ret nc

    call AwardLootPoints
    call SpawnLoot
    ret

AwardLootPoints:
    ld a, [wLootType]
    cp LOOT_SMALL_COIN
    jr z, .p10
    cp LOOT_MED_COIN
    jr z, .p25
    cp LOOT_BIG_COIN
    jr z, .p40
    cp LOOT_GOLD_BAR
    jr z, .p50
    ld a, 75
    jr .addA

.p10:
    ld a, 10
    jr .addA
.p25:
    ld a, 25
    jr .addA
.p40:
    ld a, 40
    jr .addA
.p50:
    ld a, 50

.addA:
    ld c, a
    ld a, [wCurrentScore]
    add c
    ld [wCurrentScore], a
    ld a, [wCurrentScore + 1]
    adc 0
    ld [wCurrentScore + 1], a
    ret

; --- Böcek Çarpışması ---
CheckBugCollision:
    ld a, [wBeeX]
    ld b, a
    ld a, [wBugX]
    sub b
    jr nc, .bdx
    cpl
    inc a
.bdx:
    cp 6
    ret nc

    ld a, [wBeeY]
    ld b, a
    ld a, [wBugY]
    sub b
    jr nc, .bdy
    cpl
    inc a
.bdy:
    cp 6
    ret nc

    ld a, [wLives]
    dec a
    ld [wLives], a
    jr z, .gameOver

    call SpawnBug
    ret

.gameOver:
    call RecordScores
    call RefreshHUDNumbers
    ld a, STATE_GAMEOVER
    ld [wGameState], a
    call DrawGameOverScreen
    ret

; --- 16-Bit En Yüksek Skor ve 24-Bit Toplam Skor ---
RecordScores:
    ; wCurrentScore (16-bit) > wHighScore (16-bit)
    ld a, [wCurrentScore + 1]
    ld b, a
    ld a, [wHighScore + 1]
    cp b
    jr c, .newHigh
    jr nz, .addTotal

    ld a, [wCurrentScore]
    ld b, a
    ld a, [wHighScore]
    cp b
    jr nc, .addTotal

.newHigh:
    ld a, [wCurrentScore]
    ld [wHighScore], a
    ld a, [wCurrentScore + 1]
    ld [wHighScore + 1], a

.addTotal:
    ld a, [wTotalScoreLo]
    ld c, a
    ld a, [wCurrentScore]
    add c
    ld [wTotalScoreLo], a

    ld a, [wTotalScoreMid]
    ld c, a
    ld a, [wCurrentScore + 1]
    adc c
    ld [wTotalScoreMid], a

    ld a, [wTotalScoreHi]
    adc 0
    ld [wTotalScoreHi], a
    ret

; --- GBC Palet Tabloları ---
BGPal0Sky:
    DW $7F52, $7FE0, $5E8C, $2946
BGPal1GrassTree:
    DW $3E00, $2A00, $1580, $1084
BGPal2Dirt:
    DW $1D53, $112A, $08C5, $0421
BGPal3FlowerRed:
    DW $0000, $7FE0, $1C1F, $0810
BGPal4FlowerPurple:
    DW $0000, $7FE0, $5C15, $280A
BGPal5FlowerOrange:
    DW $0000, $7FE0, $023F, $0118
BGPal6Cloud:
    DW $7F52, $7FFF, $6B5A, $4A52

ObjPal0Data:
    DW $0000, $03FF, $023F, $1084
ObjPal1Data:
    DW $0000, $1D53, $0E4A, $0823
ObjPal2Data:
    DW $0000, $3DEF, $18C6, $0421

; --- Kod ile Üretilen 2BPP Pixel Art ve Karakter Tile'ları ---
SECTION "GeneratedGraphics", ROM0
GeneratedTiles:
    ; Tile 0: Arı
    DrawArt8x8 \
        "..3..3..", \
        ".1.33.1.", \
        "1111111.", \
        "32232233", \
        "32232233", \
        ".11311..", \
        "..333...", \
        "...3...."

    ; Tile 1..5: Ganimetler
    DrawArt8x8 "........", "...11...", "..1221..", "..1221..", "...11...", "........", "........", "........" ; 1: +10
    DrawArt8x8 "...11...", "..1221..", ".122221.", ".122221.", ".122221.", "..1221..", "...11...", "........" ; 2: +25
    DrawArt8x8 "..1111..", ".122221.", "12211221", "12222221", "12222221", "12211221", ".122221.", "..1111.." ; 3: +40
    DrawArt8x8 "........", ".111111.", "12222221", "12122121", "12222221", "12222221", ".111111.", "........" ; 4: +50
    DrawArt8x8 "33333333", "3.1..1.3", "31111113", "3.2323.3", "3.2323.3", "3.1111.3", "3..33..3", "33333333" ; 5: +75

    ; Tile 6: Böcek
    DrawArt8x8 "3..33..3", ".3.33.3.", "..3333..", "3.3223.3", "33322333", ".333333.", "3.3..3.3", ".3....3."

    ; Tile 7: Gökyüzü
    DrawArt8x8 "........", "....1...", "........", "........", ".1......", "........", "........", "........"

    ; Tile 8..17: Rakamlar '0'..'9'
    DrawArt8x8 ".33333..", ".3....3.", ".3...33.", ".3..3.3.", ".3.3..3.", ".3....3.", ".33333..", "........" ; 8: 0
    DrawArt8x8 "...33...", "..3.3...", "....3...", "....3...", "....3...", "....3...", ".33333..", "........" ; 9: 1
    DrawArt8x8 ".33333..", "3.....3.", "......3.", "..3333..", ".3......", ".3......", ".333333.", "........" ; 10: 2
    DrawArt8x8 ".33333..", "3.....3.", "......3.", "..3333..", "......3.", "3.....3.", ".33333..", "........" ; 11: 3
    DrawArt8x8 "....33..", "...3.3..", "..3..3..", ".3...3..", ".333333.", ".....3..", ".....3..", "........" ; 12: 4
    DrawArt8x8 ".333333.", ".3......", ".33333..", "......3.", "......3.", "3.....3.", ".33333..", "........" ; 13: 5
    DrawArt8x8 "..3333..", ".3......", ".3......", ".33333..", ".3....3.", ".3....3.", "..3333..", "........" ; 14: 6
    DrawArt8x8 ".333333.", "3....3..", "....3...", "...3....", "..3.....", "..3.....", "..3.....", "........" ; 15: 7
    DrawArt8x8 "..3333..", ".3....3.", ".3....3.", "..3333..", ".3....3.", ".3....3.", "..3333..", "........" ; 16: 8
    DrawArt8x8 "..3333..", ".3....3.", ".3....3.", "..33333.", "......3.", "......3.", "..3333..", "........" ; 17: 9

    ; Tile 18..23: HUD Etiketleri
    DrawArt8x8 ".3......", ".3......", ".3......", ".3......", ".3......", ".3......", ".33333..", "........" ; 18: L
    DrawArt8x8 "..3333..", ".3....3.", ".3......", "..3333..", "......3.", ".3....3.", "..3333..", "........" ; 19: S
    DrawArt8x8 ".3....3.", ".3....3.", ".3....3.", ".333333.", ".3....3.", ".3....3.", ".3....3.", "........" ; 20: H
    DrawArt8x8 ".333333.", "...33...", "...33...", "...33...", "...33...", "...33...", "...33...", "........" ; 21: T
    DrawArt8x8 "........", "........", "...33...", "........", "...33...", "........", "........", "........" ; 22: :
    DrawArt8x8 "........", "........", "........", "........", "........", "........", "........", "........" ; 23: ' '

    ; Tile 24..45: İngilizce Harfler
    DrawArt8x8 "..333...", ".3...3..", "3.....3.", "3333333.", "3.....3.", "3.....3.", "3.....3.", "........" ; 24: A
    DrawArt8x8 "333333..", "3.....3.", "3.....3.", "333333..", "3.....3.", "3.....3.", "333333..", "........" ; 25: B
    DrawArt8x8 ".33333..", "3.....3.", "3.......", "3.......", "3.......", "3.....3.", ".33333..", "........" ; 26: C
    DrawArt8x8 "33333...", "3....3..", "3.....3.", "3.....3.", "3.....3.", "3....3..", "33333...", "........" ; 27: D
    DrawArt8x8 "333333..", "3.......", "3.......", "33333...", "3.......", "3.......", "333333..", "........" ; 28: E
    DrawArt8x8 "333333..", "3.......", "3.......", "33333...", "3.......", "3.......", "3.......", "........" ; 29: F
    DrawArt8x8 ".33333..", "3.....3.", "3.......", "3..3333.", "3.....3.", "3.....3.", ".33333..", "........" ; 30: G
    DrawArt8x8 "3.....3.", "3.....3.", "3.....3.", "3333333.", "3.....3.", "3.....3.", "3.....3.", "........" ; 31: H
    DrawArt8x8 ".33333..", "...3....", "...3....", "...3....", "...3....", "...3....", ".33333..", "........" ; 32: I
    DrawArt8x8 "3....3..", "3...3...", "3..3....", "333.....", "3..3....", "3...3...", "3....3..", "........" ; 33: K
    DrawArt8x8 "3.......", "3.......", "3.......", "3.......", "3.......", "3.......", "333333..", "........" ; 34: L
    DrawArt8x8 "3.....3.", "33...33.", "3.3.3.3.", "3..3..3.", "3.....3.", "3.....3.", "3.....3.", "........" ; 35: M
    DrawArt8x8 "3.....3.", "33....3.", "3.3...3.", "3..3..3.", "3...3.3.", "3....33.", "3.....3.", "........" ; 36: N
    DrawArt8x8 ".33333..", "3.....3.", "3.....3.", "3.....3.", "3.....3.", "3.....3.", ".33333..", "........" ; 37: O
    DrawArt8x8 "333333..", "3.....3.", "3.....3.", "333333..", "3.......", "3.......", "3.......", "........" ; 38: P
    DrawArt8x8 "333333..", "3.....3.", "3.....3.", "333333..", "3..3....", "3...3...", "3....3..", "........" ; 39: R
    DrawArt8x8 ".33333..", "3.....3.", "3.......", ".33333..", "......3.", "3.....3.", ".33333..", "........" ; 40: S
    DrawArt8x8 "3333333.", "...3....", "...3....", "...3....", "...3....", "...3....", "...3....", "........" ; 41: T
    DrawArt8x8 "3.....3.", "3.....3.", "3.....3.", "3.....3.", "3.....3.", "3.....3.", ".33333..", "........" ; 42: U
    DrawArt8x8 "3.....3.", "3.....3.", "3.....3.", "3.....3.", ".3...3..", "..3.3...", "...3....", "........" ; 43: V
    DrawArt8x8 "3.....3.", "3.....3.", "3.....3.", "3..3..3.", "3.3.3.3.", "33...33.", "3.....3.", "........" ; 44: W
    DrawArt8x8 "3.....3.", ".3...3..", "..3.3...", "...3....", "..3.3...", ".3...3..", "3.....3.", "........" ; 45: Y

    ; Tile 46..47: Çimen ve Toprak
    DrawArt8x8 ".3.3..3.", "33.3333.", "33333333", "23322332", "22222222", "12211221", "11111111", "11111111" ; 46: Çimen
    DrawArt8x8 "22222222", "21222322", "22222222", "32221222", "22222222", "22322212", "22222222", "12222223" ; 47: Toprak

    ; Tile 48..50: 3 Ağaç Şekli
    DrawArt8x8 "..2222..", ".222222.", "22222222", "22222222", ".222222.", "...33...", "...33...", "...33..." ; 48
    DrawArt8x8 "...22...", "..2222..", ".222222.", "..2222..", ".222222.", "22222222", "...33...", "...33..." ; 49
    DrawArt8x8 "........", ".222..22", "22222222", "22222222", ".222222.", "..3..3..", "..3..3..", "..3..3.." ; 50

    ; Tile 51..53: Çiçek Şekilleri
    DrawArt8x8 "...22...", "...22...", ".221122.", "22122122", "22122122", ".221122.", "...22...", "...22..." ; 51
    DrawArt8x8 "........", ".2.22.2.", ".222222.", ".221122.", "..2222..", "...22...", "...22...", "........" ; 52
    DrawArt8x8 "........", ".2..2..2", "..2222..", ".221122.", ".221122.", "..2222..", ".2..2..2", "........" ; 53

    ; Tile 54..55: Bulutlar
    DrawArt8x8 "........", "..111...", ".111111.", "11111111", "11222211", ".222222.", "........", "........" ; 54
    DrawArt8x8 "........", "........", "...1111.", ".1111111", "11222221", ".222222.", "........", "........" ; 55
GeneratedTilesEnd:
