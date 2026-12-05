# CC0 音效素材来源

本目录的 WAV 仅作为 `src/Sfx.gd` 的素材床，与程序化合成分层混音。所有素材均为 **CC0 1.0 Universal（公共领域贡献）**，可商用、可修改、无需署名；以下署名仅用于来源追溯。

授权协议全文：https://creativecommons.org/publicdomain/zero/1.0/

| 文件 | 原作品 | 作者 | 授权 | 来源页 | 原始直链 | 处理 |
| --- | --- | --- | --- | --- | --- | --- |
| `storm_thunder.wav` | Rain + Long Thunder | wuxiascrub | CC0 | https://opengameart.org/content/rain-long-thunder | https://opengameart.org/sites/default/files/rain-thunder.ogg | 截取 21.8–25.8s，重采样为 22.05kHz 单声道 16-bit |
| `wind_loop.wav` | Short wind sound | remaxim | CC0 | https://opengameart.org/content/short-wind-sound | https://opengameart.org/sites/default/files/short%20wind%20sound.wav | 截取 0.15–2.05s，首尾 0.14s 交叉淡化做成 1.76s 无缝循环；22.05kHz 单声道 16-bit |
| `chant_monks.wav` | Chant | christislord | CC0 | https://opengameart.org/content/chant | https://opengameart.org/sites/default/files/chant_0.ogg | 截取 117–121s，重采样为 22.05kHz 单声道 16-bit |
| `quake_rumble.wav` | Earthquake and Open sesame | mieki256 | CC0 | https://opengameart.org/content/earthquake-and-open-sesame | https://opengameart.org/sites/default/files/shake.flac | 截取 0–3.5s，重采样为 22.05kHz 单声道 16-bit |

映射关系（见 `src/Sfx.gd` 的 `CC0_BEDS`）：

- `w_storm` ← `storm_thunder.wav`
- `w_tornado` / `w_sand` / `w_quicksand` / `ev_blizzard` ← `wind_loop.wav`（循环素材，不同滤波与播放速率）
- `ev_eruption` / `ev_earthquake` ← `quake_rumble.wav`
- `ev_wanfo_chao` / `ev_buddha_palm` ← `chant_monks.wav`（不同滤波与播放速率）

其余音效全部由 `src/Sfx.gd` 运行时合成。
