# VelaColorNet v1.0.0 — Model Card

Real-time perceptual neural network powering Vela Player's automatic speaking-character subtitle coloring from exact hair & eye pigments.

## Training Corpus (Strictly Colored ASS/SSA Fansub Styles)
- **Total unique perceptually deduplicated colored styles**: `1849`
- **Total raw colored style/inline entries scanned**: `73036`
- **Strict filtering**: monochrome white/gray/black discarded (`max(primary_chroma, outline_chroma) >= 14.0` in CIE-L*a*b*, `alpha < 128`, `outline >= 0.5`, `WCAG contrast >= 2.8`).
- **Training paired examples**: `14040` (`11232` train / `2808` held-out test, stratified by 12 hue sectors).
- **Character anchors**: `90` explicit anime/live-action & Tidal-Fansub character hair/eye ↔ subtitle style pairs.

### Source Repositories
- `kakashi1987/aegisub-lua-pyonfx-karaoke-fx-collection`: 887 unique colored styles
- `qiusj759039257/LKSUB`: 569 unique colored styles
- `EliteFansub/Fansub`: 254 unique colored styles
- `winddramon/Tidal-Fansub`: 59 unique colored styles
- `Seekladoom/Aegisub-Karaoke-Effect-481-Templates`: 59 unique colored styles
- `arcusmaximus/YTSubConverter`: 21 unique colored styles

### Color Role Distribution
- `dual_colored`: 222
- `primary_colored`: 574
- `outline_colored`: 1053

## Architecture
- **Input (24 features)**: Hair CIE-L*a*b* + polar chroma/sin/cos hue (6), Eye CIE-L*a*b* + polar chroma/sin/cos hue (6), Hair↔Eye ΔE + heterochromia flag (2), Live subtitle-zone scene background L*a*b*C* (4), Mode hair weight + vibrancy + fidelity (3), Hair/Eye confidence + dark-hair ratio (3).
- **Backbone**: `StandardScaler(24) → Dense(24→64) + SiLU → ResidualBlock(64→64→64) + SiLU → Dense(64→48) + SiLU`
- **Multi-Task Heads**:
  - `ColorHead(48→10)`: Primary `L*a*b*`, Outline `L*a*b*`, Glow `L*a*b*`, Outline Width
  - `StrategyHead(48→4)`: Softmax over `hair_primary`, `eye_primary`, `hair_fill_eye_outline`, `eye_fill_hair_outline`
- **Composite Perceptual Loss**: Huber color loss + angular cosine **Hue Fidelity Loss** + **Readability Luminance Contrast Hinge Penalty** (`|L_p - L_o| >= 42`) + Strategy Cross-Entropy.
- **Optimization**: AdamW, Cosine Annealing LR, L2 weight decay (`1e-4`), gradient clipping, early stopping (ran `111` epochs, best val loss `0.016012`).

## 5-Fold Cross-Validation (`VelaColorNet`)
- Mean Primary ΔE76: **16.889 ± 0.199**
- Mean Hue Error: **6.20° ± 0.07°**
- Mean WCAG AA (≥4.5:1) Pass Rate: **98.76%**
- Mean Strategy Accuracy: **97.23%**

## Held-Out Stratified Test Set Benchmark
| Model | Primary ΔE76 ↓ | Outline ΔE76 ↓ | Hue Error ↓ | WCAG AA ↑ | WCAG AAA ↑ | Strategy Acc ↑ |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| `HeuristicBaseline` | 33.011 | 40.433 | 11.32° | 44.23% | 21.15% | N/A |
| `RidgeRegression` | 27.826 | 30.116 | 22.94° | 67.41% | 21.01% | N/A |
| `HistGradientBoosting` | 11.036 | 19.181 | 6.80° | 78.21% | 26.57% | N/A |
| `VelaColorNet` | 16.333 | 26.168 | 6.16° | 95.05% | 27.74% | 97.26% |
