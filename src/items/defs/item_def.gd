## 物品定义（02-item.md §4.1）。
##
## 一种物品的**静态属性**。归属本系统（02）；01 的盒子只**引用**它，不定义它。
##
## v0.7 术语合并后，「物资」与「款」已统一为「物品」——**池中的物品就是你得到的物品**，
## 因此本类**没有任何产出映射字段**（yield_material_id / yield_amount 已删除）。
##
## v0.9 新增 `size`：**不是容量字段**，而是定义级常量（同种物品大小相同）；
## 容量在仓库上、不在物品定义上。所以这**不是** v0.6 已删除的"堆叠上限 / 背包格"从后门回来。
@tool
class_name ItemDef
extends Resource

@export var item_id: StringName = &""       # 唯一 id，推荐 = "<category>_<quality>"
@export var display_name: String = ""       # 展示名，如"星尘·精良"
@export var category: StringName = &""      # 类别，指向 ItemCategoryDef.category_id
## 物品品质 `quality`（6 档，★ v0.22 起）。★ v0.61：**套系品质已删除**，物品品质只用于"盲盒品质映射"。
## 白 1 / 绿 2 / 蓝 3 / 紫 4 / 金 5 / 红 6（`ItemConstants.QUALITY_*`，02-item.md §5.1）。
## 越界由校验器 **V8** 拦下（`ItemCatalog.validate()`），不是靠 `@export_range`（它只约束检查器）。
@export_range(1, 6) var quality: int = 1
## ★ v0.52（用户裁决）：**物品的价值就是它的金币售价——同一个字段、同一个数**。
##
## 旧版有两个字段（`value` = TVU 账面价值 / `sell_gold` = 金币售价），它们**互不换算**，
## 结果同一件物品在"期望"和"卖出去"两处显示两个不同的数。用户裁决合并成一个：
## **`value` 的单位是金币**，取原 `sell_gold` 的阶梯（品质 1–6 → **2 / 4 / 8 / 16 / 32 / 64**）。
## TVU 作为概念退场：`07` 的 `M̄ = Σ(pᵢ × valueᵢ)` 现在**直接就是金币期望**。
##
## · **`0` = 不可售**（不是"免费送"）：卖出入口必须报 `not_sellable`；
## · **标定归核心 D26**：售价是"金币供给"的第二条来源（第一条是任务奖励），
##   定高了会冲垮 v0.19 的金币闸门（D25），必须与 `ModuleDef.gold_cost` 一起测。
@export var value: int = 1
## ★ v0.37：**尺寸改为二维向量**（`宽 × 高`，单位 = 仓库网格的一格）。
##
## · **占格数 = `size.x * size.y`**（容量记账按格数：`ItemService.warehouse_used` 就是"已占格数"）；
## · **容量 `warehouse_capacity` 也按格数计**（★ v0.84：默认 **1008** 格 = 12 列 × 84 行）；
## · **两个分量都必须 ≥ 1**（校验器 V2），任一分量为 0 会让物品"不占地方"，是配置错误；
## · **尺寸与品质无关**（用户裁决）：品质只决定 `value` / `rarity`，
##   **不再有"越高档越大"的阶梯**（旧的 `ItemConstants.QUALITY_SIZE` 已删除）；
## · **当前全部物品默认 `1×1`**（`ItemConstants.DEFAULT_ITEM_SIZE`），要差异化只改内容配置。
@export var size: Vector2i = Vector2i(1, 1)
@export_range(1, 100000) var rarity: int = 10
## ★ `rarity` 是**权重**，不是「稀有等级」：**数值越大越常见**。
## 物品池的产生概率由它归一化而来（`ItemPool.compute_probabilities()`）：
##   p_i = rarity_i / Σ rarity——**全部物品共分 100%**（v0.13 起隐藏款已删除）。
## 所以「越稀有的物品」应当把 `rarity` 写得**越小**。必须 ≥ 1：`rarity == 0` 的物品
## 出率为 0（永不产出），那是配置错误而不是设计意图。
## ★ v0.23（用户裁决）：**权重与品质挂钩——同一类别内，品质越高权重必须越低**。
## 这条由校验器 **V9** 在加载期强制（严格单调）；`ItemConstants.QUALITY_RARITY` 给出
## 六档的默认阶梯，生成器按它写内容。**"品质高反而更容易出"是配置错误，不是风格选择**。
@export var icon: Texture2D                 # 面板 / 条目图标
@export var tags: Array[StringName] = []    # 预留：场景约束 / 特殊需求标记（见 03）




## 派生索引键。它只是索引键，**不是持有量的身份**（身份已由 instance_id 承担）。
func count_key() -> String:
	return "%s:%d" % [category, quality]


## ★ v0.37：**占格数 = 宽 × 高**（容量记账的唯一口径）。
## `ItemService` 的 `warehouse_used` / `_fits()` / 事务预演一律用它，**不得各自乘一遍**。
func cells() -> int:
	return maxi(size.x, 0) * maxi(size.y, 0)


## 是否合法的二维尺寸（两个分量都 ≥ 1）。校验器 V2 与内容生成器共用这一条判据。
func has_valid_size() -> bool:
	return size.x >= 1 and size.y >= 1


static func make_count_key(p_category: StringName, p_quality: int) -> String:
	return "%s:%d" % [p_category, p_quality]
