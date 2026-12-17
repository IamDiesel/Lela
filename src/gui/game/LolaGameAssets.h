#pragma once
#include <stdint.h>

// Automatisch erzeugt durch tools/build_lola_game_assets.py.
#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    uint16_t w;
    uint16_t h;
    const uint16_t* palette; // 256 RGB565-Eintraege; Index 0 = transparent
    const uint8_t*  pixels;  // w * h Indizes
} LolaSprite8;

extern const LolaSprite8 spr_lola_jump;
extern const LolaSprite8 spr_lola_climb;
extern const LolaSprite8 spr_lola_sleep_basket;
extern const LolaSprite8 spr_lola_snooty;
extern const LolaSprite8 spr_baby_chase_0;
extern const LolaSprite8 spr_baby_chase_1;
extern const LolaSprite8 spr_bowl_salmon;
extern const LolaSprite8 spr_bowl_kibble;
extern const LolaSprite8 spr_saucer_milk;
extern const LolaSprite8 spr_cat_flap;
extern const LolaSprite8 spr_basket_empty;
extern const LolaSprite8 spr_catmat;
extern const LolaSprite8 spr_fox_friend;
extern const LolaSprite8 spr_duckling_friend;
extern const LolaSprite8 spr_orange_cat_0;
extern const LolaSprite8 spr_orange_cat_1;
extern const LolaSprite8 spr_grass_tuft;
extern const LolaSprite8 spr_towel_station;
extern const LolaSprite8 spr_mr_snuggles;
extern const LolaSprite8 spr_worm;
extern const LolaSprite8 spr_beetle;
extern const LolaSprite8 spr_hedgehog;
extern const LolaSprite8 spr_vacbot;
extern const LolaSprite8 spr_magpie_0;
extern const LolaSprite8 spr_magpie_1;

#ifdef __cplusplus
}
#endif
