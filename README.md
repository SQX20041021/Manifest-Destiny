# 昭昭天命 · Manifest Destiny

1836 年全球工业时代大战略原型。Godot 4.5.1 + GDScript（表现层）／C++ GDExtension（模拟内核）。

玩法模型参考 Victoria 3 的公开设计思路，属原创简化实现：**不包含**任何 Victoria 3 源码、游戏文件或美术资源。

## 目录

| 路径 | 内容 |
| --- | --- |
| `scripts/` | GDScript：`sim/` 模拟、`map/` 近景 3D 与远景 2D 地图、`ui/` 界面、`interface/` 交互派发 |
| `shaders/` | 近景 3D 地图着色器（地形／河流／道路／植被／城市／云层等） |
| `native/` | GDExtension C++ 源码与头文件，编译产物在 `bin/` |
| `tools/` | 离线资产与数据管线（Python 为主），把 Natural Earth、historical-basemaps 等源数据烘焙成 `assets/` |
| `tests/` | Godot headless 测试场景 |
| `assets/` | 运行时资源（部分未入库，见下） |

## 运行

1. Godot 4.5.1 打开 `project.godot`。
2. 若需重编内核：`python native/build.py`（依赖 godot-cpp 与 MinGW，输出到 `bin/libmanifest_sim.windows.x86_64.dll`）。
3. 导出 Windows 可执行文件用 `export_presets.cfg` 的 preset.0。

## 未入库的生成资产

`.gitignore` 排除了体积大且可由 `tools/` 重新烘焙的文件：

- `assets/terrain/` — `build_terrain_assets.py`、`build_stage2_terrain.py`、`build_foliage_atlas.py`、`build_plains_detail.py`
- `assets/world_atlas.png` — `atlas_renderer.py`
- `assets/world_dem.png` — `build_stage2_terrain.py` 读取的高程输入
- `assets/world_forests.bin`、`assets/world_forests_lod1.bin` — `build_stage3_forests.py`

`tools/cache/` 存放下载的源数据集（Natural Earth、HYP_50M_SR_W、game-icons 图标包等），同样不入库；重跑 `tools/` 会自动获取。

字体为 SIL OFL 1.1 的 Noto Serif SC／Noto Sans SC，未入库（约 25 MB），从 [Google Fonts](https://fonts.google.com/noto) 下载后放到 `assets/fonts/`，命名 `Display.ttf`／`Body.ttf`／`Numbers.ttf`。

每个脚本的输入输出写在其模块 docstring 里，按依赖顺序执行即可重建。

## 许可与署名

完整第三方来源与许可证见 `CREDITS.txt`、`assets/ui/LICENSES.txt`、`assets/data/world_license.txt`。
地图底图数据为 GPL-3.0（historical-basemaps）＋公有领域（Natural Earth）；UI 素材为 CC0／CC-BY。
