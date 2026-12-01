## 物品内容生成器（★ v0.22）——把「7 类别 × 6 档品质 = 42 个 `ItemDef`」写成 `.tres`。
##
## 用法（在项目根目录）：
##   Godot_v4.5.1-stable_win64_console.exe --headless --path . --script res://tools/gen_item_content.gd
##
## 为什么要有生成器，而不是手写 42 个 `.tres`：
##   1. **数值只有一个来源**：`ItemConstants.QUALITY_VALUE / QUALITY_RARITY` 是六档阶梯的唯一定义
##      （★ v0.52：**`value` 就是金币售价**，`QUALITY_SELL_GOLD` / `ItemDef.sell_gold` 已删除；
##      ★ v0.37：**`size` 已移出阶梯**——
##      它是二维向量且与品质无关，全部物品取 `DEFAULT_ITEM_SIZE`）；手写 42 份等于把
##      同一组数字抄 42 遍，改一处就漏 41 处（而 `value` 直接进 `M̄`，写错是沉默的）。
##   2. **名字与数值分开**：`ItemConstants.ITEM_NAMES` 管内容（展示名），上面的四张表管平衡。
##   3. **重跑即重建**：**改常量后重跑本脚本**，`.tres` 全量覆盖；**不要手改 `.tres`**。
##
## 本脚本不依赖 autoload（`--script` 下 autoload 不可靠）：它只 `new()` 出 `ItemDef` 再存盘。
extends SceneTree

const OUT_DIR := "res://src/items/content/items"

## ★ v0.84（用户裁决：**尺寸在物品生成时确定**）：**类别 → 二维尺寸**。
##
## 为什么放在生成器而不是常量表：用户要求"**在物品生成时确认**"——尺寸是**内容属性**，
## 和 `rarity` / `value` 一样由内容侧写进 `.tres`；运行时只读 `ItemDef.size`，不查表。
##
## 覆盖的尺寸（用户点名）：1×2 / 2×2 / 2×3 / 2×4 / 3×3。
## 依据：**体积感**——纸本最薄、工具最长、设备最占地方。
const ITEM_SIZES := {
	&"information": Vector2i(1, 2),   # 手册 / 档案：纸本
	&"medical": Vector2i(1, 2),       # 药剂 / 器具：小件
	&"art": Vector2i(2, 2),           # 画作 / 雕塑：扁平收藏
	&"energy": Vector2i(2, 2),        # 电池 / 核心：方块
	&"home": Vector2i(2, 3),          # 家具：大件
	&"tool_material": Vector2i(2, 4), # 工具 / 材料：长条
	&"electronic": Vector2i(3, 3),    # 电子设备：最占地方
}


## 某个类别的尺寸（未登记的类别回落 `DEFAULT_ITEM_SIZE`，并**大声**报出来）。
static func _size_of(cat: StringName) -> Vector2i:
	if ITEM_SIZES.has(cat):
		return ITEM_SIZES[cat]
	printerr("gen_item_content: 类别 `%s` 没登记尺寸，回落 1×1" % cat)
	return ItemConstants.DEFAULT_ITEM_SIZE


func _init() -> void:
	var written := 0
	var problems: Array[String] = []

	var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		var mk := DirAccess.make_dir_recursive_absolute(abs_dir)
		if mk != OK:
			printerr("无法创建内容目录 %s（err=%d）" % [abs_dir, mk])
			quit(1)
			return

	for q in range(ItemConstants.QUALITY_MIN, ItemConstants.QUALITY_MAX + 1):
		# 六档阶梯必须齐全（缺一档就不生成，避免写出半套内容）
		var value := ItemConstants.quality_value(q)
		var rarity := ItemConstants.quality_rarity(q)
	
		if value <= 0 or rarity <= 0:
			problems.append("品质 %d 的阶梯缺失或不合法（value=%d rarity=%d）" % [q, value, rarity])
			continue
		# ★ v0.23：权重与品质挂钩 ⇒ 阶梯本身就是"越高越低"。低一档存在时先校验一次，
		#   免得生成出 V9 直接拒绝的内容（生成器与校验器必须说同一件事）。
		if q > ItemConstants.QUALITY_MIN:
			var prev_rarity := ItemConstants.quality_rarity(q - 1)
			if prev_rarity <= rarity:
				problems.append("权重阶梯违反 V9：品质 %d 的 rarity=%d 不低于品质 %d 的 %d"
					% [q, rarity, q - 1, prev_rarity])
				continue
		for cat in ItemConstants.ITEM_NAMES.keys():
			var shown := ItemConstants.item_name(StringName(cat), q)
			if shown == "":
				problems.append("类别 `%s` 的 %d 档没有展示名" % [cat, q])
				continue
			var def := ItemDef.new()
			def.item_id = StringName("%s_q%d" % [cat, q])
			def.display_name = shown
			def.category = StringName(cat)
			def.quality = q
			def.value = value
			# ★ v0.84：尺寸**按类别**取（与品质无关）；表在本文件顶部 `ITEM_SIZES`。
			#   ★ v0.37 的"全部 1×1"自此作废。
			def.size = _size_of(StringName(cat))
			def.rarity = rarity
		
			var path := "%s/%s.tres" % [OUT_DIR, def.item_id]
			var err := ResourceSaver.save(def, path)
			if err != OK:
				problems.append("写盘失败 %s（err=%d）" % [path, err])
			else:
				written += 1

	if not problems.is_empty():
		printerr("生成失败：")
		for p in problems:
			printerr("  - %s" % p)
		quit(1)
		return

	print("生成完成：%d 个 ItemDef → %s" % [written, OUT_DIR])
	quit(0)
