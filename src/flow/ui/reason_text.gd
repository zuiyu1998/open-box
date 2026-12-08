## 业务错误码 → 玩家可读文案（★ v0.90）。
##
## 为什么单独一份：许愿机页原来把 `device_level_low` / `currency_insufficient` /
## `slot_occupied` 这类**内部错误码直接写进状态行**——玩家看不懂、也不知道下一步该干什么。
## 这个类只做"原因码 → 一句话"的翻译，**不判断业务、不读任何服务**；
## 未知原因一律给中性文案，**不把英文码漏给玩家**（原始码留给日志 / 测试断言）。
class_name ReasonText
extends RefCounted


## 把原因码翻成一句中文。`code` 接受 `StringName` 或 `String`。
static func of(code) -> String:
	match StringName(code):
		&"":
			return ""
		# ── 设备 / 开盒 ──────────────────────────────────────────────────────
		&"no_device":
			return "还没有许愿机"
		&"no_device_def":
			return "许愿机的配置缺失"
		&"device_level_low":
			return "许愿机等级不够：先升级，再开这个盒子"
		&"device_max_level":
			return "许愿机已经满级"
		&"unknown_device":
			return "没有这台许愿机"
		&"currency_insufficient":
			return "资源不足"
		&"box_not_found":
			return "这个盒子已经不在了"
		&"box_in_mail":
			return "这个盒子在邮件里：先去仓库领取"
		&"uses_exhausted":
			return "这个盒子没有剩余次数了"
		&"pool_invalid":
			return "这个盒子的池子配置有问题"
		&"bad_evaluation":
			return "这个盒子的概率暂时算不出来"
		# ── 模块 / 镶嵌 ──────────────────────────────────────────────────────
		&"no_module_item":
			return "仓库里没有这个模块的实物"
		&"slot_occupied":
			return "这个位子已经镶了模块（永久锁定）"
		&"bad_slot":
			return "位子不存在"
		&"unknown_module":
			return "这个模块不存在"
		&"unknown_target":
			return "模块的目标不在这盒的池子里"
		&"ban_boost_conflict":
			return "同一件物品不能既排除又提升"
		&"boost_over_cap":
			return "提升倍数超过上限（×3）"
		&"ban_limit_exceeded":
			return "排除目标超过上限"
		&"exclusive_tag_conflict":
			return "互斥的模块不能镶在同一个盒子里"
		&"recover_unsupported":
			return "回收模块尚未开放"
		&"below_c6_floor":
			return "池子里可产出的物品太少（至少要 3 件）"
		&"item_not_in_pool":
			return "这件物品不在这盒的池子里"
		&"not_revealed":
			return "隐藏物品要先揭示才能禁用"
		&"state_terminal":
			return "这个状态是终局，不能再改"
		&"no_downgrade":
			return "没有「显示 → 隐藏」这个动作"
		&"write_denied":
			return "写入被拒绝"
		&"bad_op":
			return "操作参数不合法"
		&"bad_item_state":
			return "物品状态不合法"
		&"item_already_in_pool":
			return "这件物品已经在池子里了"
		&"not_rollable":
			return "这件物品不能进随机池"
		&"modules_shape":
			return "模块位子的配置不对"
		&"slot_empty":
			return "这个位子还是空的"
		_:
			return "操作失败（原因未知）"


## 便捷入口：`Dictionary` 里的 `reason` / `error` 字段常见是 `StringName`。
static func from(d: Dictionary, key: StringName = &"reason") -> String:
	return of(d.get(key, &""))
