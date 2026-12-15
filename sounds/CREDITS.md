# Звуки: источники и лицензии

Все записи в этой папке собраны скриптом `art/build_sounds.py` из открытых библиотек:
перевод в моно 44.1 кГц, обрезка тишины, выравнивание громкости, склейка (перезарядки, удары по стенам),
бесшовные петли для фона — и сохранение в OGG Vorbis. Если какого-то файла нет, игра синтезирует звук сама
(`scripts/sfx.gd`), поэтому вой волка (`howl`) и катушка удочки (`reel`) пока процедурные.

## CC BY 4.0 — нужна атрибуция

**"Oculus Audio Pack 01" by Oculus VR, LLC**
(https://developers.meta.com/vr/downloads/package/oculus-audio-pack-1/), licensed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Files renamed to the UCS naming convention;
OGG previews transcoded from the original WAVs. Взяты из репозитория
[facebookincubator/Meta-open-sound](https://github.com/facebookincubator/Meta-open-sound) (`corpora/oculus-audio-pack`).
Изменения: обрезка, смена высоты тона, фильтры, склейка с другими записями.

Использованы в: `hurt_*`, `death`, `groan_*`, `rise`, `step_*` (трава, доски, бетон, земля), `pickup_*`, `bag`, `open`,
`coin`, `click`, `craft`, `door_open`, `door_close`, `hit_4`, `chop_*`, `timber`, `thud`, `crack_*`, `break_wood`, `grunt_*`,
`growl_2`, `shell_*`, `tick`, `surf`, `forest_day`, `forest_night`.

## CC0 — общественное достояние (атрибуция не обязательна, но указываем)

| Библиотека | Где взята | Звуки в игре |
|---|---|---|
| The Free Firearm Sound Library — Jaszczak, Nelson, Heras, Nanney | [blkpanfa/sidekick-sounds](https://github.com/blkpanfa/sidekick-sounds) (`gun/…`), [buddingmonkey/FreeFirearmsSFXLibrary](https://github.com/buddingmonkey/FreeFirearmsSFXLibrary) (Master Tracks: 1911, Charles Daly, Mosin Nagant) | `pistol_*`, `shotgun_*`, `rifle_*` (вблизи и вдали), `reload_pistol`, `reload_shotgun`, `reload_rifle`, `bolt`, `dry` |
| Medieval Sound Effects — Still North Media | [blkpanfa/sidekick-sounds](https://github.com/blkpanfa/sidekick-sounds) (`sword/…`) | `swing_*`, `arrow_by` |
| Kenney Impact Sounds — Kenney (kenney.nl) | [Boyquotes/kenney-impact-sounds-for-godot](https://github.com/Boyquotes/kenney-impact-sounds-for-godot) | `hit_1..3`, `mine_*`, `place_*`, `hit_wood_*`, `hit_stone_*`, `repair`, `craft`, `bell_*` |
| "fire seamless" — Ziph (OpenGameArt, «Some sounds») | [zuujis-cc0/opengameart-sound-effect-5](https://github.com/zuujis-cc0/opengameart-sound-effect-5) | `fire_loop`, `burn` |
| "swim", "break_stone" — Spring Spring (OpenGameArt, «Various sound effects») | [zuujis-cc0/opengameart-sound-effect-6](https://github.com/zuujis-cc0/opengameart-sound-effect-6) | `step_water_1`, `break_stone` |
| "splash1", "splash2" — n4 (OpenGameArt, «Basic sound effects») | [zuujis-cc0/opengameart-sound-effect-8](https://github.com/zuujis-cc0/opengameart-sound-effect-8) | `splash_*` |
| "crunch" — cogitollc (OpenGameArt, «Crunch sounds (cucumber)») | там же | `eat_*` |
| "dog growl" — bonebrah (OpenGameArt) | там же | `growl_1` |
| "English Longbow Shoot / Nock Arrow" — MedicineStorm (OpenGameArt, «Medieval sound effects: weapon textures») | там же | `bow`, `reload_bow` |
| "match" — laleksic (OpenGameArt, «Various sound effects») | там же | `torch_on` |

Страницы OpenGameArt: `https://opengameart.org/content/<название>`, например
https://opengameart.org/content/crunch-sounds-cucumber, https://opengameart.org/content/dog-growl,
https://opengameart.org/content/medieval-sound-effects-weapon-textures.
